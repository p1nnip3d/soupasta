const origin = 'https://apishopv2.yerevan-city.am/api/';

async function shopData(token, path, body, zone = '') {
  const response = await fetch(origin + path, {
    method: body ? 'POST' : 'GET',
    headers: {
      Authorization: 'Bearer ' + token,
      Accept: 'application/json',
      'Content-Type': 'application/json',
      'Content-Language': '3',
      OsType: '3',
      CityId: String(zone),
    },
    body: body ? JSON.stringify(body) : undefined,
    signal: AbortSignal.timeout(8000),
  });
  const envelope = await response.json().catch(() => ({}));
  if (!response.ok || envelope.success !== true) {
    throw Object.assign(new Error('Магазин не подтвердил наличие по адресу.'), {status: response.status});
  }
  return envelope.data;
}

export async function deliveryZone(token, addressId) {
  const result = await shopData(token, 'Address/GetAll');
  const address = result?.addresses?.find(item => Number(item.id) === addressId);
  if (!address || address.lat == null || address.lng == null) {
    throw Object.assign(new Error('Выбери сохранённый адрес доставки.'), {status: 400});
  }
  const zone = await shopData(token, 'Address/GetCityByAddress', {
    lat: address.lat, lng: address.lng, isGreenLine: false,
  });
  if (!Number.isInteger(Number(zone)) || Number(zone) <= 0) {
    throw Object.assign(new Error('Магазин не нашёл зону доставки по этому адресу.'), {status: 422});
  }
  return Number(zone);
}

export async function searchStock(token, zone, query, page) {
  const result = await shopData(token, 'Product/Search', {
    count: 20, page, priceFrom: null, priceTo: null, countries: [],
    categories: [], brands: [], search: query, isDiscounted: false, sortBy: 3,
  }, zone);
  if (!Array.isArray(result?.products)) throw new Error('Магазин не вернул результаты поиска.');
  return {
    pageCount: result.pageCount,
    itemCount: result.itemCount,
    products: result.products.flatMap(product => {
      const stock = product.stockDetails;
      const capacity = product.isKilogram ? stock?.availableWeight : stock?.availableCount;
      if (product.isMissing === true || capacity == null || Number(capacity) <= 0) return [];
      const { id, nameRu, nameEn, nameArm, price, isKilogram, minimumWeight, weightStep, discountPercent, photo } = product;
      return [{ id, nameRu, nameEn, nameArm, price, isKilogram, minimumWeight, weightStep, discountPercent, photo, stockDetails: stock }];
    }),
  };
}
