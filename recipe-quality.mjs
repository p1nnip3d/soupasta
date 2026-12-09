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

// Remove a solid backdrop from the connected area touching the edges. Keeping
// interior pixels preserves white plates and light ingredients enclosed by outlines.
export function dishCutoutBounds(pixels, width, height) {
  const length = width * height;
  const seed = [0, width - 1, length - width, length - 1];
  const rgb = index => pixels.subarray(index * 4, index * 4 + 3);
  const colorDistance = (a, b) => Math.max(...a.map((value, i) => Math.abs(value - b[i])));
  if (!seed.some(index => pixels[index * 4 + 3] < 80)) {
    const colors = seed.map(rgb);
    const reference = colors.find(color => colors.filter(other => colorDistance(color, other) <= 20).length >= 3);
    if (!reference) return null;
    const visited = new Uint8Array(length);
    const queue = new Uint32Array(length);
    let size = 0;
    function enqueue(index) {
      if (visited[index]) return;
      visited[index] = 1;
      const offset = index * 4;
      const difference = Math.max(Math.abs(pixels[offset] - reference[0]), Math.abs(pixels[offset + 1] - reference[1]),
        Math.abs(pixels[offset + 2] - reference[2]));
      if (difference <= 36) queue[size++] = index;
    }
    for (let x = 0; x < width; x++) { enqueue(x); enqueue(length - width + x); }
    for (let y = 0; y < height; y++) { enqueue(y * width); enqueue(y * width + width - 1); }
    for (let i = 0; i < size; i++) {
      const index = queue[i];
      const x = index % width;
      if (x > 0) enqueue(index - 1);
      if (x + 1 < width) enqueue(index + 1);
      if (index >= width) enqueue(index - width);
      if (index + width < length) enqueue(index + width);
    }
    if (size < length * 0.14 || size > length * 0.95) return null;
    for (let i = 0; i < size; i++) pixels[queue[i] * 4 + 3] = 0;
  }

  let left = width, right = -1, top = height, bottom = -1;
  for (let i = 0; i < length; i++) {
    if (pixels[i * 4 + 3] < 80) continue;
    const x = i % width;
    const y = Math.floor(i / width);
    left = Math.min(left, x);
    right = Math.max(right, x);
    top = Math.min(top, y);
    bottom = Math.max(bottom, y);
  }
  if (right - left < width * 0.12 || bottom - top < height * 0.12) return null;
  return {left, top, width:right - left + 1, height:bottom - top + 1};
}
