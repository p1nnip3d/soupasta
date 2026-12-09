import {buildWeeklyMenu, mealLabels, normalizeWeekSettings, weekDays, weeklyProducts} from './weekly-menu.mjs';

const esc = value => String(value ?? '').replace(/[&<>"']/gu, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const number = value => Math.round(value || 0).toLocaleString('ru-RU');
const money = value => number(value)+' ֏';
const formatWeight = (product, amount) => number(amount) + ' ' + product.unit;
const times = [0,5,10,15,20,25,30,35,45,60,90,120];
const reuseOptions = {none:'Готовить каждый раз',breakfast:'Ужин на завтрак следующего дня',lunch:'Ужин на обед следующего дня',twoLunches:'Заготовка на два следующих обеда'};
const prepCopy = 'Поставь готовые порции в холодильник (до +4 °C) в течение 2 часов. Разогрей один раз до 74 °C. Срок на упаковке проверяй перед готовкой.';
const dataSource = 'Базовые цены из каталога Yerevan City от 9 декабря 2026 г. Можно указать свой размер упаковки и цену.';

export function nutritionText(value, includeFiber = false) {
  return [number(value.kcal)+' ккал','Б '+number(value.protein)+' г','Ж '+number(value.fat)+' г','У '+number(value.carbs)+' г',
    ...(includeFiber ? ['клетчатка '+number(value.fiber)+' г'] : [])].join(' · ');
}

export function mountWeeklyMenu(section, {getKitchen,getOwner,onRecipe}) {
  const host = section.querySelector('[data-week-form]');
  const summary = section.querySelector('[data-week-result]');
  const message = section.querySelector('[data-week-message]');
  let owner;
  let settings;
  let plan;
  let planned = false;
  function persist() {
    try { localStorage.setItem('soupasta.week-menu.v1.' + owner,JSON.stringify({settings,planned})); } catch {}
  }
  function sync(force = false) {
    const next = getOwner() || 'guest';
    if (!force && owner === next) return;
    owner = next;
    let stored;
    try {stored = JSON.parse(localStorage.getItem('soupasta.week-menu.v1.' + owner) || 'null');} catch {}
    settings = normalizeWeekSettings(stored?.settings);
    planned = stored?.planned === true;
    plan = planned ? buildWeeklyMenu(settings,getKitchen()) : null;
    form();
    render();
  }
  function settingsChanged() {
    if (planned) plan = buildWeeklyMenu(settings,getKitchen());
    render();
  }
  function form() {
    host.innerHTML = `
      <form class="week-survey" data-week-plan-form>
        <div class="week-fields week-fields-budget">
          <label>Бюджет на месяц, ֏ <input name="budget" type="number" min="1" max="10000000" inputmode="numeric" value="${settings.budget || ''}" placeholder="90 000" required></label>
          <label>Человек <input name="people" type="number" min="1" max="8" inputmode="numeric" value="${settings.people}" required></label>
        </div>
        <fieldset><legend>Время на готовку</legend>
          <div class="week-fields week-fields-meals">${Object.entries(mealLabels).map(([key,label]) => `<label>${label}<select name="${key}">${times.map(time => `<option value="${time}" ${settings.times[key] === time ? 'selected' : ''}>${time ? 'До '+time+' мин' : 'Пропускаю'}</option>`).join('')}</select></label>`).join('')}</div>
        </fieldset>
        <fieldset><legend>Предпочтения</legend>
          <div class="week-fields">
            <label>Чаще в меню<input name="likes" maxlength="400" placeholder="Рыба, гречка, творог" value="${esc(settings.likes)}"></label>
            <label>Исключить<input name="avoid" maxlength="400" placeholder="Лук, креветки" value="${esc(settings.avoid)}"></label>
          </div>
        </fieldset>
        <details class="week-options">
          <summary>Заготовки и дополнительные настройки</summary>
          <div class="week-extra">
            <label>Заготовки<select name="prep">${Object.entries(reuseOptions).map(([key,label]) =>
              `<option value="${key}" ${settings.prep === key ? 'selected' : ''}>${label}</option>`).join('')}</select></label>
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
      budget:data.get('budget'),people:data.get('people'),
      times:Object.fromEntries(Object.keys(mealLabels).map(key => [key,data.get(key)])),
      training:data.getAll('training').map(Number),shopping:data.getAll('shopping').map(Number),
      likes:data.get('likes'),avoid:data.get('avoid'),fiber:data.has('fiber'),prep:data.get('prep'),prices,
    });
  }
  function render() {
    const kitchen = getKitchen();
    section.querySelector('[data-week-kitchen]').textContent = kitchen.calories
      ? 'Цель из «Моей кухни» — '+number(kitchen.calories)+' ккал в день.'
      : 'Диета, аллергии и калорийность берутся из «Моей кухни».';
    if (!plan || plan.error) {
      message.textContent = plan?.error || '';
      summary.replaceChildren();
      return;
    }
    const {budget,week,shopping,underBudget,usesCatalogSnapshot,complete,requestedCalories} = plan;
    message.textContent = underBudget ? '' : 'Не нашёл меню в рамках бюджета. Самый доступный из рассчитанных вариантов дороже на '+money(shopping.total-budget)+'.';
    const budgetText = underBudget ? 'Остаётся '+money(budget-shopping.total) : 'Не хватает '+money(shopping.total-budget);
    summary.innerHTML = `
      <section class="week-budget"><div><span>Бюджет на 7 дней</span><strong>${money(budget)}</strong></div>
        <div><span>Продукты</span><strong>${money(shopping.total)}</strong></div><p>${budgetText} · без доставки</p>
        <small>${usesCatalogSnapshot ? 'Цены из каталога от 9 декабря и твои поправки.' : 'Цены из твоей анкеты.'}</small>
      </section>
      <h2>Рацион на неделю</h2>
      ${complete ? '' : '<p class="week-muted">КБЖУ за день учитывает только выбранные приёмы пищи.</p>'}
      <div class="week-list" aria-label="Блюда по дням">
      ${week.map(day => `<article class="week-day">
        <header><h3>${weekDays[day.day]}</h3>${day.training ? '<small class="week-day-tag">Упор на белок</small>' : ''}</header>
        <p class="week-nutrition">${nutritionText(day.nutrition,true)} на человека${requestedCalories && complete && Math.abs(day.nutrition.kcal-requestedCalories)>requestedCalories*.15 ? ' · отличается от цели' : ''}</p>
        <ul>${day.meals.map(meal => `<li>
          <div><small>${meal.label} · ${meal.time} мин</small><strong>${esc(meal.recipe.title)}</strong>
          ${meal.from == null ? (meal.batch ? '<small>Приготовить с запасом</small>' : '') : `<small>Разогреть порцию · приготовлена в ${weekDays[meal.from].toLowerCase()}</small>`}</div>
          <button class="week-recipe-link" type="button" data-week-recipe="${esc(meal.recipe.id)}" aria-label="Открыть рецепт: ${esc(meal.recipe.title)}">Рецепт <span aria-hidden="true">›</span></button></li>`).join('')}</ul>
      </article>`).join('')}
      </div>
      <h2>Список покупок</h2>
      <div class="week-list" aria-label="Закупки по дням">
      ${shopping.days.map(group => `<article class="week-day"><header><h3>${weekDays[group.day]}</h3><b>${money(group.total)}</b></header>
        <ul>${group.items.map(item => `<li><div><strong>${esc(item.name)}</strong><small>${number(item.count)} × ${formatWeight(item,item.pack)} · ${money(item.price)} за единицу</small></div><b>${money(item.total)}</b></li>`).join('')}</ul></article>`).join('')}
      </div>
      <p class="week-muted">${prepCopy}</p>`;
  }
  host.addEventListener('input',event => {
    const form = event.target.closest('[data-week-plan-form]');
    if (!form) return;
    settings = read(form);
    planned = false;
    plan = null;
    persist();
    render();
  });
  host.addEventListener('submit',event => {
    event.preventDefault();
    settings = read(event.target);
    planned = true;
    persist();
    plan = buildWeeklyMenu(settings,getKitchen());
    render();
    if (!plan.error) summary.scrollIntoView({block:'start'});
  });
  summary.addEventListener('click',event => {
    const id = event.target.closest('[data-week-recipe]')?.dataset.weekRecipe;
    if (id) onRecipe(id);
  });
  return {
    sync,settingsChanged,
    recipe(id) {return plan?.week?.flatMap(day => day.meals).find(meal => meal.recipe.id === id)?.recipe;},
  };
}
