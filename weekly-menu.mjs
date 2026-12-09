import { food, matchesKitchenDiet, recipeNutrition } from './food-nutrition.mjs';
import { matchingAllergy } from './kitchen-preferences.mjs';

export const weekDays = ['Понедельник','Вторник','Среда','Четверг','Пятница','Суббота','Воскресенье'];
export const mealLabels = {breakfast:'Завтрак',lunch:'Обед',dinner:'Ужин'};
export const weekDefaults = {
  budget:0, people:1, times:{breakfast:15,lunch:35,dinner:45},
  training:[], shopping:[0,3], prep:'none', likes:'', avoid:'', fiber:false, prices:{},
};
const categories = {breakfast:'ЗАВТРАК',lunch:'ОБЕД',dinner:'УЖИН'};
const animal = new Set(['poultry','meat','fish','seafood','eggs']);
const proteinRotation = ['poultry','plant','fish','eggs','meat','plant','seafood'];
const proteinTerms = {poultry:'мясо птица курица',meat:'мясо говядина',fish:'рыба форель',seafood:'морепродукты креветки',eggs:'яйца',plant:'бобовые',dairy:'молочное'};

const vegetables = new Set(['carrot','cabbage','tomato','cucumber','banana','apple']);
const dairy = new Set(['milk','cream','yogurt','curd']);
const gluten = new Set(['pasta','bread','oats']);

function dish(id, title, slots, time, protein, artKey, items, steps, batch = false) {
  const ingredients = Object.entries(items).map(([foodId,amount]) => ({foodId,amount,unit:food[foodId].unit,name:food[foodId].name}));
  return {
    id, title, slots, time, protein, artKey, ingredients, steps, batch, servings:1,
    vegetarian:!['poultry','meat','fish','seafood'].includes(protein),
    dairyFree:!ingredients.some(({foodId}) => dairy.has(foodId)),
    glutenFree:!ingredients.some(({foodId}) => gluten.has(foodId)),
    produce:ingredients.reduce((sum,item) => sum + (vegetables.has(item.foodId) ? item.amount : 0),0),
  };
}

