// A shared recipe travels inside the link itself (#share=…): compressed JSON, base64url.
// Nothing is stored on the server, so anyone with the link can open it, and the iPhone app
// builds exactly the same links (raw DEFLATE + base64url, the same short field names).

const text = (value, max) => typeof value === 'string' && value.trim() ? value.trim().slice(0, max) : null;
const list = (value, maxItems, maxLength) => Array.isArray(value)
  ? value.map(item => text(item, maxLength)).filter(Boolean).slice(0, maxItems) : [];

function toBase64Url(bytes) {
  let binary = '';
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

function fromBase64Url(value) {
  const base64 = value.replace(/-/g, '+').replace(/_/g, '/');
  const binary = atob(base64 + '='.repeat((4 - base64.length % 4) % 4));
  return Uint8Array.from(binary, char => char.charCodeAt(0));
}

async function pipe(bytes, stream) {
  const response = new Response(new Blob([bytes]).stream().pipeThrough(stream));
  return new Uint8Array(await response.arrayBuffer());
}

/** Only what is needed to cook: no ids, history or store data. */
export function sharedPayload(recipe) {
  return {
    v: 1,
    t: recipe.title,
    d: recipe.description,
    c: String(recipe.category || '').split(' · ')[0],
    m: recipe.time,
    f: recipe.difficulty,
    s: recipe.servings,
    i: recipe.ingredients.map(item => [item.name, item.amount, item.unit]),
    p: recipe.prepSteps?.length ? recipe.prepSteps : undefined,
    st: recipe.steps,
    tp: recipe.tips?.length ? recipe.tips : undefined,
    g: [recipe.vegetarian, recipe.dairyFree, recipe.glutenFree].map(Boolean),
  };
}

export async function encodeSharedRecipe(recipe) {
  const json = new TextEncoder().encode(JSON.stringify(sharedPayload(recipe)));
  return toBase64Url(await pipe(json, new CompressionStream('deflate-raw')));
}

/** Returns recipe data in the same shape the AI endpoint returns, or null if the link is damaged. */
export async function decodeSharedRecipe(value) {
  try {
    if (!/^[A-Za-z0-9_-]{20,12000}$/.test(value)) return null;
    const json = await pipe(fromBase64Url(value), new DecompressionStream('deflate-raw'));
    if (json.length > 60_000) return null;
    const data = JSON.parse(new TextDecoder().decode(json));
    if (data?.v !== 1) return null;
    const title = text(data.t, 120);
    const steps = list(data.st, 30, 600);
    const ingredients = Array.isArray(data.i) ? data.i.slice(0, 40).map(item => Array.isArray(item) && {
      name: text(item[0], 80),
      amount: Number(item[1]),
      unit: text(item[2], 20),
    }).filter(item => item?.name && item.unit && Number.isFinite(item.amount) && item.amount >= 0) : [];
    if (!title || !steps.length || !ingredients.length) return null;
    const time = Math.round(Number(data.m));
    const servings = Math.round(Number(data.s));
    const flags = Array.isArray(data.g) ? data.g : [];
    return {
      provider: 'shared',
      title,
      description: text(data.d, 400) || '',
      category: ['ЗАВТРАК', 'ОБЕД', 'УЖИН', 'ДЕСЕРТ', 'ПЕРЕКУС'].includes(data.c) ? data.c : 'УЖИН',
      time: Number.isFinite(time) && time > 0 && time < 1440 ? time : 30,
      difficulty: text(data.f, 30) || 'Средне',
      servings: Number.isFinite(servings) && servings > 0 && servings <= 24 ? servings : 2,
      vegetarian: flags[0] === true,
      dairyFree: flags[1] === true,
      glutenFree: flags[2] === true,
      ingredients,
      prepSteps: list(data.p, 20, 600),
      steps,
      tips: list(data.tp, 6, 300),
    };
  } catch {
    return null;
  }
}
