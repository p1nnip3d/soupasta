const knownTerms = new Set(['m', 'l', 's', 'xl', 'g', 'kg', 'ml', 'c', 'f', 'bbq', 'wok', 'ph', 'tofu', 'nutella', 'oreo', 'philadelphia']);
const permittedPhrases = /\b(?:al dente|sous[ -]vide|air[ -]fryer|poke bowl)\b/giu;
const words = value => value.normalize('NFC').toLowerCase().match(/\p{L}+/gu) || [];

export function hasBrokenRecipeText(value, allowed = new Set()) {
  if (typeof value !== 'string') return true;
  return words(value.replace(permittedPhrases, '')).some(word => {
    if (/^\p{Script=Cyrillic}+$/u.test(word)) return false;
    if (!/^\p{Script=Latin}+$/u.test(word)) return true;
    return !knownTerms.has(word) && !allowed.has(word);
  });
}

export function recipeLanguageTerms(values) {
  return new Set(values.flatMap(value => words(value)).filter(word => /^\p{Script=Latin}+$/u.test(word)));
}

export function recipeNeedsTextRepair(recipe) {
  const allowed = recipeLanguageTerms([recipe.title, ...recipe.ingredients.map(item => item.name)]);
  return [...(recipe.prepSteps || []), ...recipe.steps].some(step => hasBrokenRecipeText(step, allowed));
}

const artworkPatterns = [
  [/(?:^|\s)(?:смузи|smoothie)(?=\s|$|[,.:])/u, 'smoothie'],
  [/(?:^|\s)(?:салат[а-я]*|оливье|винегрет[а-я]*)(?= |$)/u, 'salad'],
  [/(?:^|\s)ленив[а-я]* вареник[а-я]*(?= |$)/u, 'vareniki'],
  [/(?:^|\s)(?:овсянк[а-я]*|каша)(?= |$)/u, 'porridge'],
  [/(?:^|\s)(?:пельмен[а-я]*|pelmeni|պելմենի)(?= |$)/u, 'pelmeni'],
  [/^(?:сэндвич|сендвич|бутерброд|тост|гренк)/u, 'sandwich'],
  [/^(?:торт|кекс|чизкейк|пирожн|маффин)/u, 'cake'],
  [/рамен/u, 'ramen'], [/(?:^|[\s-])(?:суп(?:\s|$|-)|борщ|бульон|щи(?:\s|$)|солянк|окрошк|уха(?:\s|$))/u, 'soup'],
  [/^(?:омлет|яичниц)/u, 'omelet'], [/кесадил/u, 'quesadilla'],
  [/(?:^|\s)(?:олад|панкейк|блин)/u, 'pancakes'], [/карри/u, 'curry'],
  [/^(?:греч|гречнев)/u, 'buckwheat'], [/^(?:рис|ризотто|плов)/u, 'rice'],
];

export function recipeArtworkKey(title) {
  const name = title.normalize('NFC').toLowerCase().replaceAll('ё', 'е').trim();
  const main = name.split(/\s+(?:из|с|со|в|под)\s+/u, 1)[0];
  const matched = artworkPatterns.find(([pattern]) => pattern.test(main))?.[1];
  if (matched) return matched;
  if (/(?:^|\s)(?:паста|спагетти|макарон[а-я]*|феттуч[а-я]*|пенне|лингвин[а-я]*)(?= |$)/u.test(main) && !/томатн[а-я]* паст|арахисов[а-я]* паст/u.test(main)) {
    return /лосос|семг/u.test(name) ? 'salmon-pasta' : 'pasta';
  }
  if (/(?:^|\s)(?:лосос[а-я]*|семг[а-я]*|форел[а-я]*|salmon)(?= |$)/u.test(main)) return 'salmon';
  if (/(?:^|\s)(?:курица|цыпленок)(?= |$)/u.test(main)) return 'chicken';
  return 'plate';
}
