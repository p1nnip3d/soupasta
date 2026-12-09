// Generic raw ingredient values per 100 g, rounded. USDA FoodData Central:
// https://fdc.nal.usda.gov/ . Canned chickpeas are measured after draining.
const foods = [
  ['oats','Овсяные хлопья','г',500,145,90,90,[379,13,7,68,10],/^овсян[а-я]* (?:хлопья|крупа)|^овсянка$/u],
  ['buckwheat','Гречневая крупа','г',500,255,90,90,[343,13,3,72,10],/^гречк[аи]|гречнев[а-я]* крупа|крупа гречнев/u],
  ['lentils','Красная чечевица','г',400,530,90,90,[352,25,1,63,11],/чечевиц/u],
  ['chickpeas','Нут консервированный (вес без жидкости)','г',240,490,90,1,[139,7,3,23,6],/нут.*консерв|консерв.*нут/u],
  ['pasta','Макароны','г',450,390,90,90,[371,13,2,75,3],/^макарон|^паста$|^спагетти|^пенне|^феттучини/u],
  ['rice','Рис','г',500,240,90,90,[365,7,1,80,1],/^рис(?: белый)?$/u],
  ['chicken','Куриное филе','г',950,2650,1,1,[120,23,3,0,0],/курин[а-я]* (?:филе|грудк)|филе курин|^куриц[аы]$/u],
  ['beef','Говядина без кости','г',200,1398,1,1,[170,21,9,0,0],/^говядин|говяжий фарш/u],
  ['fish','Филе форели','г',500,2345,0,0,[148,21,7,0,0],/форел/u],
  ['salmon','Лосось','г',0,0,0,0,[208,20,13,0,0],/лосос|семг/u],
  ['shrimp','Креветки очищенные замороженные','г',500,4320,0,0,[85,20,1,0,0],/кревет/u],
  ['eggs','Яйца куриные','шт.',10,850,14,14,[143,13,10,1,0],/(?:^| )(?:яйца|яйцо|яиц)(?: |$)/u,50],
  ['carrot','Морковь','г',1000,295,5,5,[41,1,0,10,3],/^морков/u],
  ['potato','Картофель','г',1000,235,14,14,[77,2,0,18,2],/^картофел|^картош/u],
  ['onion','Репчатый лук','г',1000,295,14,14,[40,1,0,9,2],/^лук$|репчат[а-я]* лук|лук репчат/u],
  ['cabbage','Капуста белокочанная','г',1000,125,5,2,[25,1,0,6,3],/капуст[а-я]* (?:белокочан|свеж)|^капуста$/u],
  ['tomato','Помидоры','г',1000,990,3,3,[18,1,0,4,1],/^помидор|^томат[ыа]?$|^томаты черри/u],
  ['cucumber','Огурцы','г',1000,845,3,2,[15,1,0,4,1],/^огур[еццы]/u],
  ['banana','Бананы','г',1000,630,4,4,[89,1,0,23,3],/^банан/u,120],
  ['apple','Яблоки','г',1000,495,7,7,[52,0,0,14,2],/^яблок/u,165],
  ['milk','Молоко','мл',450,320,7,2,[52,3,2.5,5,0],/^молоко(?!.*(?:кокос|овсян|миндал|сгущ))/u],
  ['yogurt','Йогурт натуральный','г',230,390,5,1,[63,5,3,5,0],/^йогурт(?: натуральн[а-я]*| без добавок|$)/u],
  ['curd','Творог','г',200,630,4,1,[121,17,5,2,0],/^творог/u],
  ['cream','Сливки','мл',200,990,5,1,[206,3,20,4,0],/^сливки(?!.*(?:кокос|растител))/u],
  ['bread','Цельнозерновой хлеб','г',630,805,4,3,[252,12,4,43,6],/цельнозернов[а-я]* хлеб|хлеб цельнозернов/u],
  ['oil','Подсолнечное масло','мл',1000,840,90,90,[884,0,100,0,0],/(?:подсолнечн[а-я]*|растительн[а-я]*|оливков[а-я]*) масл|масло (?:подсолнечн|оливков|растительн)/u,null,.92],
  ['butter','Сливочное масло','г',0,0,0,0,[717,1,81,0,0],/сливочн[а-я]* масл|масло сливочн/u],
  ['flour','Пшеничная мука','г',0,0,0,0,[364,10,1,76,3],/^мука(?: пшенич|$)|пшенич[а-я]* мука/u],
  ['sugar','Сахар','г',0,0,0,0,[387,0,0,100,0],/^сахар$/u],
  ['garlic','Чеснок','г',0,0,0,0,[149,6,0,33,2],/^(?:зубчи[а-я]* )?чеснок/u,4],
  ['cheese','Пармезан','г',0,0,0,0,[431,38,29,4,0],/пармезан/u],
  ['yogurt-greek','Греческий йогурт','г',0,0,0,0,[73,10,2,4,0],/греч[а-я]* йогурт|йогурт греч/u],
  ['zucchini','Кабачок','г',0,0,0,0,[17,1,0,3,1],/кабач|цукини/u],
  ['pepper','Сладкий перец','г',0,0,0,0,[26,1,0,6,2],/сладк[а-я]* перец|болгарск[а-я]* перец|перец сладк|перец болгар/u],
  ['mushroom','Шампиньоны','г',0,0,0,0,[22,3,0,3,1],/шампиньон/u],
  ['lemon','Лимон','г',0,0,0,0,[29,1,0,9,3],/^лимон(?:ы|а)?$/u,60],
  ['beet','Свёкла','г',0,0,0,0,[43,2,0,10,3],/^свекл/u],
  ['brown-rice','Бурый рис','г',0,0,0,0,[367,8,3,76,4],/бур[а-я]* рис|рис бур/u],
  ['white-bread','Пшеничный хлеб','г',0,0,0,0,[266,9,3,49,3],/^хлеб(?: белый| пшеничный)?$/u],
  ['dried-chickpeas','Нут сухой','г',0,0,0,0,[378,20,6,63,12],/^нут(?: сухой)?$/u],
  ['coconut','Кокосовое молоко','мл',0,0,0,0,[197,2,21,3,0],/кокосов[а-я]* молоко|молоко кокос/u],
];