const dishes = [
  dish('oats-apple','Овсянка с яблоком и молоком',['breakfast'],10,'dairy','porridge',{oats:75,milk:200,apple:140},[
    'Доведи молоко до тихого кипения и всыпь хлопья.', 'Вари на слабом огне, помешивая, до мягкости хлопьев.', 'Нарежь яблоко и добавь в тёплую кашу.']),
  dish('oats-banana','Овсянка с бананом',['breakfast'],10,'plant','porridge',{oats:90,banana:140},[
    'Залей хлопья водой по инструкции на упаковке.', 'Вари на слабом огне до мягкости.', 'Разомни банан и перемешай с кашей.']),
  dish('yogurt-oats','Йогурт с овсянкой и яблоком',['breakfast'],5,'dairy','porridge',{yogurt:200,oats:55,apple:150},[
    'Насыпь хлопья быстрого приготовления в миску.', 'Добавь йогурт и перемешай.', 'Нарежь яблоко кубиками и выложи сверху.']),
  dish('curd-banana','Творог с бананом и яблоком',['breakfast'],5,'dairy','porridge',{curd:190,banana:130,apple:140},[
    'Разомни творог вилкой.', 'Нарежь яблоко и банан.', 'Выложи фрукты на творог и подавай.']),
  dish('eggs-toast','Яичница с помидорами и тостом',['breakfast'],12,'eggs','omelet',{eggs:2,tomato:120,bread:100,oil:7},[
    'Нарежь помидор и прогрей его на сковороде с маслом.', 'Добавь яйца и готовь, пока белок и желток не схватятся.', 'Подсуши хлеб и подай к яйцам.']),
  dish('chickpea-toast','Тосты с нутом и огурцом',['breakfast','lunch'],10,'plant','sandwich',{bread:105,chickpeas:150,cucumber:140,oil:10},[
    'Слей жидкость с нута и разомни его с маслом.', 'Подсуши хлеб на сухой сковороде.', 'Выложи нут на хлеб, добавь ломтики огурца.']),
  dish('quick-chickpeas','Нут с помидором и яблоком',['breakfast'],5,'plant','salad',{chickpeas:185,tomato:175,apple:145,oil:12},[
    'Слей жидкость с консервированного нута и промой его.', 'Нарежь помидор и смешай с нутом и маслом.', 'Подай с вымытым яблоком.']),
  dish('buckwheat-milk','Гречневая каша с молоком и яблоком',['breakfast'],20,'dairy','buckwheat',{buckwheat:90,milk:200,apple:130},[
    'Промой гречку и отвари в воде до мягкости.', 'Добавь молоко и доведи кашу до лёгкого кипения.', 'Нарежь яблоко и добавь при подаче.']),
  dish('potato-omelet','Картофельный омлет',['breakfast','dinner'],20,'eggs','omelet',{eggs:3,potato:240,tomato:115,oil:12},[
    'Нарежь картофель тонкими ломтиками и обжарь с маслом до мягкости.', 'Добавь мелко нарезанный помидор и взбитые яйца.', 'Накрой крышкой и готовь, пока омлет не схватится в центре.']),
  dish('lentil-soup','Суп из красной чечевицы',['lunch','dinner'],30,'plant','soup',{lentils:110,potato:160,carrot:95,onion:50,tomato:90,oil:11},[
    'Промой чечевицу, нарежь овощи.', 'Пассеруй лук и морковь в кастрюле с маслом.', 'Добавь помидор, картофель, чечевицу и воду. Вари до мягкости.'],true),
  dish('chicken-soup','Куриный суп с картофелем',['lunch','dinner'],35,'poultry','soup',{chicken:165,potato:280,carrot:100,onion:60,bread:80,oil:10},[
    'Нарежь курицу и овощи отдельными ножами или вымой доску и нож после курицы.', 'Вари курицу в воде до полной готовности, затем добавь картофель и морковь.', 'Довари овощи до мягкости. Подавай суп с хлебом.'],true),
  dish('chickpea-salad','Салат с нутом, огурцом и помидором',['lunch','dinner'],12,'plant','salad',{chickpeas:210,cucumber:150,tomato:160,bread:95,oil:15},[
    'Слей жидкость с нута и промой зёрна.', 'Нарежь огурцы и помидоры, смешай с нутом.', 'Заправь маслом и подай с хлебом.']),
  dish('chickpea-potato','Картофель с нутом и капустой',['lunch','dinner'],30,'plant','dinner',{chickpeas:170,potato:330,cabbage:180,onion:55,oil:16},[
    'Отвари нарезанный картофель до мягкости.', 'Потуши лук и шинкованную капусту на сковороде с маслом.', 'Добавь промытый нут и картофель, прогрей и перемешай.'],true),
  dish('buckwheat-lentils','Гречка с чечевицей и морковью',['lunch','dinner'],30,'plant','buckwheat',{buckwheat:115,lentils:75,carrot:135,onion:55,oil:15},[
    'Промой гречку и чечевицу. Отвари по инструкции на разных конфорках.', 'Обжарь нарезанные лук и морковь в масле.', 'Смешай с гречкой и чечевицей, прогрей на слабом огне.'],true),
  dish('rice-chickpeas','Рис с нутом и морковью',['lunch','dinner'],35,'plant','rice',{rice:110,chickpeas:170,carrot:130,onion:65,oil:14},[
    'Промой и отвари рис до мягкости.', 'На сковороде протуши лук и морковь с маслом.', 'Добавь промытый нут, перемешай со свежим рисом и прогрей.']),
  dish('cabbage-lentils','Тушёная капуста с чечевицей',['lunch','dinner'],35,'plant','dinner',{cabbage:260,lentils:135,carrot:105,onion:50,oil:17},[
    'Отвари красную чечевицу до мягкости.', 'Обжарь лук с морковью, добавь нашинкованную капусту и немного воды.', 'Туши до мягкости капусты, затем добавь чечевицу и прогрей.'],true),
  dish('pasta-tomato','Паста с томатами и нутом',['lunch','dinner'],25,'plant','pasta',{pasta:110,chickpeas:125,tomato:215,onion:50,oil:14},[
    'Отвари макароны по инструкции.', 'Обжарь лук и протуши с нарезанными помидорами.', 'Добавь промытый нут и готовые макароны, перемешай с соусом.'],true),
  dish('chicken-buckwheat','Курица с гречкой и морковью',['lunch','dinner'],30,'poultry','chicken',{chicken:180,buckwheat:120,carrot:155,onion:50,oil:16},[
    'Промой и отвари гречку до мягкости.', 'Обжарь кусочки курицы с луком и морковью до полной готовности. Проверь температуру внутри курицы, она должна быть не ниже 74 °C.', 'Перемешай курицу и овощи с гречкой и подавай.'],true),
  dish('beef-buckwheat','Тушёная говядина с гречкой',['dinner'],45,'meat','buckwheat',{beef:150,buckwheat:115,carrot:120,onion:65,oil:16},[
    'Нарежь говядину небольшими кусочками и подрумянь с маслом.', 'Добавь лук, морковь и воду. Туши до мягкости и полной готовности мяса.', 'Отвари гречку и подай с мясом и овощами.'],true),
  dish('trout-potatoes','Форель с картофелем и салатом',['dinner'],30,'fish','salmon',{fish:180,potato:320,cucumber:105,tomato:110,oil:18},[
    'Отвари картофель, нарежь огурец и помидор.', 'Обсуши филе форели. Приготовь на сковороде с маслом до 63 °C в толстой части.', 'Подай рыбу с картофелем и салатом.']),
  dish('shrimp-rice','Креветки с рисом и морковью',['dinner'],35,'seafood','rice',{shrimp:170,rice:125,carrot:170,onion:50,oil:17},[
    'Отвари рис по инструкции и разморозь креветки в холодильнике или прямо перед приготовлением по инструкции на упаковке.', 'Пассеруй лук и морковь, добавь креветки и готовь до непрозрачной мякоти.', 'Перемешай с горячим рисом и подавай сразу.']),
  dish('cream-pasta','Паста с курицей и сливками',['dinner'],30,'poultry','pasta',{pasta:110,chicken:160,cream:100,carrot:110,onion:50,oil:8},[
    'Отвари макароны по инструкции на упаковке.', 'Обжарь курицу с луком и морковью до полной готовности курицы и внутренней температуры 74 °C.', 'Влей сливки, прогрей соус, затем смешай с макаронами.'],true),
  dish('cream-potatoes','Картофель с чечевицей в сливках',['lunch','dinner'],30,'plant','dinner',{potato:325,lentils:95,cream:100,cabbage:125,onion:45,oil:6},[
    'Отвари чечевицу и картофель до мягкости.', 'Потуши капусту и лук с маслом и парой ложек воды.', 'Добавь картофель и чечевицу, влей сливки и прогрей.'],true),
  dish('eggs-buckwheat','Гречка с яйцом и овощами',['lunch','dinner'],25,'eggs','buckwheat',{buckwheat:115,eggs:3,carrot:120,tomato:115,oil:14},[
    'Промой и отвари гречку, яйца свари вкрутую.', 'Протуши мелкую морковь и помидоры на сковороде.', 'Перемешай гречку с овощами, добавь очищенные яйца.'],true),
];

