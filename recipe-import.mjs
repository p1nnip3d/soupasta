// Reads a recipe page from another site for "add my recipe by link".
// Safety: only public http(s) addresses (checked at connect time, so DNS tricks cannot reach the
// server's own network), a few redirects, 10 s and 2 MB at most. The page is never executed:
// we only read schema.org Recipe data or, failing that, the visible text.
import { lookup } from 'node:dns';
import { isIP } from 'node:net';
import http from 'node:http';
import https from 'node:https';

const maxBytes = 2 * 1024 * 1024;
const maxSourceLength = 6000;

function privateAddress(address) {
  if (isIP(address) === 4) {
    const [a, b] = address.split('.').map(Number);
    return a === 0 || a === 10 || a === 127 || a >= 224 || (a === 169 && b === 254) || (a === 172 && b >= 16 && b <= 31)
      || (a === 192 && b === 168) || (a === 100 && b >= 64 && b <= 127) || (a === 192 && b === 0) || (a === 198 && (b === 18 || b === 19));
  }
  const value = address.toLowerCase();
  if (value.startsWith('::ffff:')) return privateAddress(value.slice(7));
  return value === '::' || value === '::1' || value.startsWith('fc') || value.startsWith('fd') || value.startsWith('fe8')
    || value.startsWith('fe9') || value.startsWith('fea') || value.startsWith('feb') || value.startsWith('ff');
}

function publicLookup(hostname, options, callback) {
  lookup(hostname, {...options, all:true}, (error, addresses) => {
    if (error) return callback(error);
    const allowed = addresses.filter(item => !privateAddress(item.address));
    if (!allowed.length) return callback(Object.assign(new Error('private address'), {code:'PRIVATE_ADDRESS'}));
    if (options.all) return callback(null, allowed);
    callback(null, allowed[0].address, allowed[0].family);
  });
}

function checkedUrl(value, HttpError) {
  let url;
  try { url = new URL(String(value).trim()); } catch { throw new HttpError(400, 'Проверь ссылку на рецепт.'); }
  if (!['http:', 'https:'].includes(url.protocol) || url.username || url.password
    || (url.port && !['80', '443'].includes(url.port)) || (isIP(url.hostname.replace(/^\[|\]$/g, '')) && privateAddress(url.hostname.replace(/^\[|\]$/g, '')))) {
    throw new HttpError(400, 'Можно добавить рецепт только с обычного сайта по ссылке http или https.');
  }
  return url;
}

function download(url, HttpError) {
  return new Promise((resolve, reject) => {
    const client = url.protocol === 'https:' ? https : http;
    const request = client.get(url, {
      lookup: publicLookup,
      timeout: 10_000,
      headers: {'User-Agent':'Mozilla/5.0 (compatible; SouPastaRecipeImport/1.0)', 'Accept':'text/html,application/xhtml+xml', 'Accept-Language':'ru,en;q=0.8'},
    }, response => {
      if ([301, 302, 303, 307, 308].includes(response.statusCode) && response.headers.location) {
        response.resume();
        return resolve({redirect:new URL(response.headers.location, url)});
      }
      if (response.statusCode !== 200) {
        response.resume();
        return reject(new HttpError(502, 'Сайт не отдал страницу с рецептом. Проверь ссылку или вставь текст рецепта.'));
      }
      if (!/text\/html|application\/xhtml/i.test(response.headers['content-type'] || '')) {
        response.resume();
        return reject(new HttpError(422, 'По ссылке не страница с рецептом. Вставь текст рецепта.'));
      }
      const chunks = [];
      let size = 0;
      response.on('data', chunk => {
        size += chunk.length;
        if (size > maxBytes) { request.destroy(); reject(new HttpError(422, 'Страница слишком большая. Вставь текст рецепта.')); return; }
        chunks.push(chunk);
      });
      response.on('end', () => resolve({html:Buffer.concat(chunks).toString('utf8')}));
      response.on('error', reject);
    });
    request.on('timeout', () => request.destroy(new HttpError(504, 'Сайт долго не отвечает. Попробуй ещё раз или вставь текст рецепта.')));
    request.on('error', error => reject(error instanceof HttpError ? error
      : new HttpError(error.code === 'PRIVATE_ADDRESS' ? 400 : 502,
        error.code === 'PRIVATE_ADDRESS' ? 'Можно добавить рецепт только с обычного сайта.' : 'Не получилось открыть ссылку. Проверь её или вставь текст рецепта.')));
  });
}

