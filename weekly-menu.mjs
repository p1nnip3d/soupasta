import { food, matchesKitchenDiet, recipeNutrition, weeklyIngredient } from './food-nutrition.mjs';
import { matchingAllergy, missingKitchenEquipment, recipeAllergy } from './kitchen-preferences.mjs';

export const weekDays = ['Понедельник','Вторник','Среда','Четверг','Пятница','Суббота','Воскресенье'];
export const mealLabels = {breakfast:'Завтрак',lunch:'Обед',dinner:'Ужин'};
export const weekDefaults = {
  weeklyBudget:0, people:1, times:{breakfast:15,lunch:35,dinner:45},
  training:[], shopping:[0,3], prep:'none', prepSlots:['breakfast','lunch','dinner'], likes:'', avoid:'', fiber:false, prices:{}, goals:{},
};
export const weekGoalLimits = {kcal:10000,protein:500,fat:500,carbs:1000};
const categories = {breakfast:'ЗАВТРАК',lunch:'ОБЕД',dinner:'УЖИН'};
const animal = new Set(['poultry','meat','fish','seafood','eggs']);
const proteinRotation = ['poultry','plant','fish','eggs','meat','plant','seafood'];
const proteinTerms = {poultry:'мясо птица курица',meat:'мясо говядина',fish:'рыба форель',seafood:'морепродукты креветки',eggs:'яйца',plant:'бобовые',dairy:'молочное'};

const vegetables = new Set(['carrot','cabbage','tomato','cucumber','banana','apple']);
const dairy = new Set(['milk','cream','yogurt','curd','hard-cheese']);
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
    'Залей хлопья водой по инструкции на упаковке.', 'Вари на слабом огне до мягкости.', 'Разомни банан и перемешай с кашей.'],true),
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
  dish('apple-tostadas','Тосты с яблоком и творогом',['breakfast'],8,'dairy','sandwich',{bread:105,curd:140,apple:135},[
    'Подсуши хлеб. Разомни творог вилкой и намажь на тосты.', 'Нарежь яблоко тонкими дольками и выложи сверху.']),
  dish('carrot-lentils','Красная чечевица с тёртой морковью',['lunch','dinner'],20,'plant','dinner',{lentils:135,carrot:175,onion:40,oil:14},[
    'Промой и отвари красную чечевицу до мягкости.', 'Натри морковь и мелко нарежь лук. Потуши овощи с маслом и небольшим количеством воды.', 'Перемешай овощи с чечевицей и подавай.'],true),
  dish('rice-egg','Рис с яйцами и капустой',['lunch','dinner'],25,'eggs','rice',{rice:115,cabbage:160,eggs:2,carrot:95,oil:12},[
    'Отвари рис. Нашинкуй капусту и натри морковь. Потуши овощи с маслом до мягкости.', 'Добавь рис и взбитые яйца. Перемешивай, пока яйца полностью не схватятся.'],true),
  dish('cabbage-chickpea','Хрустящий салат с нутом и яблоком',['breakfast','lunch','dinner'],10,'plant','salad',{chickpeas:210,cabbage:115,apple:130,carrot:65,oil:13},[
    'Промой консервированный нут. Тонко нашинкуй капусту, натри морковь и нарежь яблоко.', 'Перемешай и заправь маслом.']),
  dish('buckwheat-potato','Гречка с картофелем и морковью',['lunch','dinner'],25,'plant','buckwheat',{buckwheat:110,potato:205,carrot:125,onion:45,oil:14},[
    'Отвари гречку. Нарежь картофель мелкими кубиками и отвари до мягкости.', 'Потуши тёртую морковь и лук с маслом. Смешай с гречкой и картофелем.'],true),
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

