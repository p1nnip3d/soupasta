// Generic raw ingredient values per 100 g, rounded. USDA FoodData Central:
// https://fdc.nal.usda.gov/ . Canned chickpeas are measured after draining.
const foods = [
  ['oats','Овсяные хлопья','г',500,145,90,90,[379,13,7,68,10],/^овсян[а-я]* (?:хлопья|крупа)|^овсянка$/u],
  ['buckwheat','Гречневая крупа','г',500,255,90,90,[343,13,3,72,10],/^гречк[аи]|гречнев[а-я]* крупа|крупа гречнев/u],
  ['lentils','Красная чечевица','г',400,530,90,90,[352,25,1,63,11],/чечевиц/u],
  ['chickpeas','Нут консервированный (вес без жидкости)','г',240,490,90,1,[139,7,3,23,6],/нут.*консерв|консерв.*нут/u],
  ['pasta','Макароны','г',450,390,90,90,[371,13,2,75,3],/^макарон|^паста(?:$| сухая)|^спагетти|^пенне|^фузилли|^феттучини|^фарфалле/u],
  ['rice','Рис','г',500,240,90,90,[365,7,1,80,1],/^рис(?: белый)?$/u],
  ['chicken','Куриное филе','г',950,2650,1,1,[120,23,3,0,0],/курин[а-я]* (?:филе|грудк)|филе курин|^куриц[аы]$/u],
  ['beef','Говядина без кости','г',200,1398,1,1,[170,21,9,0,0],/^говядин|говяжий фарш/u],
  ['fish','Филе форели','г',500,2345,0,0,[148,21,7,0,0],/форел/u],
  ['salmon','Лосось','г',1000,11590,0,0,[208,20,13,0,0],/лосос|семг/u],
  ['shrimp','Креветки очищенные замороженные','г',500,4320,0,0,[85,20,1,0,0],/кревет/u],
  ['eggs','Яйца куриные','шт.',10,850,14,14,[143,13,10,1,0],/(?:^| )(?:яйца|яйцо|яиц)(?: |$)/u,50],
  ['carrot','Морковь','г',1000,295,5,5,[41,1,0,10,3],/^морков/u],
  ['potato','Картофель','г',1000,235,14,14,[77,2,0,18,2],/^картофел|^картош/u],
  ['onion','Репчатый лук','г',1000,295,14,14,[40,1,0,9,2],/^лук$|репчат[а-я]* лук|лук репчат/u,110],
  ['cabbage','Капуста белокочанная','г',1000,125,5,2,[25,1,0,6,3],/капуст[а-я]* (?:белокочан|свеж)|^капуста$/u],
  ['tomato','Помидоры','г',1000,990,3,3,[18,1,0,4,1],/^помидор|^томат[ыа]?$|^томаты черри/u,120],
  ['cucumber','Огурцы','г',1000,845,3,2,[15,1,0,4,1],/^огур[еццы]/u,150],
  ['banana','Бананы','г',1000,630,4,4,[89,1,0,23,3],/^банан/u,120],
  ['apple','Яблоки','г',1000,495,7,7,[52,0,0,14,2],/^яблок/u,165],
  ['milk','Молоко','мл',450,320,7,2,[52,3,2.5,5,0],/^молоко(?!.*(?:кокос|овсян|миндал|сгущ))/u],
  ['yogurt','Йогурт натуральный','г',230,390,5,1,[63,5,3,5,0],/^йогурт(?: натуральн[а-я]*| без добавок|$)/u],
  ['curd','Творог','г',200,630,4,1,[121,17,5,2,0],/^творог/u],
  ['cream','Сливки','мл',200,590,5,1,[206,3,20,4,0],/^сливки(?!.*(?:кокос|растител))/u],
  ['bread','Цельнозерновой хлеб','г',630,805,4,3,[252,12,4,43,6],/цельнозернов[а-я]* хлеб|хлеб цельнозернов/u],
  ['oil','Подсолнечное масло','мл',1000,840,90,90,[884,0,100,0,0],/(?:подсолнечн[а-я]*|растительн[а-я]*|оливков[а-я]*) масл|масло (?:подсолнечн|оливков|растительн)/u,null,.92],
  ['butter','Сливочное масло','г',200,650,0,0,[717,1,81,0,0],/сливочн[а-я]* масл|масло сливочн/u],
  ['flour','Пшеничная мука','г',1000,250,0,0,[364,10,1,76,3],/^мука(?: пшенич|$)|пшенич[а-я]* мука/u],
  ['sugar','Сахар','г',0,0,0,0,[387,0,0,100,0],/^сахар$/u],
  ['garlic','Чеснок','г',1000,995,0,0,[149,6,0,33,2],/^(?:зубчи[а-я]* )?чеснок/u,4],
  ['hard-cheese','Твёрдый сыр','г',200,754,0,0,[395,25,32,2,0],/^(?:(?:полу)?твердый сыр|сыр (?:полу)?твердый|сыр чеддер|чеддер|гауда|эдам)$/u],
  ['fresh-herbs','Свежая зелень','г',40,255,0,0,[36,3,1,6,3],/^(?:смешанная )?зелень$/u,40],
  ['cheese','Пармезан','г',0,0,0,0,[431,38,29,4,0],/пармезан/u],
  ['yogurt-greek','Греческий йогурт','г',0,0,0,0,[73,10,2,4,0],/греч[а-я]* йогурт|йогурт греч/u],
  ['zucchini','Кабачок','г',0,0,0,0,[17,1,0,3,1],/кабач|цукини/u],
  ['pepper','Сладкий перец','г',0,0,0,0,[26,1,0,6,2],/сладк[а-я]* перец|болгарск[а-я]* перец|перец сладк|перец болгар/u],
  ['mushroom','Шампиньоны','г',0,0,0,0,[22,3,0,3,1],/шампиньон/u],
  ['lemon','Лимон','г',1000,525,0,0,[29,1,0,9,3],/^лимон(?:ы|а)?$/u,60],
  ['beet','Свёкла','г',0,0,0,0,[43,2,0,10,3],/^свекл/u],
  ['brown-rice','Бурый рис','г',0,0,0,0,[367,8,3,76,4],/бур[а-я]* рис|рис бур/u],
  ['white-bread','Пшеничный хлеб','г',0,0,0,0,[266,9,3,49,3],/^хлеб(?: белый| пшеничный)?$/u],
  ['dried-chickpeas','Нут сухой','г',0,0,0,0,[378,20,6,63,12],/^нут(?: сухой)?$/u],
  ['salt','Соль','г',1000,135,0,0,[0,0,0,0,0],/^соль/u],
  ['water','Вода','мл',0,0,0,0,[0,0,0,0,0],/^вода(?: питьевая| фильтрованная)?$/u],
  ['black-pepper','Чёрный перец','г',30,95,0,0,[251,10,3,64,25],/^(?:перец(?: черный)?(?: молотый)?|черный (?:молотый )?перец)$/u],
  ['dill','Укроп','г',40,255,0,0,[43,3.5,1.1,7,2.1],/^укроп$/u,40],
  ['parsley','Петрушка','г',0,0,0,0,[36,3,1,6,3],/^петрушк/u,40],
  ['sour-cream','Сметана','г',90,190,0,0,[193,2.5,18,4,0],/^сметан/u],
  ['honey','Мёд','г',0,0,0,0,[304,0.3,0,82,0],/^мед/u],
  ['canned-salmon','Лосось консервированный','г',0,0,0,0,[136,23,5,0,0],/лосос|семг/u],
  ['cooked-pasta','Варёные макароны','г',0,0,0,0,[158,6,1,31,2],/паста|макарон|спагетти|пенне|фузилли/u],
  ['cooked-rice','Варёный рис','г',0,0,0,0,[130,3,0,28,0.4],/рис/u],
  ['cooked-buckwheat','Варёная гречка','г',0,0,0,0,[92,3,1,20,3],/греч/u],
  ['cooked-lentils','Варёная чечевица','г',0,0,0,0,[116,9,0.4,20,8],/чечевиц/u],
  ['cooked-chickpeas','Варёный нут','г',0,0,0,0,[164,9,3,27,8],/нут/u],
  ['coconut','Кокосовое молоко','мл',0,0,0,0,[197,2,21,3,0],/кокосов[а-я]* молоко|молоко кокос/u],
];

