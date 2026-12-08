export function cartProductId(item) {
  return String(item.productId ?? item.product_id ?? item.product?.id ?? item.id ?? '');
}

export function cartPhoto(...values) {
  for (const value of values) {
    if (typeof value !== 'string' || !value) continue;
    try {
      const url = new URL(value);
      if (url.protocol === 'https:') return url.href;
    } catch {}
  }
  return '';
}

export function addCartRecipe(entries, product, recipe) {
  const id = String(product.id);
  const previous = entries[id];
  const recipes = (previous?.recipes || []).filter(item => item.id !== recipe.id);
  const { title, artKey } = recipe;
  return { ...entries, [id]: {
    photo: cartPhoto(product.photo, previous?.photo),
    minimumWeight: product.minimumWeight ?? previous?.minimumWeight,
    weightStep: product.weightStep ?? previous?.weightStep,
    recipes: [...recipes, {id:recipe.id, title, artKey}],
  }};
}

export function groupCart(items, entries) {
  const groups = new Map();
  for (const item of items) {
    const id = cartProductId(item);
    const tracked = entries[id];
    const recipes = tracked?.recipes || [];
    const recipe = recipes.length === 1 ? recipes[0] : null;
    const group = recipe?.id ?? (recipes.length ? 'shared' : 'unassigned');
    if (!groups.has(group)) groups.set(group, {recipe, shared:recipes.length > 1, products:[]});
    groups.get(group).products.push({
      item, id, recipes,
      photo: cartPhoto(tracked?.photo, item.photo, item.imageUrl, item.image,
        item.product?.photo, item.product?.imageUrl, item.product?.image),
    });
  }
  return [...groups.values()].sort((a, b) => Number(!a.recipe) - Number(!b.recipe) || Number(b.shared) - Number(a.shared));
}

export function visibleCartEntries(entries, items) {
  const ids = new Set(items.map(cartProductId));
  return Object.fromEntries(Object.entries(entries).filter(([id]) => ids.has(id)));
}

export function cartLineQuantity(item, entry = {}) {
  const weighted = Boolean(item.isKilogram ?? item.product?.isKilogram);
  const quantity = Number(weighted ? item.weight || item.count : item.count) || 0;
  const minimum = weighted ? Number(entry.minimumWeight || item.minimumWeight || item.product?.minimumWeight) || 100 : 1;
  const step = weighted ? Number(entry.weightStep || item.weightStep || item.product?.weightStep) || 50 : 1;
  const available = Number(weighted ? item.availableWeight : item.availableCount) || null;
  return {weighted, quantity, minimum, step, available};
}

export function nextCartQuantity(item, entry, change) {
  const {quantity, minimum, step, available} = cartLineQuantity(item, entry);
  if (change < 0) return quantity <= minimum ? 0 : Math.max(minimum, quantity - step);
  const next = Math.max(minimum, quantity + step);
  return available !== null && next > available ? null : next;
}
