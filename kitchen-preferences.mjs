export function kitchenList(value) {
  const entries = typeof value === 'string' ? value.split(/[,;\n]+/u) : Array.isArray(value) ? value : [];
  return [...new Set(entries.filter(item => typeof item === 'string').map(item => item.trim()).filter(Boolean))];
}

const foodGroups = [
  [/^(?:молоч|молок|лактоз|казеин|milk|dairy)/u, /\b(?:milk|dairy|casein|whey|butter|cheese|cream|yogurt)\b|(?:^| )(?:молок\p{L}*|молочн\p{L}*|казеин\p{L}*|сыворот\p{L}*|сливк\p{L}*|сметан\p{L}*|творог\p{L}*|йогурт\p{L}*|кефир\p{L}*|пармезан\p{L}*|сыр(?:а|у|ом|е|ы|ный|ная|ное)?|сливочн\p{L}* масл\p{L}*|масл\p{L}* сливочн\p{L}*)(?= |$)/u],
  [/^(?:яйц|яич|egg)/u, /\b(?:eggs?|mayonnaise)\b|(?:^| )(?:яйц\p{L}*|яич\p{L}*|желтк?\p{L}*|майонез\p{L}*)(?= |$)/u],
  [/^(?:глютен|пшениц|wheat|gluten)/u, /\b(?:wheat|flour|pasta|breadcrumbs)\b|(?:^| )(?:пшен\p{L}*|глютен\p{L}*|овсян\p{L}*|хлеб\p{L}*|мук[аиуе]|макарон\p{L}*|спагетти|сухар\p{L}*|манк\p{L}*|булгур\p{L}*|кускус\p{L}*|перлов\p{L}*|ржан\p{L}*)(?= |$)/u],
  [/^(?:арахис|peanut)/u, /арахис|peanut/u],
  [/^(?:орех|nuts|tree nuts)/u, /орех|фундук|миндал|кешью|фисташ|пекан|макадами|пралине|марципан|\b(?:almond|cashew|hazelnut|pistachio|walnut|pecan|nut)\b/u],
  [/^(?:рыб|fish)/u, /рыб|лосос|семг|форел|горбуш|треск|тун[ецц]|сельд|скумбр|сардин|анчоус|палтус|карп|судак|дорад|камбал|\b(?:fish|salmon|tuna|cod|trout|sardine)\b/u],
  [/^(?:морепродукт|ракообраз|моллюск|shellfish)/u, /морепродукт|кревет|краб|омар|лангуст|миди|устриц|кальмар|осьминог|гребеш|\b(?:shrimp|prawn|crab|lobster|squid|mussels|oyster|shellfish)\b/u],
  [/^(?:со[яиюе]|soy)/u, /(?:^| )(?:со[яиюе]|соев\p{L}*|тофу|темпе|мисо|эдамаме)(?= |$)|\b(?:soy|soya|tofu|tempeh|miso)\b/u],
  [/^(?:кунжут|sesame)/u, /кунжут|тахин|тахини|тхин|sesame|tahini/u],
];

const equipmentGroups = [
  /блендер|бленд[а-я]+|blender/u,
  /духовк|духов[а-я]+ шкаф|\boven\b/u,
  /микроволнов|свч|microwave/u,
  /миксер|\bmixer\b/u,
  /мультиварк|multicooker/u,
  /аэрогрил|air fryer/u,
  /паровар|steamer/u,
  /скоровар|pressure cooker/u,
  /мясоруб|meat grinder/u,
  /соковыжим|juicer/u,
  /кухонн[а-я]+ комбайн|food processor/u,
  /вафельниц|waffle iron/u,
];

function kitchenText(value) {
  return String(value ?? '').normalize('NFKC').toLowerCase().replaceAll('ё', 'е')
    .replace(/[^\p{L}\p{N}]+/gu, ' ').trim();
}

export function matchingAllergy(allergies, values) {
  const texts = values.map(kitchenText);
  return allergies.find(allergy => {
    const term = kitchenText(allergy);
    if (!term) return false;
    const group = foodGroups.find(([name]) => name.test(term));
    if (group) return texts.some(text => group[1].test(text));
    const words = term.split(' ');
    const last = words.at(-1);
    if (last.length >= 5 && /[аяоиые]$/u.test(last)) words[words.length - 1] = last.slice(0, -1);
    const match = new RegExp('(?:^| )' + words.join(' ') + (last.length >= 4 ? '\\p{L}{0,5}' : '') + '(?= |$)', 'u');
    return texts.some(text => match.test(text));
  });
}

export function recipeAllergy(recipe, allergies) {
  if (!allergies.length) return undefined;
  return matchingAllergy(allergies, [
    recipe.title, recipe.description, ...recipe.ingredients.map(item => item.name),
    ...(recipe.prepSteps || []), ...recipe.steps, ...(recipe.tips || []),
  ]);
}

export function missingKitchenEquipment(recipe, equipment) {
  if (!equipment.length) return false;
  const available = equipment.map(kitchenText);
  const steps = [...(recipe.prepSteps || []), ...recipe.steps, ...(recipe.tips || [])].map(kitchenText);
  return equipmentGroups.some(group => steps.some(step => group.test(step)) && !available.some(item => group.test(item)));
}