export const food = Object.fromEntries(foods.map(
  ([id,name,unit,pack,price,sealed,open,nutrients,match,piece,density]) =>
    [id,{id,name,unit,pack,price,sealed,open,nutrients,match,piece,density}],
));

const cookingState = /варены[а-я]*|отварн[а-я]*|готов[а-я]*|запечен[а-я]*|жарен[а-я]*/u;
const normalize = text => String(text ?? '').toLowerCase().replaceAll('ё','е').replace(/[^\p{L}\p{N}]+/gu,' ').trim();

function weight(amount, unit, product) {
  const teaspoonGrams = {'salt':6,'black-pepper':2.3,sugar:4.2,butter:4.7,honey:7,flour:2.6,dill:0.35,parsley:0.35};
  const spoonWeight = teaspoonGrams[product.id] ?? (product.density || 1) * 5;
  switch (normalize(unit)) {
    case 'г': case 'гр': case 'грамм': case 'граммов': return amount;
    case 'кг': return amount * 1000;
    case 'мл': return amount * (product.density || 1);
    case 'л': return amount * 1000 * (product.density || 1);
    case 'шт': case 'штука': case 'штук': case 'штуки': return product.piece ? amount * product.piece : 0;
    case 'ст л': case 'ст ложка': case 'столовая ложка': return 3 * amount * spoonWeight;
    case 'ч л': case 'ч ложка': case 'чайная ложка': return amount * spoonWeight;
    case 'зубч': case 'зубчик': case 'зубчика': case 'зубчиков': return product.id === 'garlic' ? 4 * amount : 0;
    case 'щепотка': case 'щепотки': return amount * 0.3;
    case 'пучок': case 'пучка': return product.piece ? product.piece * amount : 0;
    case 'стакан': case 'стакана': {
      const cupGrams = {pasta:100,rice:185,buckwheat:170,oats:80,flour:125,sugar:200};
      return amount * (cupGrams[product.id] ?? (product.unit === 'мл' ? 240 * (product.density || 1) : 0));
    }
    default: return 0;
  }
}