dishes.push(
  dish('savory-curd-toast','Тосты с творогом и огурцом',['breakfast','lunch'],8,'dairy','sandwich',{curd:165,bread:85,cucumber:100,oil:6},[
    'Подсуши ломтики хлеба.', 'Разомни творог с маслом и намажь на тосты.', 'Нарежь огурец и выложи сверху.']),
  dish('curd-omelet','Омлет с творогом и помидорами',['breakfast','lunch'],15,'eggs','omelet',{eggs:2,curd:100,tomato:135,bread:65,oil:9},[
    'Взбей яйца и нарежь помидоры.', 'Прогрей помидоры в масле, влей яйца и выложи творог.', 'Накрой и готовь на слабом огне, пока омлет полностью не схватится. Подай с хлебом.']),
  dish('savory-oats','Овсянка с яйцами и тёртым сыром',['breakfast'],12,'eggs','porridge',{oats:55,eggs:2,'hard-cheese':30,milk:120},[
    'Отвари хлопья на молоке с небольшим количеством воды.', 'Свари яйца вкрутую и разрежь пополам.', 'Перемешай горячую кашу с тёртым сыром и добавь яйца.']),
  dish('chicken-cabbage','Курица с тушёной капустой и картофелем',['lunch','dinner'],28,'poultry','chicken',{chicken:200,cabbage:180,potato:190,carrot:90,oil:21},[
    'Нарежь картофель кубиками и отвари.', 'На отдельной доске нарежь курицу и обжарь с маслом. Добавь нашинкованную капусту, морковь и немного воды.', 'Туши до мягкости капусты и 74 °C внутри курицы. Подавай с картофелем.'],true),
  dish('chicken-yogurt','Курица в йогуртовом соусе с картофелем',['lunch','dinner'],28,'poultry','chicken',{chicken:200,yogurt:110,potato:220,cucumber:90,oil:18},[
    'Нарежь и отвари картофель. Отдельно нарежь курицу и обжарь в масле до 74 °C внутри.', 'Сними сковороду с огня и вмешай йогурт.', 'Подавай с картофелем и огурцом.']),
  dish('trout-buckwheat','Форель с гречкой и огурцами',['lunch','dinner'],25,'fish','salmon',{fish:170,buckwheat:60,cucumber:130,tomato:110,oil:17},[
    'Отвари гречку и нарежь овощи.', 'Обсуши филе и обжарь с маслом до 63 °C внутри.', 'Подавай форель с гречкой и овощами.']),
  dish('beef-cabbage','Говядина с капустой и морковью',['dinner'],45,'meat','dinner',{beef:175,cabbage:195,carrot:100,potato:180,oil:18},[
    'Нарежь говядину небольшими кусочками и обжарь в масле.', 'Добавь нашинкованные овощи, нарезанный картофель и немного воды.', 'Туши под крышкой до мягкости картофеля и полной готовности мяса.'],true),
  dish('curd-potato','Картофель с творогом и салатом',['lunch','dinner'],23,'dairy','dinner',{curd:180,potato:260,tomato:125,cucumber:100,oil:18},[
    'Нарежь и отвари картофель.', 'Разомни творог. Нарежь помидор и огурец и заправь маслом.', 'Подай горячий картофель с творогом и салатом.']),
  dish('eggs-potato-salad','Тёплый салат с картофелем и яйцом',['lunch','dinner'],23,'eggs','salad',{eggs:3,potato:240,cucumber:100,yogurt:105,oil:15},[
    'Отвари нарезанный картофель и отдельно свари яйца вкрутую.', 'Нарежь яйца и огурец и смешай с картофелем.', 'Заправь йогуртом и маслом.']),
);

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
  const goals = Object.fromEntries(Object.entries(weekGoalLimits).flatMap(([key,max]) => {
    const value = int(input.goals?.[key],0,max,0);
    return value > 0 ? [[key,value]] : [];
  }));
  const legacyBudget = Math.floor(int(input.budget,0,10_000_000,0) * 7 / (365.2425 / 12));
  return {
    weeklyBudget:int(input.weeklyBudget ?? legacyBudget,0,10_000_000,0), people:int(input.people,1,8,1), times,
    training:numbers(input.training), shopping:shopping.length ? shopping : weekDefaults.shopping,
    prep:['breakfast','lunch','twoLunches','multi'].includes(input.prep) ? input.prep : 'none',
    prepSlots:Array.isArray(input.prepSlots)
      ? Object.keys(mealLabels).filter(slot => input.prepSlots.includes(slot)) : weekDefaults.prepSlots,
    likes:String(input.likes ?? '').slice(0,400), avoid:String(input.avoid ?? '').slice(0,400),
    fiber:input.fiber === true, prices, goals,
  };
}

