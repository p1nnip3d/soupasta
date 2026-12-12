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

export function addCartRecipe(entries, product, recipe, amount, previousQuantity = 0, ingredientId) {
  const id = String(product.id);
  const previous = previousQuantity ? reconcileCartEntry(entries[id], previousQuantity) : undefined;
  const recipes = (previous?.recipes || []).filter(item => item.id !== recipe.id);
  const amounts = {...previous?.amounts};
  if (!previous?.amounts && previous?.recipes.length === 1) amounts[previous.recipes[0].id] = previousQuantity;
  const { title, artKey } = recipe;
  amounts[recipe.id] = (amounts[recipe.id] || 0) + amount;
  const ingredients = {...previous?.ingredients};
  if (ingredientId) ingredients[recipe.id] = [...new Set([...(ingredients[recipe.id] || []),ingredientId])];
  return { ...entries, [id]: {
    photo: cartPhoto(product.photo, previous?.photo),
    minimumWeight: product.minimumWeight ?? previous?.minimumWeight,
    weightStep: product.weightStep ?? previous?.weightStep,
    recipes: [...recipes, {id:recipe.id, title, artKey}],
    amounts,
    ingredients,
  }};
}

export function cartHasIngredient(entries, recipeId, ingredientId, matchingProducts = []) {
  const matches = new Set(matchingProducts.map(String));
  return Object.entries(entries).some(([id,entry]) => entry.recipes.some(recipe => recipe.id === recipeId)
    && (entry.ingredients?.[recipeId]?.includes(ingredientId) ?? matches.has(id)));
}

export function reconcileCartEntry(entry, quantity) {
  if (!entry?.amounts) return entry;
  const amounts = {...entry.amounts};
  let excess = Math.max(0, Object.values(amounts).reduce((sum,amount) => sum + amount,0) - quantity);
  for (const recipe of [...entry.recipes].reverse()) {
    const decrease = Math.min(excess, amounts[recipe.id] || 0);
    if (decrease > 0) amounts[recipe.id] -= decrease;
    excess -= decrease;
  }
  const recipes = entry.recipes.filter(recipe => amounts[recipe.id] !== 0);
  const ingredients = Object.fromEntries(recipes.flatMap(recipe => entry.ingredients?.[recipe.id]
    ? [[recipe.id,entry.ingredients[recipe.id]]] : []));
  return {...entry,recipes,ingredients,amounts:Object.fromEntries(Object.entries(amounts).filter(([,amount]) => amount > 0))};
}

export function cartRecipeQuantity(item, entry, recipeId) {
  const {quantity} = cartLineQuantity(item,entry);
  if (!recipeId) return quantity;
  const recipeAmount = entry?.amounts?.[recipeId];
  if (recipeAmount > 0) {
    const others = Object.entries(entry.amounts).reduce((sum,[id,amount]) => sum + (id !== recipeId ? amount : 0),0);
    return Math.min(recipeAmount,Math.max(0,quantity-others));
  }
  return !entry?.amounts && entry?.recipes.length === 1 ? quantity : 0;
}

export function groupCart(items, entries) {
  const groups = new Map();
  for (const item of items) {
    const id = cartProductId(item);
    const tracked = entries[id];
    const recipes = tracked?.recipes || [];
    const row = {
      item, id, recipes,
      photo: cartPhoto(tracked?.photo, item.photo, item.imageUrl, item.image,
        item.product?.photo, item.product?.imageUrl, item.product?.image),
    };
    for (const recipe of recipes.length ? recipes : [null]) {
      const group = recipe?.id ?? null;
      if (!groups.has(group)) groups.set(group, {recipe,products:[]});
      groups.get(group).products.push(row);
    }
  }
  return [...groups.values()].sort((a, b) => Number(!a.recipe) - Number(!b.recipe));
}

export function visibleCartEntries(entries, items) {
  return Object.fromEntries(items.flatMap(item => {
    const id = cartProductId(item);
    return entries[id] ? [[id,reconcileCartEntry(entries[id],cartLineQuantity(item,entries[id]).quantity)]] : [];
  }));
}

export function cartLineQuantity(item, entry = {}) {
  const weighted = Boolean(item.isKilogram ?? item.product?.isKilogram);
  const quantity = Number(weighted ? item.weight || item.count : item.count) || 0;
  const minimum = weighted ? Number(entry.minimumWeight || item.minimumWeight || item.product?.minimumWeight) || 100 : 1;
  const step = weighted ? Number(entry.weightStep || item.weightStep || item.product?.weightStep) || 50 : 1;
  const available = Number(weighted ? item.availableWeight : item.availableCount) || null;
  return {weighted, quantity, minimum, step, available};
}

export function nextCartQuantity(item, entry, change, recipeId = '') {
  const {quantity, minimum, step, available} = cartLineQuantity(item, entry);
  const assigned = cartRecipeQuantity(item,entry,recipeId);
  if (change < 0) {
    if (!assigned) return null;
    const nextAssigned = assigned <= minimum ? 0 : Math.max(minimum, assigned-step);
    const remaining = quantity - assigned + nextAssigned;
    return {total:remaining ? Math.max(minimum,remaining) : 0,assigned:nextAssigned};
  }
  const next = Math.max(minimum, quantity + step);
  return available !== null && next > available ? null : {total:next,assigned:assigned+next-quantity};
}