function foodFor(item) {
  if (Object.hasOwn(food, item.foodId)) return food[item.foodId];
  const name = normalize(String(item.name ?? '').replace(/\([^)]*\)/gu, ' '));
  const cooked = cookingState.test(name) && Object.values(food).find(entry => entry.id.startsWith('cooked-') && entry.match.test(name));
  if (cooked) return cooked;
  if (/консерв/u.test(name) && food['canned-salmon'].match.test(name)) return food['canned-salmon'];
  const identity = name.replace(/(?:^| )(?:свеж[а-я]*|очищенн[а-я]*|нарезанн[а-я]*|по вкусу)(?= |$)/gu, ' ').replace(/ +/gu, ' ').trim();
  const product = Object.values(food).find(entry => !/^(?:cooked-|canned-)/u.test(entry.id) && entry.match.test(identity));
  if (product?.id === 'cream') {
    const fat = Number(String(item.name).match(/(\d+(?:[.,]\d+)?)\s*%/u)?.[1].replace(',', '.'));
    if (fat > 0 && fat < 50) return {...product, nutrients:[26+9*fat,3,fat,4,0]};
  }
  return product;
}

export function recipeNutrition(recipe) {
  const totals = [0,0,0,0,0];
  let matched = 0;
  const missingIngredients = [];
  for (const item of recipe.ingredients || []) {
    const product = foodFor(item);
    const amount = Number(item.amount);
    const grams = product && Number.isFinite(amount) && amount > 0 ? weight(amount, item.unit, product) : 0;
    if (!product || (!grams && product.nutrients.some(Boolean))) {
      missingIngredients.push(item.name);
      continue;
    }
    matched++;
    product.nutrients.forEach((value, i) => { totals[i] += value * grams / 100; });
  }
  if (!matched) return null;
  const [kcal,protein,fat,carbs,fiber] = totals.map(value => value / Math.max(1, Number(recipe.servings) || 1));
  return {kcal,protein,fat,carbs,fiber,matched,missing:missingIngredients.length,missingIngredients};
}

export function weeklyIngredient(item) {
  const product = foodFor(item);
  if (!product) return null;
  const grams = weight(Number(item.amount), item.unit, product);
  const amount = product.unit === 'шт.' ? grams / product.piece
    : product.unit === 'мл' ? grams / (product.density || 1) : grams;
  return Number.isFinite(amount) && amount > 0 ? {id:product.id, amount} : null;
}