const clamp = (value, min, max) => Math.min(max, Math.max(min, value));
const int = (value, min, max, fallback) => Number.isFinite(Number(value)) ? clamp(Math.round(Number(value)),min,max) : fallback;
const parts = value => String(value ?? '').toLowerCase().replaceAll('ё','е').split(/[,;\n]+/u).map(word => word.trim()).filter(Boolean);
const contains = (text, word) => text.split(/[^\p{L}\p{N}]+/u).some(part => part === word
  || (word.length >= 5 && part.startsWith(word.replace(/[аыиуя]$/u,'')))) || (word.includes(' ') && text.includes(word));
const numbers = value => [...new Set((Array.isArray(value) ? value : []).filter(n => Number.isInteger(n) && n >= 0 && n < 7))].sort();

export function normalizeWeekSettings(input = {}) {
  const times = Object.fromEntries(Object.keys(mealLabels).map(key =>
    [key,int(input.times?.[key],0,180,weekDefaults.times[key])]));
  const prices = Object.fromEntries(Object.keys(food).flatMap(key => {
    const value = input.prices?.[key];
    const pack = Number(value?.pack);
    const price = Number(value?.price);
    return Number.isFinite(pack) && pack > 0 && pack <= 10000 && Number.isFinite(price) && price > 0 && price <= 1e6
      ? [[key,{pack,price}]] : [];
  }));
  const shopping = numbers(input.shopping);
  return {
    budget:int(input.budget,0,10_000_000,0), people:int(input.people,1,8,1), times,
    training:numbers(input.training), shopping:shopping.length ? shopping : weekDefaults.shopping,
    prep:['breakfast','lunch','twoLunches'].includes(input.prep) ? input.prep : 'none',
    likes:String(input.likes ?? '').slice(0,400), avoid:String(input.avoid ?? '').slice(0,400),
    fiber:input.fiber === true, prices,
  };
}