export const food = Object.fromEntries(foods.map(
  ([id,name,unit,pack,price,sealed,open,nutrients,match,piece,density]) =>
    [id,{id,name,unit,pack,price,sealed,open,nutrients,match,piece,density}],
));

const waterAndSpices = /^(?:вода(?: питьевая)?|соль(?: морская| по вкусу)?|перец(?: черный)?(?: молотый)?|черный (?:молотый )?перец)$/u;
const cookingState = /варены[а-я]*|отварн[а-я]*|готов[а-я]*|запечен[а-я]*|жарен[а-я]*/u;
const normalize = text => String(text ?? '').toLowerCase().replaceAll('ё','е').replace(/[^\p{L}\p{N}]+/gu,' ').trim();

function weight(amount, unit, product) {
  switch (normalize(unit)) {
    case 'г': case 'гр': case 'грамм': case 'граммов': return amount;
    case 'кг': return amount * 1000;
    case 'мл': return amount * (product.density || 1);
    case 'л': return amount * 1000 * (product.density || 1);
    case 'шт': case 'штука': case 'штук': case 'штуки': return product.piece ? amount * product.piece : 0;
    case 'ст л': case 'ст ложка': return ['мл','г'].includes(product.unit) && ['oil','butter','cream','milk','yogurt','yogurt-greek'].includes(product.id) ? 15 * amount * (product.density || 1) : 0;
    case 'ч л': case 'ч ложка': return ['oil','butter','sugar'].includes(product.id) ? 5 * amount * (product.density || 1) : 0;
    case 'зубчик': case 'зубчика': return product.id === 'garlic' ? 4 * amount : 0;
    default: return 0;
  }
}

export function recipeNutrition(recipe) {
  const totals = [0,0,0,0,0];
  let matched = 0;
  let missing = 0;
  for (const item of recipe.ingredients || []) {
    const name = normalize(item.name);
    if (waterAndSpices.test(name)) continue;
    const amount = Number(item.amount);
    // Raw and cooked grains have different nutrient density per gram.
    const incompatible = cookingState.test(name) && /рис|греч|чечевиц|нут|макарон|паст/.test(name);
    const product = !incompatible && (Object.hasOwn(food,item.foodId) ? food[item.foodId] : Object.values(food).find(food => food.match.test(name)));
    const grams = product && Number.isFinite(amount) && amount > 0 ? weight(amount, item.unit, product) : 0;
    if (!grams) { missing++; continue; }
    matched++;
    product.nutrients.forEach((value, i) => { totals[i] += value * grams / 100; });
  }
  if (!matched) return null;
  const [kcal,protein,fat,carbs,fiber] = totals.map(value => value / Math.max(1, Number(recipe.servings) || 1));
  return {kcal,protein,fat,carbs,fiber,matched,missing};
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