// Alternative packs from the City catalogue. Weighted products have a minimum
// order weight and a step expressed in the same units as the reference pack.
const referenceOffers = {
  oil:[{pack:500,price:400}],
  cheese:[{pack:50,price:790},{pack:150,price:1690},{pack:1000,price:8990,minimum:200,step:200}],
  salmon:[{pack:1000,price:11590,minimum:500,step:500},{pack:300,price:6550}],
  lemon:[{pack:1000,price:525,minimum:1000,step:1000}],
  tomato:[{pack:1000,price:1590,minimum:500,step:100},{pack:1000,price:990,minimum:1000,step:1000}],
  'hard-cheese':[{pack:1000,price:3770,minimum:200,step:200}],
  carrot:[{pack:1000,price:295,minimum:700,step:700}],
  potato:[{pack:1000,price:235,minimum:2000,step:2000}],
  onion:[{pack:1000,price:295,minimum:1000,step:1000}],
  cucumber:[{pack:1000,price:845,minimum:1000,step:1000}],
  garlic:[{pack:1000,price:995,minimum:300,step:300},{pack:100,price:615}],
  'black-pepper':[{pack:30,price:95}],
};

export function referenceIngredientCost(item, scale = 1) {
  const product = foodFor(item);
  if (!product) return null;
  if (product.id === 'water') return 0;
  const offers = referenceOffers[product.id] || (product.pack && product.price ? [product] : []);
  const grams = weight(Number(item.amount) * scale, item.unit, product);
  const amount = product.unit === 'шт.' ? grams / product.piece
    : product.unit === 'мл' ? grams / (product.density || 1) : grams;
  if (!offers.length || !Number.isFinite(amount) || amount <= 0) return null;
  return Math.min(...offers.map(({pack,price,minimum,step}) => minimum
    ? (minimum + Math.max(0, Math.ceil((amount - minimum) / step - 1e-9)) * step) * price / pack
    : Math.ceil(amount / pack - 1e-9) * price));
}

export function recipePriceEstimate(items, productsByItem) {
  let amount = 0;
  let missing = 0;
  for (const [index, item] of items.entries()) {
    if (foodFor(item)?.id === 'water') continue;
    const purchases = (productsByItem[index] || []).filter(product => !product.substitute)
      .map(product => product.purchaseCost).filter(value => Number.isFinite(value) && value > 0);
    if (purchases.length) amount += Math.min(...purchases);
    else missing++;
  }
  return {amount:missing ? null : amount, missing};
}

export const nutritionDietLabels = {
  vegetarian:'Без мяса и рыбы', pescatarian:'Рыба и морепродукты, без мяса', vegan:'Растительная',
  dairyFree:'Без молочного', glutenFree:'Без глютена',
};

export function effectiveDiets(primary, local = []) {
  const additions = {pescatarian:[],vegan:['vegetarian','dairyFree'],
    vegetarian:['vegetarian'],dairyFree:['dairyFree'],glutenFree:['glutenFree']};
  return [...new Set([...local, ...(additions[primary] || [])])];
}

export function matchesKitchenDiet(recipe, diet) {
  if (!diet) return true;
  if (effectiveDiets(diet).some(rule => recipe[rule] !== true)) return false;
  const ingredients = (recipe.ingredients || []).map(item => normalize(item.name));
  const terrestrialMeat = /куриц|курин|цыплен|говя|теля|свин|баран|бекон|ветчин|колбас|индей|индюш|утино|кролик|фарш мяс|мяс[аоуэ]|куряч|(?:^| )сал[оа](?: |$)|chicken|beef|pork|lamb|turkey|duck|meat/u;
  const eggs = /(?:^| )(?:яйц|яиц|яичн|меланж|eggs?)/u;
  if (['pescatarian','vegetarian','vegan'].includes(diet) && ingredients.some(name => terrestrialMeat.test(name) && !eggs.test(name))) return false;
  if (['vegetarian','vegan'].includes(diet) && ingredients.some(name => /рыб|лосос|семг|форел|кревет|миди|кальмар|тунец|треск|селед|скумбри|анчоус|fish|salmon|shrimp|tuna/u.test(name))) return false;
  const milk = name => !/кокосов|соев|овсян|миндал|растительн/u.test(name) &&
    /(?:^| )(?:молок[ао]|творог|сыр|сливки|кефир|йогурт|сметан[аы]|сливочное масло|масло сливочное)(?: |$)/u.test(name);
  if (['vegan','dairyFree'].includes(diet) && ingredients.some(milk)) return false;
  if (diet === 'vegan') return !ingredients.some(name => eggs.test(name) ||
    /(?:^| )(?:мед|желатин|майонез|honey|gelatin)(?: |$)/u.test(name));
  return true;
}