export function weeklyProducts() {
  const used = new Set(dishes.flatMap(dish => dish.ingredients.map(item => item.foodId)));
  return [...used].map(key => {
    const {id,name,unit,pack,price} = food[key];
    return {id,name,unit,pack,price};
  });
}

function amountFor(item, factor) {
  return Math.max(1,Math.round(item.amount * factor));
}

function combineNutrition(meals) {
  return Object.fromEntries(['kcal','protein','fat','carbs','fiber'].map(key =>
    [key,meals.reduce((sum,meal) => sum + (meal.nutrition?.[key] || 0),0)]));
}

function makeRecipe(recipe, day, slot, scale, people, extra) {
  const factor = scale * people * (1 + extra);
  return {
    id:`week-${day}-${slot}-${recipe.id}`, source:'local', title:recipe.title,
    description:extra ? `Приготовь ещё ${people * extra} порц. для следующих приёмов пищи.` : 'Блюдо из твоего недельного меню.',
    category:categories[slot], time:recipe.time, difficulty:'Легко', servings:people * (1 + extra),
    ingredients:recipe.ingredients.map(item => ({...item,amount:amountFor(item,factor)})),
    steps:recipe.steps, vegetarian:recipe.vegetarian, dairyFree:recipe.dairyFree, glutenFree:recipe.glutenFree,
    artKey:recipe.artKey, art:'linear-gradient(135deg,#f0dcaf,#e8c5a5)',
  };
}

function shoppingList(needed, settings, quotes) {
  const purchases = new Map();
  for (const [key, uses] of needed) {
    const product = food[key];
    const quote = quotes[key];
    if (!quote?.price || !quote.pack) return null;
    const packages = [];
    for (const {day, amount} of uses) {
      let remaining = amount;
      for (const pack of packages) {
        if (pack.until < day || !pack.remaining) continue;
        const use = Math.min(remaining, pack.remaining);
        pack.remaining -= use;
        remaining -= use;
        if (!remaining) break;
      }
      if (!remaining) continue;
      const buy = settings.shopping.filter(date => date <= day && day - date <= product.sealed).at(-1) ?? day;
      const count = Math.ceil(remaining / quote.pack);
      packages.push({remaining:count*quote.pack-remaining,until:Math.min(buy+product.sealed,day+product.open)});
      const keyForDay = `${buy}:${key}`;
      const row = purchases.get(keyForDay) || {
        id:key,name:product.name,unit:product.unit,day:buy,count:0,pack:quote.pack,price:quote.price,total:0,
      };
      row.count += count;
      row.total += count*quote.price;
      purchases.set(keyForDay,row);
    }
  }
  const rows = [...purchases.values()].sort((a,b) => a.day - b.day || a.name.localeCompare(b.name,'ru'));
  return {
    items:rows, total:rows.reduce((sum,row) => sum + row.total,0),
    days:[...new Set(rows.map(row => row.day))].map(day => {
      const items = rows.filter(row => row.day === day);
      return {day,items,total:items.reduce((sum,row) => sum + row.total,0)};
    }),
  };
}