export function weeklyProducts() {
  return Object.values(food).filter(item => item.pack > 0 && item.price > 0)
    .map(({id,name,unit,pack,price}) => ({id,name,unit,pack,price}));
}

function amountFor(item, factor) {
  return Math.max(.01,Math.round(item.amount * factor * 100) / 100);
}

function combineNutrition(meals) {
  return Object.fromEntries(['kcal','protein','fat','carbs','fiber'].map(key =>
    [key,meals.reduce((sum,meal) => sum + (meal.nutrition?.[key] || 0),0)]));
}

function makeRecipe(recipe, day, slot, scale, people, extra) {
  const factor = scale * people * (1 + extra);
  const id = `week-${day}-${slot}-${recipe.id}`;
  const prep = extra ? `Приготовь ещё ${people * extra} порц. для следующих приёмов пищи.` : '';
  return {
    id, historyID:id, source:recipe.source || 'local', title:recipe.title,
    description:[recipe.description,prep].filter(Boolean).join(' ') || 'Блюдо из твоего недельного меню.',
    category:categories[slot], time:recipe.time, difficulty:recipe.difficulty || 'Легко', servings:people * (1 + extra),
    ingredients:recipe.ingredients.map(item => ({...item,amount:amountFor(item,factor)})),
    steps:recipe.steps, prepSteps:recipe.prepSteps, tips:recipe.tips,
    vegetarian:recipe.vegetarian, dairyFree:recipe.dairyFree, glutenFree:recipe.glutenFree,
    artKey:recipe.artKey, art:recipe.art || 'linear-gradient(135deg,#f0dcaf,#e8c5a5)',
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
        pack.row.requiredAmount += use;
        remaining -= use;
        if (!remaining) break;
      }
      if (!remaining) continue;
      const buy = settings.shopping.filter(date => date <= day && day - date <= product.sealed).at(-1) ?? day;
      const count = Math.ceil(remaining / quote.pack);
      const keyForDay = `${buy}:${key}`;
      const row = purchases.get(keyForDay) || {
        id:key,name:product.name,unit:product.unit,day:buy,count:0,pack:quote.pack,price:quote.price,total:0,requiredAmount:0,
      };
      packages.push({remaining:count*quote.pack-remaining,until:Math.min(buy+product.sealed,day+product.open),row});
      row.requiredAmount += remaining;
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

const nutrientKeys = ['kcal','protein','fat','carbs'];
const shares = {breakfast:.27,lunch:.33,dinner:.40};
const portionScales = [.65,.8,.95,1.1,1.25,1.45,1.65,1.85];
const pantryBasics = new Set(['water','salt','black-pepper','oil']);
const key = value => String(value ?? '').trim().toLowerCase().replaceAll('ё','е');
const categoryKey = value => key(value).split(' · ')[0];

function productKey(value) {
  const term = key(value);
  const alias = {egg:'eggs',greens:'fresh-herbs',chickpea:'chickpeas',garlic:'garlic',
    cottagecheese:'curd',oat:'oats',oats:'oats'};
  return alias[term] || weeklyIngredient({name:term,amount:100,unit:'г'})?.id || term;
}

export function weeklyRecipeRequests(raw, ratings = {}, kitchen = {}) {
  const settings = normalizeWeekSettings(raw);
  const preferred = parts(settings.likes);
  const seen = new Map();
  for (const rating of Object.values(ratings)) {
    if (!Array.isArray(rating?.ingredients)) continue;
    for (const id of new Set(rating.ingredients.map(productKey))) {
      if (food[id]?.price && !pantryBasics.has(id)) seen.set(id,(seen.get(id) || 0) + (rating.liked ? 1 : -1));
    }
  }
  const liked = [...seen].filter(([,score]) => score > 0).sort((a,b) => b[1]-a[1]).map(([id]) => food[id].name);
  const excluded = [...(kitchen.allergies || []),...parts(settings.avoid)];
  const ingredient = [...preferred,...liked].filter(name => !matchingAllergy(excluded,[name]));
  const kinds = {breakfast:['Сытный завтрак','Белковый завтрак'],lunch:['Домашний обед','Обед с овощами'],dinner:['Простой ужин','Ужин с овощами']};
  return Object.keys(mealLabels).filter(slot => settings.times[slot] >= 5).map((slot,index) => {
    const name = kinds[slot][settings.goals.protein ? 1 : 0];
    const emphasis = settings.goals.protein && slot !== 'breakfast' ? ', с высоким содержанием белка' : '';
    const fallback = slot === 'breakfast' ? 'из доступных продуктов' : 'по сезону';
    const taste = ingredient.length ? ' с ' + ingredient[index % ingredient.length] : ' ' + fallback;
    return {dish:(name + taste + emphasis).slice(0,100),maxTime:settings.times[slot]};
  });
}

export function weeklyTastingRecipes(raw, kitchen = {}, candidates = [], ratings = {}) {
  const settings = normalizeWeekSettings(raw);
  const excluded = [...(kitchen.allergies || []),...parts(settings.avoid)];
  const pool = [...candidates,...dishes.map(recipe => makeRecipe(recipe,0,recipe.slots[0],1,1,0))]
    .filter(recipe => !Object.hasOwn(ratings,key(recipe.title)) && matchesKitchenDiet(recipe,kitchen.diet)
      && !recipeAllergy(recipe,excluded) && !missingKitchenEquipment(recipe,kitchen.equipment || []));
  const picked = [];
  const usedArts = new Set();
  for (const recipe of pool) {
    if (usedArts.has(recipe.artKey) || picked.some(other => key(other.title) === key(recipe.title))) continue;
    picked.push(recipe);
    usedArts.add(recipe.artKey);
    if (picked.length >= 5) break;
  }
  return picked;
}

function tasteScore(recipe, ratings) {
  const direct = ratings[key(recipe.title)];
  if (direct?.liked === true) return 15;
  const products = new Set(recipe.ingredients.map(item =>
    item.foodId || productKey(item.name)).filter(id => !pantryBasics.has(id)));
  let score = 0;
  for (const rating of Object.values(ratings)) {
    if (typeof rating?.liked !== 'boolean' || !Array.isArray(rating.ingredients)) continue;
    const overlap = new Set(rating.ingredients.map(productKey).filter(id => products.has(id))).size;
    const sameCategory = recipe.slots.some(slot => categoryKey(categories[slot]) === categoryKey(rating.category));
    score += (rating.liked ? 1 : -.65) * (overlap * 2 + (overlap && sameCategory ? 1 : 0));
  }
  return clamp(score,-12,12);
}

function candidate(recipe, index, quotes) {
  const slot = Object.keys(categories).find(slot => categoryKey(categories[slot]) === categoryKey(recipe.category));
  if (!slot || !recipe.title || !Array.isArray(recipe.steps) || !recipe.steps.length
      || !Array.isArray(recipe.ingredients) || !recipe.ingredients.length || !(recipe.time > 0)) return null;
  const servings = Math.max(1,Number(recipe.servings) || 1);
  const ingredients = recipe.ingredients.map(item => ({...item,amount:Number(item.amount)/servings}));
  const purchases = ingredients.map(weeklyIngredient);
  if (purchases.some(item => !item || (item.id !== 'water' && !(quotes[item.id]?.price > 0)))) return null;
  const ids = new Set(purchases.map(item => item.id));
  const protein = [['seafood','shrimp'],['fish','fish','salmon'],['meat','beef'],['poultry','chicken'],
    ['eggs','eggs'],['dairy','curd','yogurt','milk','hard-cheese','cheese']].find(([, ...keys]) =>
    keys.some(id => ids.has(id)))?.[0] || 'plant';
  return {...recipe,id:'custom-'+index,slots:slot === 'breakfast' ? [slot] : ['lunch','dinner'],
    ingredients,servings:1,protein,produce:ingredients.reduce((sum,item,i) =>
      sum + (vegetables.has(purchases[i].id) ? purchases[i].amount : 0),0),batch:false};
}

function nutritionDeviation(nutrition, goals, share = 1) {
  return Object.entries(goals).reduce((error,[metric,target]) => {
    const relative = Math.abs(nutrition[metric] - target * share) / (target * share);
    return error + relative + 2 * Math.max(0, relative - .15) ** 2;
  },0);
}

function generateWeek(settings, options, quotes, goals, pressure, seed) {
  const week = [];
  const ingredientsByProduct = new Map();
  const counts = new Map();
  const lastCooked = new Map();
  const proteinDays = new Map();
  const leftovers = new Map();
  const enabledSlots = Object.keys(mealLabels).filter(slot => settings.times[slot] > 0);
  const totalShare = enabledSlots.reduce((sum,slot) => sum + shares[slot],0);
  const prepareSlot = settings.prep === 'multi' ? enabledSlots.at(-1) : 'dinner';
  const preferredSlots = settings.prep === 'multi' ? settings.prepSlots
    : settings.prep === 'breakfast' ? ['breakfast'] : ['lunch'];
  const reheatSlots = preferredSlots.filter(slot => settings.times[slot] >= 5);
  const reheatDays = settings.prep === 'multi' || settings.prep === 'twoLunches' ? 2 : 1;
  const storageKey = (day, slot) => day + ':' + slot;
  let weeklyMerit = 0;

  for (let day = 0; day < weekDays.length; day++) {
    const training = settings.training.includes(day);
    const rotation = proteinRotation[(day+seed) % proteinRotation.length];
    const scheduled = enabledSlots.map(slot => leftovers.get(storageKey(day,slot))).filter(Boolean);
    const reuse = [];
    if (settings.prep !== 'none' && reheatSlots.length && day % 3 === seed % 3) {
      for (let offset = 1; offset <= reheatDays && day + offset < weekDays.length; offset++) {
        const servingDay = day + offset;
        const servingSlot = reheatSlots[(seed + offset - 1) % reheatSlots.length];
        if (!enabledSlots.some(slot => leftovers.has(storageKey(servingDay,slot)))) {
          reuse.push({day:servingDay,slot:servingSlot});
        }
      }
    }
    let beam = [{picks:[], merit:0, nutrition:combineNutrition(scheduled)}];
    let progress = scheduled.reduce((sum,meal) => sum + shares[meal.slot] / totalShare,0);
    for (const slot of enabledSlots) {
      if (leftovers.has(storageKey(day,slot))) continue;
      progress += shares[slot] / totalShare;
      const upcoming = progress < .999;
      const variations = options[slot].flatMap(recipe => {
        const count = counts.get(recipe.id) || 0;
        const recent = day - (lastCooked.get(recipe.id) ?? -10) <= 1;
        const animalRecent = day - (proteinDays.get(recipe.protein) ?? -10) <= 1;
        const destinations = slot === prepareSlot && recipe.batch && !recipe.producesRice ? reuse : [];
        return recipe.portions.map(({scale,nutrition,cost}) => {
          const costPenalty = pressure * cost * settings.people / 100;
          const merit = recipe.preference + (recipe.protein === rotation ? 7 : 0)
            - (animalRecent ? 6 : 0) - (recent ? 18 : 0) - 11 * count ** 1.5
            + Math.min(5,recipe.produce * scale / 26) + destinations.length * 7
            + (settings.fiber ? nutrition.fiber * .6 : 0) + (training ? nutrition.protein * .23 : 0)
            - Math.abs(1-scale)*7 - costPenalty;
          return {recipe,slot,scale,nutrition,destinations,merit,costPenalty};
        });
      });
      const next = [];
      for (const state of beam) {
        for (const pick of variations) {
          const others = [...scheduled,...state.picks];
          const repeats = others.some(other => (other.dishId || other.recipe.id) === pick.recipe.id);
          const otherAnimal = animal.has(pick.recipe.protein) && others.some(other =>
            animal.has(other.protein || other.recipe.protein) && (other.protein || other.recipe.protein) !== pick.recipe.protein);
          const nutrition = combineNutrition([state,pick]);
          const merit = state.merit + pick.merit - (repeats ? 80 : 0) - (otherAnimal ? 12 : 0);
          const difference = nutritionDeviation(nutrition,goals,progress);
          next.push({picks:[...state.picks,pick], nutrition, merit,
            value:merit - difference * (upcoming ? 15 : 65)});
        }
      }
      beam = next.sort((a,b) => b.value-a.value).slice(0,22);
      if (!beam.length) return null;
    }
    const best = beam[0];
    const dayMeals = [];
    weeklyMerit += best.merit + best.picks.reduce((sum,pick) => sum + pick.costPenalty,0);
    for (const slot of enabledSlots) {
      const saved = leftovers.get(storageKey(day,slot));
      if (saved) {
        dayMeals.push({...saved,label:mealLabels[slot],time:5});
        continue;
      }
      const {recipe,scale,destinations} = best.picks.find(pick => pick.slot === slot);
      const batch = destinations.length;
      counts.set(recipe.id,(counts.get(recipe.id)||0)+1);
      lastCooked.set(recipe.id,day);
      if (animal.has(recipe.protein)) proteinDays.set(recipe.protein,day);
      const card = makeRecipe(recipe,day,slot,scale,settings.people,batch);
      const nutrition = recipeNutrition(card);
      dayMeals.push({slot,label:mealLabels[slot],time:recipe.time,protein:recipe.protein,nutrition,recipe:card,batch,destinations});
      for (const serving of destinations) {
        leftovers.set(storageKey(serving.day,serving.slot),{
          dishId:recipe.id,slot:serving.slot,recipe:card,from:day,fromSlot:slot,protein:recipe.protein,nutrition,batch:0,
        });
      }
      for (const item of card.ingredients) {
        const {id,amount} = weeklyIngredient(item);
        if (id === 'water') continue;
        if (!ingredientsByProduct.has(id)) ingredientsByProduct.set(id,[]);
        const uses = ingredientsByProduct.get(id);
        if (uses.at(-1)?.day === day) uses.at(-1).amount += amount;
        else uses.push({day,amount});
      }
    }
    week.push({day,training,meals:dayMeals,nutrition:combineNutrition(dayMeals)});
  }
  const shopping = shoppingList(ingredientsByProduct,settings,quotes);
  if (!shopping) return null;
  const deviation = week.reduce((sum,day) => sum + nutritionDeviation(day.nutrition,goals),0);
  const diversity = counts.size * 18 + proteinDays.size * 12;
  return {week, shopping, score:weeklyMerit + diversity - 130 * deviation, deviation};
}

function recipeOptions(settings, kitchen, candidates, ratings, quotes) {
  const wanted = parts(settings.likes);
  const avoid = parts(settings.avoid);
  const seen = new Set();
  return [...candidates.map((recipe,index) => candidate(recipe,index,quotes)).filter(Boolean),...dishes]
    .flatMap(recipe => {
      const identity = key(recipe.title);
      const products = recipe.ingredients.map(item => weeklyIngredient(item));
      const search = key([recipe.title,...recipe.ingredients.map(item => item.name),
        ...products.map(item => food[item.id].name),proteinTerms[recipe.protein]].join(' '));
      const excluded = [...recipe.ingredients.map(item => item.name),...products.map(item => food[item.id].name)];
      if (seen.has(identity) || ratings[identity]?.liked === false || !matchesKitchenDiet(recipe,kitchen.diet)
          || recipeAllergy(recipe,kitchen.allergies || []) || matchingAllergy(kitchen.allergies || [],excluded)
          || missingKitchenEquipment(recipe,kitchen.equipment || [])
          || avoid.some(word => contains(search,word) || matchingAllergy([word],excluded))
          || (avoid.some(word => /^(?:болгарск|сладк).*перец$/u.test(word)) && products.some(item => item.id === 'pepper'))) return [];
      const nutrition = recipeNutrition(recipe);
      if (!nutrition || !(nutrition.kcal > 0) || nutrition.missing) return [];
      seen.add(identity);
      const cost = products.reduce((sum,{id,amount}) => {
        const quote = quotes[id];
        return sum + (quote ? quote.price / quote.pack * amount : 0);
      },0);
      return [{...recipe,preference:tasteScore(recipe,ratings) + wanted.filter(word => contains(search,word)).length*6,
        producesRice:products.some(item => item.id === 'rice'),portions:portionScales.map(scale => ({
          scale,cost:cost*scale,nutrition:Object.fromEntries([...nutrientKeys,'fiber'].map(metric => [metric,nutrition[metric]*scale])),
        }))}];
    });
}

export function buildWeeklyMenu(raw, kitchen = {}, candidates = [], ratings = {}) {
  const settings = normalizeWeekSettings(raw);
  if (!settings.weeklyBudget) return {error:'Введи бюджет на еду за неделю.'};
  if (Object.values(settings.times).every(time => time <= 0)) return {error:'Выбери хотя бы один приём пищи.'};
  if (settings.prep === 'multi' && !settings.prepSlots.some(slot => settings.times[slot] >= 5)) {
    return {error:'Выбери, на какие приёмы оставлять порции, и заложи хотя бы 5 минут на разогрев.'};
  }
  const quotes = Object.fromEntries(Object.values(food).filter(item => item.price && item.pack)
    .map(product => [product.id,settings.prices[product.id] || product]));
  const items = recipeOptions(settings,kitchen,candidates,ratings,quotes);
  const options = Object.fromEntries(Object.keys(mealLabels).map(slot => [slot,items.filter(recipe =>
    recipe.slots.includes(slot) && recipe.time <= settings.times[slot])]));
  const absent = Object.entries(options).filter(([slot,recipes]) => settings.times[slot] && !recipes.length);
  if(absent.length) return {error:'Для этих условий пока нет блюда: '+absent.map(([slot]) => mealLabels[slot].toLowerCase()).join(', ')+'. Увеличь время или измени исключения.'};

  const budget = settings.weeklyBudget;
  const requestedCalories = settings.goals.kcal || Number(kitchen.calories) || 0;
  const actualGoals = {...settings.goals,...(requestedCalories ? {kcal:requestedCalories} : {})};
  const allSlots = Object.values(settings.times).every(Boolean);
  const share = allSlots ? 1 : Object.keys(mealLabels).reduce((sum,slot) => sum + (settings.times[slot] ? shares[slot] : 0),0);
  const goals = Object.fromEntries(Object.entries({kcal:1950,...actualGoals}).map(([metric,target]) => [metric,target*share]));
  const plans = [0,.5,1,2,3.5,5,7,9,12,16,22,30,45,65].map((pressure,seed) =>
    generateWeek(settings,options,quotes,goals,pressure,seed)).filter(Boolean);
  if(!plans.length) return {error:'Не получилось распределить доступные блюда. Измени время или набор приёмов пищи.'};
  const affordable = plans.filter(plan => plan.shopping.total <= budget).sort((a,b) => b.score - a.score);
  const result = affordable[0] || plans.sort((a,b) => a.shopping.total-b.shopping.total || b.score-a.score)[0];
  const {week,shopping} = result;
  const fullyPricedManually = shopping.items.every(item => settings.prices[item.id]);
  const dayGoals = Object.fromEntries(Object.entries(actualGoals).map(([metric,target]) => [metric,Math.round(target*share)]));
  for (const day of week) day.goalGaps = Object.keys(dayGoals).filter(metric =>
    Math.abs(day.nutrition[metric]-dayGoals[metric]) > dayGoals[metric]*.15);
  const baseError = week.reduce((sum,day) => sum + nutritionDeviation(day.nutrition,dayGoals),0);
  const closer = baseError > 0 && week.some(day => day.goalGaps.length) && plans.filter(plan =>
    plan.shopping.total > budget && plan.week.reduce((sum,day) => sum + nutritionDeviation(day.nutrition,dayGoals),0) < baseError * .65)
    .sort((a,b) => a.shopping.total-b.shopping.total)[0];
  return {
    budget,week,shopping,underBudget:shopping.total <= budget,
    usesCatalogSnapshot:!fullyPricedManually,
    requestedCalories, goals:settings.goals, dayGoals,
    ...(closer && {closerBudget:closer.shopping.total}),
    hasBatches:week.some(day => day.meals.some(meal => meal.batch > 0)),
    batchRequested:settings.prep !== 'none',
    complete:allSlots,
  };
}
