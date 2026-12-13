// Client for the Zovq storefront (zovq.am, Shopware 6). Zovq has no public shop API or MCP helper, so
// the server drives the same pages a browser uses, with its own cookie jar per shopper, and returns
// products, addresses and carts in the shape SouPasta already uses for Yerevan City.
import { armenianSearchTerm, russianProductName } from './zovq-names.mjs';

const origin = 'https://zovq.am';
const russian = '/ru';
const productIdPattern = /^[0-9a-f]{32}$/;
// Loose goods end with "кг" (sometimes followed by an asterisk or an internal code, as in "Գազար կգ 410").
const kilogramName = /(?:^|[\s,./])(?:кг|kg|կգ)\.?\*?(?:\s+\d+)?\s*$/iu;

export class ZovqError extends Error {
  constructor(message, status = 502) {
    super(message);
    this.status = status;
  }
}

export function isZovqProductId(value) {
  return typeof value === 'string' && productIdPattern.test(value);
}

export function isZovqAddressId(value) {
  return value === 'current' || isZovqProductId(value);
}

function decodeHtml(value) {
  return String(value ?? '')
    .replace(/&#(\d+);/gu, (match, code) => String.fromCodePoint(Number(code)))
    .replace(/&#x([0-9a-f]+);/giu, (match, code) => String.fromCodePoint(parseInt(code, 16)))
    .replace(/&nbsp;?/gu, ' ')
    .replace(/&quot;/gu, '"')
    .replace(/&#039;|&apos;/gu, "'")
    .replace(/&lt;/gu, '<')
    .replace(/&gt;/gu, '>')
    .replace(/&amp;/gu, '&');
}

function plainText(html) {
  return decodeHtml(String(html ?? '').replace(/<br\s*\/?>/giu, ', ').replace(/<[^>]+>/gu, ' '))
    .replace(/\s*,\s*(?:,\s*)+/gu, ', ').replace(/\s+/gu, ' ').replace(/^[\s,]+|[\s,]+$/gu, '');
}

function money(text) {
  const digits = String(text ?? '').replace(/[^\d.,]/gu, '').replace(/[.,](?=\d{3}(?:\D|$))/gu, '').replace(',', '.');
  const amount = Number(digits);
  return Number.isFinite(amount) && digits ? amount : null;
}

function attribute(tag, name) {
  const match = new RegExp(`\\s${name}="([^"]*)"`, 'u').exec(tag);
  return match ? decodeHtml(match[1]) : null;
}

// Splits a page into the blocks that start with the given marker, so each product or cart line is read
// from its own markup only.
function blocks(html, marker) {
  const starts = [];
  for (let index = html.indexOf(marker); index >= 0; index = html.indexOf(marker, index + marker.length)) starts.push(index);
  return starts.map((start, index) => html.slice(start, starts[index + 1] ?? html.length));
}

function photoFrom(html) {
  const image = /<img\b[^>]*>/u.exec(html)?.[0];
  if (!image) return null;
  const source = attribute(image, 'src') || attribute(image, 'data-src') || attribute(image, 'srcset')?.split(/\s+/u)[0];
  try {
    const url = new URL(source, origin);
    return url.protocol === 'https:' && !/placeholder/iu.test(url.pathname) ? url.href : null;
  } catch {
    return null;
  }
}

export function parseSearchPage(html) {
  const products = [];
  for (const box of blocks(html, 'data-product-information="')) {
    let info;
    try {
      info = JSON.parse(decodeHtml(/^data-product-information="([^"]*)"/u.exec(box)?.[1]));
    } catch {
      continue;
    }
    if (!isZovqProductId(info?.id)) continue;
    const name = plainText(/class="product-name"[^>]*>([\s\S]*?)<\/a>/u.exec(box)?.[1]) || String(info.name || '').trim();
    const price = money(/class="price-unit-main"[^>]*>([^<]*)</u.exec(box)?.[1]);
    if (!name || !(price > 0)) continue;
    const url = /<a href="([^"]+)"\s+class="product-name"/u.exec(box)?.[1];
    const discount = Number(/list-price-percentage[^>]*>[^\d]*(\d{1,2})/u.exec(box)?.[1]);
    products.push(zovqProduct({
      id: info.id, name, price, photo: photoFrom(/product-image-wrapper[\s\S]*?<\/a>/u.exec(box)?.[0] || ''),
      url: url ? decodeHtml(url) : null, discountPercent: discount > 0 ? discount : 0,
    }));
  }
  const pages = Number(/id="p-last-(?:bottom|top)"\s+value="(\d+)"/u.exec(html)?.[1]);
  return { pageCount: Number.isInteger(pages) && pages > 0 ? pages : 1, products };
}

// Zovq sells loose goods by the kilogram: one unit in the cart is one kilogram and the price is per kilogram.
function zovqProduct({ id, name, price, photo, url, discountPercent }) {
  const isKilogram = kilogramName.test(name);
  const translated = russianProductName(name);
  // A half-translated name would pass SouPasta's Russian rules on its first word alone (potato starch as
  // potatoes), so such a product is matched by its Armenian name only.
  return {
    id, nameRu: translated.complete ? translated.name : undefined, nameArm: translated.original ? name : undefined,
    // The words SouPasta did translate still let its exclusions drop marinated, dried or frozen goods.
    nameTranslated: translated.complete ? undefined : translated.name,
    displayName: translated.complete ? undefined : name,
    price, isKilogram,
    minimumWeight: isKilogram ? 1000 : undefined,
    weightStep: isKilogram ? 1000 : undefined,
    discountPercent, photo, url,
  };
}

export function parseCartPage(html) {
  const hidden = /class="d-none hidden-line-items-information"([^>]*)>/u.exec(html)?.[1] || '';
  const lines = new Map();
  for (const line of blocks(html, 'class="line-item line-item-')) {
    const id = /line-item\/(?:change-quantity|delete)\/([0-9a-f]{32})/u.exec(line)?.[1];
    if (!id || lines.has(id)) continue;
    const input = /<input[^>]*name="quantity"[^>]*>/u.exec(line)?.[0] || '';
    lines.set(id, {
      name: plainText(/class="line-item-label"[^>]*>([\s\S]*?)<\/a>/u.exec(line)?.[1]),
      quantity: Number(attribute(input, 'value')),
      maximum: Number(attribute(input, 'max')),
      price: money(/class="line-item-unit-price-value"[^>]*>([^<]*)/u.exec(line)?.[1]),
      unavailable: /line-item-not-available|is-not-available|out-of-stock/iu.test(line),
    });
  }
  const items = [];
  for (const [, tag] of html.matchAll(/<span class="hidden-line-item"([^>]*)>/gu)) {
    const id = attribute(tag, 'data-id');
    if (!isZovqProductId(id)) continue;
    const line = lines.get(id) || {};
    const name = line.name || attribute(tag, 'data-name') || '';
    const quantity = Number(attribute(tag, 'data-quantity')) || line.quantity || 0;
    const isKilogram = kilogramName.test(name);
    const available = Number.isFinite(line.maximum) && line.maximum >= 0 ? line.maximum : null;
    const translated = russianProductName(name);
    items.push({
      id, name: translated.complete ? translated.name : name,
      price: money(attribute(tag, 'data-price')) ?? line.price,
      count: quantity,
      weight: isKilogram ? quantity * 1000 : 0,
      isKilogram,
      minimumWeight: isKilogram ? 1000 : undefined,
      weightStep: isKilogram ? 1000 : undefined,
      isMissing: line.unavailable === true || available === 0,
      availableCount: available ?? 0,
      availableWeight: isKilogram && available != null ? available * 1000 : 0,
    });
  }
  return {
    totalPrice: money(attribute(hidden, 'data-value')) ?? 0,
    deliveryFee: money(attribute(hidden, 'data-shipping')) ?? 0,
    items,
  };
}

// The address book of Shopware 6.6 lists every address with an edit link; the default shipping address
// is the one without a "set as default shipping" form.
export function parseAddressPage(html) {
  const list = html.slice(Math.max(0, html.indexOf('address-list')));
  const addresses = [];
  for (const card of blocks(list, 'class="address-card')) {
    const id = /\/account\/address\/([0-9a-f]{32})"/u.exec(card)?.[1];
    if (!id || addresses.some(address => address.id === id)) continue;
    const text = plainText(/<div class="address">([\s\S]*?)<\/div>/u.exec(card)?.[1]);
    addresses.push({
      id, title: '', street: text || 'Адрес ' + (addresses.length + 1), city: '',
      isDefault: !new RegExp(`default-shipping/${id}`, 'u').test(card),
    });
  }
  return addresses;
}

export class ZovqShop {
  constructor() {
    this.cookies = new Map();
    this.checkedAt = 0;
    this.addressId = null;
  }

  storeCookies(response) {
    for (const header of response.headers.getSetCookie?.() || []) {
      const [pair, ...options] = header.split(';');
      const separator = pair.indexOf('=');
      if (separator <= 0) continue;
      const name = pair.slice(0, separator).trim();
      const value = pair.slice(separator + 1).trim();
      const removed = !value || value === 'deleted' || options.some(option => /^\s*max-age=(?:0|-\d+)\s*$/iu.test(option));
      if (removed) this.cookies.delete(name);
      else this.cookies.set(name, value);
    }
  }

  // Follows redirects itself so every response's cookies are kept; a form post continues as a GET.
  async request(path, { method = 'GET', form, json = false } = {}) {
    let url = new URL(path, origin);
    let body = form ? new URLSearchParams(form).toString() : undefined;
    for (let hop = 0; hop < 6; hop += 1) {
      if (url.origin !== origin) throw new ZovqError('Zovq перенаправил запрос на другой сайт.');
      const headers = {
        Accept: json ? 'application/json' : 'text/html',
        'Accept-Language': 'ru-RU,ru;q=0.9',
        'User-Agent': 'Mozilla/5.0 (compatible; SouPasta)',
        'X-Requested-With': 'XMLHttpRequest',
      };
      if (this.cookies.size) headers.Cookie = [...this.cookies].map(([name, value]) => name + '=' + value).join('; ');
      if (body) headers['Content-Type'] = 'application/x-www-form-urlencoded';
      let response;
      try {
        response = await fetch(url, { method, headers, body, redirect: 'manual', signal: AbortSignal.timeout(15000) });
      } catch {
        throw new ZovqError('Zovq не отвечает. Попробуй чуть позже.', 503);
      }
      this.storeCookies(response);
      const location = response.headers.get('location');
      if (response.status >= 300 && response.status < 400 && location) {
        await response.body?.cancel().catch(() => {});
        url = new URL(location, url);
        method = 'GET';
        body = undefined;
        continue;
      }
      const text = await response.text();
      if (response.status === 429) throw new ZovqError('Zovq временно ограничил запросы. Попробуй через минуту.', 503);
      if (response.status >= 500) throw new ZovqError('Zovq временно недоступен. Попробуй чуть позже.', 503);
      return { status: response.status, url, text };
    }
    throw new ZovqError('Zovq слишком много раз перенаправил запрос.');
  }

  async customer() {
    const { status, text } = await this.request(russian + '/address/get-shipping-address', { json: true });
    if (status !== 200) throw new ZovqError('Zovq не вернул данные покупателя.');
    try {
      return JSON.parse(text);
    } catch {
      throw new ZovqError('Zovq вернул неожиданный ответ.');
    }
  }

  // Each shopper's cart and stock depend on the signed-in account, so every request first makes sure the
  // session still belongs to a customer; a guest session would quietly fill an anonymous cart.
  async signedIn(maxAgeMs = 60_000) {
    if (Date.now() - this.checkedAt < maxAgeMs) return true;
    const customer = await this.customer();
    if (!customer?.customerId) return false;
    this.checkedAt = Date.now();
    return true;
  }

  async login(email, password) {
    this.cookies.clear();
    this.checkedAt = 0;
    this.addressId = null;
    await this.request(russian + '/account/login');
    await this.request(russian + '/account/login', {
      method: 'POST',
      form: { username: email, password, redirectTo: 'frontend.account.home.page', redirectParameters: '[]' },
    });
    if (!await this.signedIn(0)) throw new ZovqError('Zovq не принял почту или пароль.', 401);
  }

  async addresses() {
    const page = await this.request(russian + '/account/address');
    if (/\/account\/login/u.test(page.url.pathname)) throw new ZovqError('Сессия Zovq завершилась.', 401);
    const addresses = parseAddressPage(page.text);
    if (addresses.length) {
      this.addressId = addresses.find(address => address.isDefault)?.id || this.addressId;
      return addresses;
    }
    // A customised address book still has the current delivery address behind the header widget.
    const current = await this.customer();
    const label = [current.city, current.street, current.house].filter(Boolean).join(', ') || current.address;
    return label ? [{ id: 'current', title: 'Текущий адрес', street: label, city: '', isDefault: true }] : [];
  }

  // Zovq picks the branch and its stock from the account's default delivery address.
  async useAddress(addressId) {
    if (!addressId || addressId === 'current' || addressId === this.addressId) return;
    const page = await this.request(`${russian}/account/address/default-shipping/${addressId}`, {
      method: 'POST', form: { redirectTo: 'frontend.account.address.page' },
    });
    if (/\/account\/login/u.test(page.url.pathname)) throw new ZovqError('Сессия Zovq завершилась.', 401);
    const addresses = parseAddressPage(page.text);
    if (addresses.length && !addresses.some(address => address.id === addressId)) {
      throw new ZovqError('Выбери сохранённый адрес доставки Zovq.', 400);
    }
    this.addressId = addressId;
  }

  async searchPage(prefix, query, page) {
    const params = new URLSearchParams({ search: query, p: String(page) });
    const result = await this.request(`${prefix}/widgets/search?${params}`);
    if (result.status === 404) return { pageCount: 0, products: [] };
    if (result.status !== 200) throw new ZovqError('Каталог Zovq не ответил на поиск.');
    return parseSearchPage(result.text);
  }

  // Fresh produce, meat and greens are listed in Armenian only, so a Russian query also searches the
  // Armenian catalogue for the same product.
  async search(query, page = 1) {
    const armenian = armenianSearchTerm(query);
    const [main, extra] = await Promise.all([
      this.searchPage(russian, query, page),
      armenian && armenian !== query ? this.searchPage('', armenian, page).catch(() => null) : null,
    ]);
    const products = new Map(main.products.map(product => [product.id, product]));
    for (const product of extra?.products || []) if (!products.has(product.id)) products.set(product.id, product);
    return {
      pageCount: Math.max(main.pageCount, extra?.pageCount || 0),
      itemCount: products.size,
      products: [...products.values()],
    };
  }

  async cart() {
    const page = await this.request(russian + '/checkout/offcanvas');
    if (page.status !== 200) throw new ZovqError('Zovq не вернул корзину.');
    return parseCartPage(page.text);
  }

  async add(productId, quantity) {
    const field = name => `lineItems[${productId}][${name}]`;
    await this.request(russian + '/checkout/line-item/add', {
      method: 'POST',
      form: {
        redirectTo: 'frontend.cart.offcanvas',
        [field('id')]: productId, [field('referencedId')]: productId, [field('type')]: 'product',
        [field('stackable')]: '1', [field('removable')]: '1', [field('quantity')]: String(quantity),
      },
    });
  }

  async setQuantity(productId, quantity) {
    await this.request(`${russian}/checkout/line-item/change-quantity/${productId}`, {
      method: 'POST', form: { redirectTo: 'frontend.cart.offcanvas', quantity: String(quantity) },
    });
  }

  async remove(productId) {
    await this.request(`${russian}/checkout/line-item/delete/${productId}`, {
      method: 'POST', form: { redirectTo: 'frontend.cart.offcanvas' },
    });
  }
}