function generateWeek(settings, kitchen, options, quotes, pressure, seed) {
  const week = [];
  const ingredientsByProduct = new Map();
  const repeats = new Map();
  const recentlyUsed = new Map();
  const animalDays = new Map();
  const leftovers = new Map();
  const requestedCalories = Number(kitchen.calories) || 0;
  const target = requestedCalories || 1950;
  const allotment = {breakfast:.27,lunch:.33,dinner:.40};
  const liked = parts(settings.likes);
  const wanted = new Set([...animal].filter(group => liked.some(word => contains(proteinTerms[group],word))));
  const enabledSlots = Object.keys(mealLabels).filter(slot => settings.times[slot] > 0);
  let score = 0;

  for (let day = 0; day < 7; day++) {
    const dayMeals = [];
    const proteinDay = new Set();
    const training = settings.training.includes(day);
    const preferredProtein = proteinRotation[(day+seed) % proteinRotation.length];
    const extraMeals = settings.prep === 'none' ? [] : settings.prep === 'twoLunches' ? [day+1,day+2] : [day+1];
    const reuseSlot = settings.prep === 'breakfast' ? 'breakfast' : 'lunch';
    const reuse = extraMeals.filter(value => value < 7 && !leftovers.has(value));
    for (const slot of enabledSlots) {
      const saved = slot === reuseSlot ? leftovers.get(day) : null;
      if (saved && settings.times[slot] >= 5) {
        dayMeals.push({...saved, slot, label:mealLabels[slot], time:5});
        if (animal.has(saved.protein)) proteinDay.add(saved.protein);
        continue;
      }
      // An evening batch reuses the same portions during the next one or two days.
      const prepareExtra = slot === 'dinner' && settings.times[reuseSlot] >= 5 && day % 3 === seed % 3 && reuse.length;
      const laterSlot = enabledSlots.slice(enabledSlots.indexOf(slot)+1).some(next =>
        options[next].some(recipe => recipe.protein === preferredProtein));
      const reserve = wanted.has(preferredProtein) && pressure <= 2.3 && laterSlot;
      const regular = options[slot].filter(recipe =>
        !animal.has(recipe.protein) || (!proteinDay.size && (!reserve || recipe.protein === preferredProtein)));
      const candidates = regular.length ? regular : options[slot].filter(recipe =>
        !proteinDay.size || proteinDay.has(recipe.protein));
      const choices = candidates.map(recipe => {
        const perPortion = recipeNutrition(recipe);
        const previously = repeats.get(recipe.id) || 0;
        const previousDay = recentlyUsed.get(recipe.id) ?? -10;
        const previousProtein = animalDays.get(recipe.protein) ?? -10;
        const batch = prepareExtra && recipe.batch ? reuse.length : 0;
        const scale = clamp(target * allotment[slot] / perPortion.kcal,.72,1.52);
        const cost = recipe.ingredients.reduce((sum,item) =>
          sum + (quotes[item.foodId].price / quotes[item.foodId].pack) * item.amount * scale * settings.people,0);
        const preference = liked.filter(word => contains(recipe.search,word)).length;
        const adjustedProtein = perPortion.protein*scale;
        const adjustedFiber = perPortion.fiber*scale;
        const rotation = (previously ** 1.5) * 9 + (day - previousDay < 2 ? 22 : 0);
        const rotationProtein = animal.has(recipe.protein) && day - previousProtein < 2 ? 19 : 0;
        const usedGroup = repeats.get('group:'+recipe.protein) || 0;
        const scheduled = recipe.protein === preferredProtein && animal.has(recipe.protein) ? (wanted.has(recipe.protein) ? 45 : 22)/(1+usedGroup) : 0;
        const different = animal.has(recipe.protein) && !usedGroup ? (wanted.has(recipe.protein) ? 28 : 9) : 0;
        const noise = ((recipe.id.charCodeAt(0)*7 + recipe.id.length*3 + day*14 + seed*17 + recipe.id.charCodeAt(2)) % 23) / 3;
        const rating = (adjustedProtein/(training ? 1.15 : 4)) + adjustedFiber*(settings.fiber ? 1.2 : .5)
          + Math.min(9, recipe.produce * scale / 24) + preference*11 + scheduled + different + noise + batch*14
          - rotation - rotationProtein - pressure*cost / 43 - Math.abs(target*allotment[slot] - perPortion.kcal*scale)/40;
        return {recipe, scale, batch, rating};
      }).sort((a,b) => b.rating-a.rating);
      if (!choices.length) return null;
      const chosen = choices[0];
      const {recipe, scale, batch, rating} = chosen;
      score += rating;
      repeats.set(recipe.id,(repeats.get(recipe.id)||0)+1);
      repeats.set('group:'+recipe.protein,(repeats.get('group:'+recipe.protein)||0)+1);
      recentlyUsed.set(recipe.id,day);
      if (animal.has(recipe.protein)) {
        proteinDay.add(recipe.protein);
        animalDays.set(recipe.protein,day);
      }
      const card = makeRecipe(recipe,day,slot,scale,settings.people,batch);
      const nutrition = recipeNutrition(card);
      dayMeals.push({slot,label:mealLabels[slot],time:recipe.time,protein:recipe.protein,nutrition,recipe:card,batch});
      if (batch) for (const targetDay of reuse) {
        leftovers.set(targetDay,{recipe:card,from:day,protein:recipe.protein,nutrition,batch:0});
      }
      for (const item of card.ingredients) {
        if (!ingredientsByProduct.has(item.foodId)) ingredientsByProduct.set(item.foodId,[]);
        ingredientsByProduct.get(item.foodId).push({day,amount:item.amount});
      }
    }
    week.push({day,training,meals:dayMeals,nutrition:combineNutrition(dayMeals)});
  }
  const shopping = shoppingList(ingredientsByProduct,settings,quotes);
  if (!shopping) return null;
  const averageProtein = training => {
    const days = week.filter(day => day.training === training);
    return days.length ? days.reduce((sum,day) => sum + day.nutrition.protein,0)/days.length : null;
  };
  const trainingProtein = averageProtein(true);
  const otherProtein = averageProtein(false);
  const trainingScore = trainingProtein !== null && otherProtein !== null ? clamp(trainingProtein-otherProtein,-20,16)*6 : 0;
  return {week, shopping, score:score+animalDays.size*18+[...wanted].filter(group => animalDays.has(group)).length*36+trainingScore};
}