const decodeEntities = value => value
  .replace(/&nbsp;/g, ' ').replace(/&amp;/g, '&').replace(/&lt;/g, '<').replace(/&gt;/g, '>')
  .replace(/&quot;/g, '"').replace(/&#39;|&apos;/g, "'")
  .replace(/&#(\d+);/g, (_, code) => String.fromCodePoint(Number(code)))
  .replace(/&#x([0-9a-f]+);/gi, (_, code) => String.fromCodePoint(parseInt(code, 16)));
const clean = value => decodeEntities(String(value ?? '').replace(/<[^>]*>/g, ' ')).replace(/\s+/g, ' ').trim();

function findRecipeData(node) {
  if (!node || typeof node !== 'object') return null;
  if (Array.isArray(node)) {
    for (const item of node) { const found = findRecipeData(item); if (found) return found; }
    return null;
  }
  const type = [].concat(node['@type'] || []);
  if (type.some(value => String(value).toLowerCase() === 'recipe')) return node;
  return findRecipeData(node['@graph']) || findRecipeData(node.mainEntity);
}

function instructionLines(value) {
  if (!value) return [];
  if (typeof value === 'string') return clean(value).split(/(?<=[.!?])\s+(?=[А-ЯЁA-Z0-9])/u);
  if (Array.isArray(value)) return value.flatMap(instructionLines);
  if (typeof value === 'object') {
    if (value.itemListElement) return instructionLines(value.itemListElement);
    return [clean(value.text || value.name)];
  }
  return [];
}

function structuredRecipe(html) {
  for (const match of html.matchAll(/<script[^>]+type=["']application\/ld\+json["'][^>]*>([\s\S]*?)<\/script>/gi)) {
    let data;
    try { data = JSON.parse(match[1].trim()); } catch { continue; }
    const recipe = findRecipeData(data);
    if (!recipe) continue;
    const ingredients = [].concat(recipe.recipeIngredient || recipe.ingredients || []).map(clean).filter(Boolean);
    const steps = instructionLines(recipe.recipeInstructions).filter(Boolean);
    if (!ingredients.length && !steps.length) continue;
    return {
      title: clean(recipe.name).slice(0, 100),
      text: [
        `Название: ${clean(recipe.name)}`,
        recipe.description ? `Описание: ${clean(recipe.description)}` : '',
        recipe.recipeYield ? `Порций: ${clean([].concat(recipe.recipeYield)[0])}` : '',
        recipe.totalTime ? `Время: ${clean(recipe.totalTime)}` : '',
        `Ингредиенты:\n${ingredients.map(item => '- ' + item).join('\n')}`,
        `Приготовление:\n${steps.map((step, index) => `${index + 1}. ${step}`).join('\n')}`,
      ].filter(Boolean).join('\n'),
    };
  }
  return null;
}

function visibleText(html) {
  const title = clean((/<title[^>]*>([\s\S]*?)<\/title>/i.exec(html) || [])[1]).slice(0, 100);
  const body = html
    .replace(/<(script|style|noscript|svg|nav|footer|header|form|iframe)[\s\S]*?<\/\1>/gi, ' ')
    .replace(/<(br|p|li|h[1-6]|div|tr)[^>]*>/gi, '\n');
  const text = decodeEntities(body.replace(/<[^>]*>/g, ' ')).split('\n').map(line => line.replace(/\s+/g, ' ').trim())
    .filter(line => line.length > 1).join('\n');
  return {title, text};
}

/** Returns {title, text, url} with the recipe as plain text ready for the AI to restructure. */
export async function fetchRecipeSource(value, HttpError) {
  let url = checkedUrl(value, HttpError);
  for (let hop = 0; hop < 4; hop += 1) {
    const result = await download(url, HttpError);
    if (result.redirect) { url = checkedUrl(result.redirect, HttpError); continue; }
    const found = structuredRecipe(result.html) || visibleText(result.html);
    const text = found.text.slice(0, maxSourceLength);
    if (text.length < 80) throw new HttpError(422, 'На странице не нашёлся рецепт. Вставь его текст вручную.');
    return {title:found.title, text, url:url.href};
  }
  throw new HttpError(502, 'Ссылка слишком много раз перенаправляет. Открой рецепт в браузере и скопируй его текст.');
}

export const importSourceLimit = maxSourceLength;
