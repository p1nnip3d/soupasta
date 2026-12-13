import {buildWeeklyMenu, mealLabels, normalizeWeekSettings, weekDays, weekGoalLimits, weeklyProducts, weeklyRecipeRequests, weeklyTastingRecipes} from './weekly-menu.mjs';

const esc = value => String(value ?? '').replace(/[&<>"']/gu, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const number = value => Math.round(value || 0).toLocaleString('ru-RU');
const money = value => number(value)+' ֏';
const formatWeight = (product, amount) => number(amount) + ' ' + product.unit;
const times = [0,5,10,15,20,25,30,35,45,60,90,120];
const reuseOptions = {none:'Готовить каждый раз',breakfast:'Ужин на завтрак следующего дня',lunch:'Ужин на обед следующего дня',twoLunches:'Заготовка на два следующих обеда',multi:'Готовить сразу на несколько дней'};
const goalLabels = {kcal:'Ккал',protein:'Белки, г',fat:'Жиры, г',carbs:'Углеводы, г'};
const metricNames = {kcal:'калории',protein:'белки',fat:'жиры',carbs:'углеводы'};
const prepCopy = 'Разложи готовое блюдо по контейнерам и убери в холодильник при температуре до +4 °C в течение 2 часов. Разогревай только нужную порцию до 74 °C. Срок на упаковке проверяй перед готовкой.';
const dataSource = 'Базовые цены из каталога Yerevan City от 9 декабря 2026 г. Можно указать свой размер упаковки и цену.';

export function nutritionText(value, includeFiber = false) {
  return [number(value.kcal)+' ккал','Б '+number(value.protein)+' г','Ж '+number(value.fat)+' г','У '+number(value.carbs)+' г',
    ...(includeFiber ? ['клетчатка '+number(value.fiber)+' г'] : [])].join(' · ');
}

export function mountWeeklyMenu(section, {getKitchen,getOwner,getRecipes,getRatings,rateRecipe,generateRecipe,tasteArt,onRecipe,onShoppingDay,onPlanChange,savedHost,onOpenSaved,onSavedChange}) {
  const host = section.querySelector('[data-week-form]');
  const summary = section.querySelector('[data-week-result]');
  const message = section.querySelector('[data-week-message]');
  let owner;
  let settings;
  let plan;
  let planned = false;
  let archives = [];
  let preview = null;
  let generating = false;
  let generation = 0;
  let freshRecipes = [];
  let aiUnavailable = false;
  let deck = [];
  let cardIndex = 0;
  const tasting = document.createElement('dialog');
  tasting.className = 'week-taste';
  tasting.setAttribute('aria-labelledby','week-taste-title');
  section.append(tasting);
  const archiveKey = () => 'soupasta.week-saved.v1.' + owner;
  const savedDate = new Intl.DateTimeFormat('ru-RU',{day:'numeric',month:'long',year:'numeric'});
  function persistArchives(next) {
    try { localStorage.setItem(archiveKey(), JSON.stringify(next)); }
    catch { return false; }
    archives = next;
    renderArchives();
    onSavedChange();
    return true;
  }
  function renderArchives() {
    savedHost.innerHTML = archives.length ? `<h2>Меню на неделю</h2>
      <div class="week-list">${archives.map(archive => `<article class="week-day">
        <header><h3>${savedDate.format(archive.createdAt)}</h3><strong>${money(archive.plan.shopping.total)}</strong></header>
        <div class="week-saved-actions">
          <button class="store-action" type="button" data-open-week="${esc(archive.id)}">Открыть меню</button>
          <button class="store-action" type="button" data-remove-week="${esc(archive.id)}">Убрать из сохранённого</button>
        </div>
      </article>`).join('')}</div>` : '';
  }
  function persist() {
    try { localStorage.setItem('soupasta.week-menu.v1.' + owner,JSON.stringify({settings,planned,plan,freshRecipes,aiUnavailable})); } catch {}
  }
  const calculate = () => buildWeeklyMenu(settings,getKitchen(),[...freshRecipes,...getRecipes()],getRatings());
  function sync(force = false) {
    const next = getOwner() || 'guest';
    if (!force && owner === next) return;
    owner = next;
    generation++;
    generating = false;
    if (tasting.open) tasting.close();
    archives = [];
    preview = null;
    try {
      const storedArchives = JSON.parse(localStorage.getItem(archiveKey()) || '[]');
      if (Array.isArray(storedArchives)) archives = storedArchives.filter(archive => /^[a-z0-9-]+$/u.test(archive?.id || '')
        && Number.isFinite(archive.createdAt) && Number.isFinite(new Date(archive.createdAt).getTime())
        && Array.isArray(archive.plan?.week) && Array.isArray(archive.plan?.shopping?.days));
    } catch {}
    renderArchives();
    let stored;
    try {stored = JSON.parse(localStorage.getItem('soupasta.week-menu.v1.' + owner) || 'null');} catch {}
    settings = normalizeWeekSettings(stored?.settings);
    planned = stored?.planned === true;
    freshRecipes = Array.isArray(stored?.freshRecipes) ? stored.freshRecipes : [];
    aiUnavailable = stored?.aiUnavailable === true;
    plan = planned ? stored?.plan ?? calculate() : null;
    form();
    render();
  }
  function settingsChanged() {
    generation++;
    generating = false;
    if (planned) plan = calculate();
    persist();
    render();
  }
  function form() {
    host.innerHTML = `
      <form class="week-survey" data-week-plan-form>
        <div class="week-fields week-fields-budget">
          <label>Бюджет на неделю, ֏ <input name="weeklyBudget" type="number" min="1" max="10000000" inputmode="numeric" value="${settings.weeklyBudget || ''}" placeholder="20 000" required></label>
          <label>Человек <input name="people" type="number" min="1" max="8" inputmode="numeric" value="${settings.people}" required></label>
        </div>
        <fieldset><legend>Время на готовку, не дольше</legend>
          <div class="week-fields week-fields-meals">${Object.entries(mealLabels).map(([key,label]) => `<label>${label}<select name="${key}">${times.map(time => `<option value="${time}" ${settings.times[key] === time ? 'selected' : ''}>${time ? time+' мин' : 'Пропускаю'}</option>`).join('')}</select></label>`).join('')}</div>
        </fieldset>
        <fieldset><legend>Предпочтения</legend>
          <div class="week-fields">
            <label>Чаще в меню<input name="likes" maxlength="400" placeholder="Рыба, гречка" value="${esc(settings.likes)}"></label>
            <label>Исключить<input name="avoid" maxlength="400" placeholder="Лук, креветки" value="${esc(settings.avoid)}"></label>
          </div>
        </fieldset>
        <details class="week-options" ${Object.keys(settings.goals).length ? 'open' : ''}>
          <summary>Цель по КБЖУ на человека</summary>
          <div class="week-fields week-goals">${Object.entries(goalLabels).map(([key,label]) =>
            `<label>${label}<input name="goal-${key}" type="number" min="1" max="${weekGoalLimits[key]}" inputmode="numeric" value="${settings.goals[key] || ''}"></label>`).join('')}</div>
        </details>
        <fieldset><legend>Готовка заранее</legend>
          <label>Когда готовить<select name="prep">${Object.entries(reuseOptions).map(([key,label]) =>
            `<option value="${key}" ${settings.prep === key ? 'selected' : ''}>${label}</option>`).join('')}</select></label>
          <div class="week-extra" data-prep-slots ${settings.prep === 'multi' ? '' : 'hidden'}>
            <p class="week-muted">На какие приёмы оставлять порции на ближайшие два дня</p>
            <div class="week-days">${Object.entries(mealLabels).map(([key,label]) =>
              `<label class="week-check"><input type="checkbox" name="prep-slot" value="${key}" ${settings.prepSlots.includes(key) ? 'checked' : ''}><span>${label}</span></label>`).join('')}</div>
          </div>
        </fieldset>
        <details class="week-options">
          <summary>Дополнительные настройки</summary>
          <div class="week-extra">
            ${days('shopping','Дни закупок',settings.shopping)}
            ${days('training','Дни с упором на белок · по желанию',settings.training)}
            <label class="week-check"><input type="checkbox" name="fiber" ${settings.fiber ? 'checked' : ''}>Больше клетчатки</label>
            <details class="week-prices"><summary>Свои цены</summary><p class="week-muted">${dataSource}</p>
              ${weeklyProducts().map(product => {
                const quote = settings.prices[product.id];
                return `<div class="week-price-row"><b>${esc(product.name)}</b>
                  <label>Объём, ${esc(product.unit)}<input type="number" min="1" max="10000" step="any" inputmode="decimal" name="pack-${product.id}" value="${quote?.pack || ''}" placeholder="${product.pack}"></label>
                  <label>Цена, ֏<input type="number" min="1" max="1000000" step="any" inputmode="decimal" name="price-${product.id}" value="${quote?.price || ''}" placeholder="${product.price}"></label></div>`;
              }).join('')}
            </details>
          </div>
        </details>
        <button class="dish-maker-submit" type="submit">Составить меню</button>
      </form>`;
  }
  function days(name,title,selected) {
    return `<fieldset><legend>${title}</legend><div class="week-days">${weekDays.map((day,index) =>
      `<label class="week-check" title="${day}"><input type="checkbox" name="${name}" value="${index}" aria-label="${day}" ${selected.includes(index) ? 'checked' : ''}><span>${['Пн','Вт','Ср','Чт','Пт','Сб','Вс'][index]}</span></label>`).join('')}</div></fieldset>`;
  }
  function read(form) {
    const data = new FormData(form);
    const prices = {};
    for (const product of weeklyProducts()) {
      const price = data.get('price-'+product.id);
      const pack = data.get('pack-'+product.id);
      if (price || pack) prices[product.id] = {pack:Number(pack || product.pack),price:Number(price || product.price)};
    }
    return normalizeWeekSettings({
      weeklyBudget:data.get('weeklyBudget'),people:data.get('people'),
      times:Object.fromEntries(Object.keys(mealLabels).map(key => [key,data.get(key)])),
      training:data.getAll('training').map(Number),shopping:data.getAll('shopping').map(Number),
      goals:Object.fromEntries(Object.keys(goalLabels).map(key => [key,data.get('goal-'+key)])),
      likes:data.get('likes'),avoid:data.get('avoid'),fiber:data.has('fiber'),prep:data.get('prep'),prepSlots:data.getAll('prep-slot'),prices,
    });
  }
  function render() {
    onPlanChange();
    host.hidden = Boolean(preview);
    const shown = preview?.plan ?? plan;
    const submit = host.querySelector('[type="submit"]');
    if (submit) {
      submit.disabled = generating;
      submit.textContent = generating ? 'Подбираю меню…' : 'Составить меню';
    }
    const kitchen = getKitchen();
    section.querySelector('[data-week-kitchen]').textContent = kitchen.calories
      ? 'Цель из «Моей кухни» — '+number(kitchen.calories)+' ккал в день.'
      : 'Диета, аллергии и калорийность берутся из «Моей кухни».';
    if (!shown || shown.error) {
      message.textContent = generating ? 'Подбираю блюда на неделю…' : shown?.error || '';
      summary.replaceChildren();
      return;
    }
    const {budget,week,shopping,underBudget,usesCatalogSnapshot,complete} = shown;
    message.textContent = underBudget ? '' : 'Не нашёл меню в рамках бюджета. Самый доступный из рассчитанных вариантов дороже на '+money(shopping.total-budget)+'.';
    const budgetText = underBudget ? 'Остаётся '+money(budget-shopping.total) : 'Не хватает '+money(shopping.total-budget);
    const alreadySaved = archives.some(archive => JSON.stringify(archive.plan) === JSON.stringify(shown));
    summary.innerHTML = `
      <div class="week-saved-actions">
        ${preview ? `<button class="store-action" type="button" data-week-draft>К моему меню</button><span class="week-muted">Сохранено ${savedDate.format(preview.createdAt)}</span>`
          : `<button class="store-action" type="button" data-save-week ${alreadySaved ? 'disabled' : ''}>${alreadySaved ? 'Меню сохранено' : 'Сохранить меню'}</button>
              ${alreadySaved ? '<a class="store-action" href="#saved" data-section="saved">Открыть сохранённое</a>' : ''}`}
        <span class="week-muted" role="status"></span>
      </div>
      <section class="week-budget"><div><span>Бюджет на 7 дней</span><strong>${money(budget)}</strong></div>
        <div><span>Продукты</span><strong>${money(shopping.total)}</strong></div><p>${budgetText} · без доставки</p>
        <small>${usesCatalogSnapshot ? 'Цены из каталога от 9 декабря и твои поправки.' : 'Цены из твоей анкеты.'}</small>
      </section>
      <h2>Рацион на неделю</h2>
      ${Object.keys(shown.dayGoals || shown.goals || {}).length ? `<p class="week-muted">Цель на день · ${Object.entries(shown.dayGoals || shown.goals).map(([key,value]) => metricNames[key]+' '+number(value)+' '+(key === 'kcal' ? 'ккал' : 'г')).join(' · ')}</p>` : ''}
      <p class="week-muted">КБЖУ рассчитано приблизительно.</p>
      ${week.some(day => day.goalGaps?.length) ? '<p class="week-muted">Часть дней выходит за цель по КБЖУ более чем на 15%.</p>' : ''}
      ${shown.closerBudget ? `<p class="week-muted">Из рассчитанных вариантов меню ближе к цели стоит от ${money(shown.closerBudget)} за неделю.</p>` : ''}
      ${aiUnavailable && !preview ? '<p class="week-muted">Новые рецепты сейчас недоступны. Подбор использует доступные блюда и твои оценки.</p>' : ''}
      ${shown.batchRequested && !shown.hasBatches ? '<p class="week-muted">С выбранным временем и бюджетом не нашлось блюда для заготовки.</p>' : ''}
      ${complete ? '' : '<p class="week-muted">КБЖУ за день учитывает только выбранные приёмы пищи.</p>'}
      <div class="week-list" aria-label="Блюда по дням">
      ${week.map(day => `<article class="week-day">
        <header><h3>${weekDays[day.day]}</h3>${day.training ? '<small class="week-day-tag">Упор на белок</small>' : ''}</header>
        <p class="week-nutrition">${nutritionText(day.nutrition,true)} на человека</p>
        ${day.goalGaps?.length ? `<p class="week-nutrition">Вне цели · ${day.goalGaps.map(key => metricNames[key]).join(', ')}</p>` : ''}
        <ul>${day.meals.map(meal => `<li>
          <div><small>${meal.label} · ${meal.time} мин</small><strong>${esc(meal.recipe.title)}</strong>
          ${meal.from == null ? (meal.batch
            ? `<small>Приготовить ${meal.recipe.servings} порц. · оставить на ${meal.destinations.map(target => `${weekDays[target.day]}, ${mealLabels[target.slot].toLowerCase()}`).join(' · ')}</small>`
            : '') : `<small>Разогреть порцию · заготовка из меню на ${weekDays[meal.from].toLowerCase()}</small>`}</div>
          <button class="week-recipe-link" type="button" data-week-recipe="${esc(meal.recipe.id)}" aria-label="Открыть рецепт: ${esc(meal.recipe.title)}">Рецепт <span aria-hidden="true">›</span></button></li>`).join('')}</ul>
      </article>`).join('')}
      </div>
      <h2>Список покупок</h2>
      <div class="week-list" aria-label="Закупки по дням">
      ${shopping.days.map(group => `<article class="week-day"><header><h3>${weekDays[group.day]}</h3><b>${money(group.total)}</b></header>
        <ul>${group.items.map(item => `<li><div><strong>${esc(item.name)}</strong><small>${number(item.count)} × ${formatWeight(item,item.pack)} · ${money(item.price)} за единицу</small></div><b>${money(item.total)}</b></li>`).join('')}</ul>
        <button class="store-action" type="button" data-week-city="${group.day}">Выбрать товары в магазине</button></article>`).join('')}
      </div>
      ${shown.hasBatches ? `<p class="week-muted">${prepCopy}</p>` : ''}`;
  }
  async function generate() {
    const request = ++generation;
    const kitchen = getKitchen();
    const settingsAtStart = settings;
    generating = true;
    plan = null;
    render();
    const requests = weeklyRecipeRequests(settingsAtStart,getRatings(),kitchen);
    const results = await Promise.allSettled(requests.map(params => generateRecipe(params,settingsAtStart,kitchen)));
    if (request !== generation) return;
    const fresh = results.flatMap(result => result.status === 'fulfilled' ? [result.value] : []);
    freshRecipes = [...fresh,...freshRecipes].slice(0,12);
    aiUnavailable = requests.length > 0 && fresh.length === 0;
    plan = calculate();
    generating = false;
    planned = !plan.error;
    persist();
    render();
    if (planned) summary.scrollIntoView({block:'start'});
  }
  function renderTaste() {
    const recipe = deck[cardIndex];
    tasting.innerHTML = `<h2 id="week-taste-title">Что тебе по вкусу?</h2>
      <p class="week-muted">Вправо — нравится, влево — не моё. ${cardIndex+1} из ${deck.length}.</p>
      <article class="week-taste-card" data-taste-card>
        <div class="week-taste-art" aria-hidden="true">${tasteArt(recipe)}</div>
        <h3>${esc(recipe.title)}</h3><p>${esc(recipe.description)}</p>
      </article>
      <div class="week-saved-actions"><button type="button" class="store-action" data-taste="no">Не моё</button>
      <button type="button" class="store-action primary-small" data-taste="yes">Нравится</button></div>
      <button type="button" class="store-action" data-taste="finish">${cardIndex ? 'Составить меню' : 'Пропустить'}</button>`;
  }
  function finishTaste() {
    tasting.close();
    void generate();
  }
  function rateTaste(liked) {
    const recipe = deck[cardIndex];
    if (!tasting.open || !recipe) return;
    rateRecipe(recipe,liked);
    cardIndex++;
    if (cardIndex === deck.length) finishTaste();
    else {
      renderTaste();
      tasting.querySelector(liked ? '[data-taste="yes"]' : '[data-taste="no"]').focus();
    }
  }
  tasting.addEventListener('click',event => {
    const action = event.target.closest('[data-taste]')?.dataset.taste;
    if (action === 'finish') finishTaste();
    else if (action) rateTaste(action === 'yes');
  });
  let drag = null;
  tasting.addEventListener('pointerdown',event => {
    const card = event.target.closest('[data-taste-card]');
    if (!card || !event.isPrimary || event.button !== 0) return;
    card.setPointerCapture(event.pointerId);
    drag = {card,x:event.clientX,y:event.clientY};
  });
  tasting.addEventListener('pointermove',event => {
    if (drag && event.isPrimary) drag.card.style.transform = `translateX(${event.clientX-drag.x}px)`;
  });
  tasting.addEventListener('pointerup',event => {
    if (!drag || !event.isPrimary) return;
    const distance = event.clientX-drag.x;
    const vertical = event.clientY-drag.y;
    drag.card.style.transform = '';
    drag = null;
    if (Math.abs(distance) > 60 && Math.abs(distance) > Math.abs(vertical)) rateTaste(distance > 0);
  });
  tasting.addEventListener('pointercancel',() => {
    if (drag) drag.card.style.transform = '';
    drag = null;
  });
  host.addEventListener('input',event => {
    const form = event.target.closest('[data-week-plan-form]');
    if (!form) return;
    settings = read(form);
    generation++;
    generating = false;
    aiUnavailable = false;
    freshRecipes = [];
    form.querySelector('[data-prep-slots]').hidden = settings.prep !== 'multi';
    planned = false;
    plan = null;
    persist();
    render();
  });
  host.addEventListener('submit',event => {
    event.preventDefault();
    settings = read(event.target);
    if (!settings.weeklyBudget || !Object.values(settings.times).some(Boolean)) {
      plan = calculate();
      render();
      return;
    }
    const ratings = getRatings();
    if (Object.keys(ratings).length < 5 && !Object.values(ratings).some(rating => rating.liked)) {
      deck = weeklyTastingRecipes(settings,getKitchen(),getRecipes(),ratings);
      if (deck.length) {
        cardIndex = 0;
        renderTaste();
        tasting.showModal();
        return;
      }
    }
    void generate();
  });
  savedHost.addEventListener('click',event => {
    const open = event.target.closest('[data-open-week]');
    if (open) {
      const archive = archives.find(item => item.id === open.dataset.openWeek);
      if (!archive) return;
      preview = archive;
      onOpenSaved();
      render();
      summary.scrollIntoView({block:'start'});
    }
    const remove = event.target.closest('[data-remove-week]');
    if (remove) {
      if (preview?.id === remove.dataset.removeWeek) preview = null;
      if (persistArchives(archives.filter(archive => archive.id !== remove.dataset.removeWeek))) render();
    }
  });
  summary.addEventListener('click',event => {
    if (event.target.closest('[data-save-week]') && plan && !plan.error && !preview) {
      const saved = {id:crypto.randomUUID(),createdAt:Date.now(),plan};
      const stored = persistArchives([saved,...archives]);
      const action = summary.querySelector('.week-saved-actions');
      const status = action.querySelector('[role="status"]');
      status.textContent = stored ? 'Меню сохранено.' : 'Браузер не смог сохранить меню.';
      if (stored) {
        const button = action.querySelector('[data-save-week]');
        button.disabled = true;
        button.textContent = 'Меню сохранено';
        status.insertAdjacentHTML('beforebegin','<a class="store-action" href="#saved" data-section="saved">Открыть сохранённое</a>');
      }
    }
    if (event.target.closest('[data-week-draft]')) { preview = null; render(); }
    const id = event.target.closest('[data-week-recipe]')?.dataset.weekRecipe;
    if (id) onRecipe(id);
    const day = event.target.closest('[data-week-city]')?.dataset.weekCity;
    const group = day == null ? null : (preview?.plan ?? plan)?.shopping.days.find(group => group.day === Number(day));
    if (group) onShoppingDay(group, weekDays[group.day]);
  });
  return {
    sync,settingsChanged,
    get hasSaved() { return archives.length > 0; },
    recipe(id) {
      const menus = [preview?.plan,plan,...archives.map(archive => archive.plan)];
      return menus.flatMap(menu => menu?.week || []).flatMap(day => day.meals).find(meal => meal.recipe.id === id)?.recipe;
    },
  };
}