export function buildWeeklyMenu(raw, kitchen = {}) {
  const settings = normalizeWeekSettings(raw);
  if (!settings.budget) return {error:'Введи бюджет на еду за месяц.'};
  if (Object.values(settings.times).every(time => time <= 0)) return {error:'Выбери хотя бы один приём пищи.'};
  const quotes = Object.fromEntries(weeklyProducts().map(product => [product.id,settings.prices[product.id] || product]));
  const avoid = parts(settings.avoid);
  const items = dishes.filter(recipe => {
    const products = recipe.ingredients.map(item => item.name);
    return recipe.ingredients.every(item => quotes[item.foodId]?.price > 0)
      && matchesKitchenDiet(recipe, kitchen.diet)
      && !matchingAllergy(kitchen.allergies || [],[recipe.title,...products])
      && !avoid.some(word => contains((recipe.title+' '+products.join(' ')+' '+proteinTerms[recipe.protein]).toLowerCase().replaceAll('ё','е'),word));
  }).map(recipe => ({...recipe,search:(recipe.title+' '+recipe.ingredients.map(item => item.name).join(' ')+' '+proteinTerms[recipe.protein]).toLowerCase().replaceAll('ё','е')}));
  const options = Object.fromEntries(Object.keys(mealLabels).map(slot => [slot,items.filter(recipe =>
    recipe.slots.includes(slot) && recipe.time <= settings.times[slot])]));
  const absent = Object.entries(options).filter(([slot,recipes]) => settings.times[slot] && !recipes.length);
  if(absent.length) return {error:'Для этих условий пока нет блюда: '+absent.map(([slot]) => mealLabels[slot].toLowerCase()).join(', ')+'. Увеличь время или измени исключения.'};

  const budget = Math.floor(settings.budget * 7 / (365.2425 / 12));
  const plans = [0,.65,1.3,2.3,4,7,15,35,75].flatMap((pressure,i) =>
    [i, i+2].map(seed => generateWeek(settings,kitchen,options,quotes,pressure,seed)).filter(Boolean));
  if(!plans.length) return {error:'Не получилось распределить доступные блюда. Измени время или набор приёмов пищи.'};
  const affordable = plans.filter(plan => plan.shopping.total <= budget).sort((a,b) => b.score - a.score);
  const result = affordable[0] || plans.sort((a,b) => a.shopping.total-b.shopping.total || b.score-a.score)[0];
  const {week,shopping} = result;
  const fullyPricedManually = shopping.items.every(item => settings.prices[item.id]);
  return {
    budget,week,shopping,underBudget:shopping.total <= budget,
    usesCatalogSnapshot:!fullyPricedManually,
    requestedCalories:Number(kitchen.calories) || 0,
    complete:Object.values(settings.times).every(Boolean),
  };
}
