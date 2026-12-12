// Cooking mode (one big step at a time, screen kept awake) and kitchen timers found in step text.

const escapeHtml = value => String(value ?? '').replace(/[&<>"']/g, char =>
  ({'&':'&amp;', '<':'&lt;', '>':'&gt;', '"':'&quot;', "'":'&#39;'})[char]);

const unitSeconds = [
  [/^(?:ч|час|часа|часов)$/, 3600],
  [/^(?:мин|минута|минуты|минут|минуту)$/, 60],
  [/^(?:сек|секунда|секунды|секунд|секунду)$/, 1],
];

/** Durations mentioned in a recipe step, e.g. "Вари 8–10 минут" → one 8-minute timer (check early). */
export function stepTimers(text) {
  const found = [];
  const pattern = /(\d+(?:[.,]\d+)?)(?:\s*(?:-|–|—|до)\s*(\d+(?:[.,]\d+)?))?\s*(час(?:а|ов)?|ч|мин(?:ут[уы]?|ута)?|сек(?:унд[уы]?|унда)?)(?![а-яё])/gi;
  for (const match of String(text || '').matchAll(pattern)) {
    const unit = unitSeconds.find(([rule]) => rule.test(match[3].toLowerCase()));
    if (!unit) continue;
    const seconds = Math.round(Number(match[1].replace(',', '.')) * unit[1]);
    if (seconds < 30 || seconds > 12 * 3600) continue;
    if (found.some(timer => timer.seconds === seconds)) continue;
    found.push({seconds, label:durationLabel(seconds)});
  }
  return found.slice(0, 3);
}

export function durationLabel(seconds) {
  if (seconds % 3600 === 0) return `${seconds / 3600} ч`;
  if (seconds >= 3600) return `${Math.floor(seconds / 3600)} ч ${Math.round(seconds % 3600 / 60)} мин`;
  if (seconds % 60 === 0) return `${seconds / 60} мин`;
  if (seconds > 60) return `${Math.floor(seconds / 60)} мин ${seconds % 60} с`;
  return `${seconds} с`;
}

function clock(seconds) {
  const value = Math.max(0, Math.ceil(seconds));
  const hours = Math.floor(value / 3600);
  const minutes = Math.floor(value % 3600 / 60);
  const rest = String(value % 60).padStart(2, '0');
  return hours ? `${hours}:${String(minutes).padStart(2, '0')}:${rest}` : `${minutes}:${rest}`;
}

/** HTML for the timer buttons of one step. */
export function timerButtonsHtml(text, context, icon = '') {
  return stepTimers(text).map(timer =>
    `<button type="button" class="step-timer" data-timer-seconds="${timer.seconds}" data-timer-context="${escapeHtml(context)}"
      aria-label="Таймер на ${escapeHtml(timer.label)}">${icon}<span>${escapeHtml(timer.label)}</span></button>`).join('');
}

/** Running timers live in a small dock at the bottom of the page and keep going while you browse. */
export function createKitchenTimers() {
  const timers = [];
  let tick = 0;
  let audio;
  const dock = document.createElement('section');
  dock.className = 'timer-dock';
  dock.setAttribute('aria-label', 'Таймеры');
  dock.hidden = true;
  const announcer = document.createElement('p');
  announcer.className = 'visually-hidden';
  announcer.setAttribute('role', 'status');
  document.body.append(dock, announcer);

  function chime() {
    try {
      audio ||= new AudioContext();
      const start = audio.currentTime;
      [0, .35, .7].forEach(offset => {
        const tone = audio.createOscillator();
        const gain = audio.createGain();
        tone.frequency.value = 880;
        gain.gain.setValueAtTime(.0001, start + offset);
        gain.gain.exponentialRampToValueAtTime(.25, start + offset + .02);
        gain.gain.exponentialRampToValueAtTime(.0001, start + offset + .3);
        tone.connect(gain).connect(audio.destination);
        tone.start(start + offset);
        tone.stop(start + offset + .32);
      });
    } catch {
      // Sound is a bonus; the dock still shows that the timer is done.
    }
    navigator.vibrate?.([300, 150, 300, 150, 300]);
  }

  function finish(timer) {
    timer.done = true;
    chime();
    announcer.textContent = `Таймер «${timer.context}» на ${timer.label} закончился.`;
    if (document.hidden && 'Notification' in window && Notification.permission === 'granted') {
      try { new Notification('SouPasta: таймер закончился', {body:`${timer.context} · ${timer.label}`, tag:'soupasta-timer-' + timer.id}); } catch {}
    }
  }

  function render() {
    const now = Date.now();
    for (const timer of timers) if (!timer.done && timer.endsAt <= now) finish(timer);
    dock.hidden = !timers.length;
    dock.innerHTML = timers.map(timer => `
      <div class="timer-chip${timer.done ? ' is-done' : ''}">
        <span class="timer-chip-text"><b>${timer.done ? 'Готово!' : clock((timer.endsAt - now) / 1000)}</b>
          <small>${escapeHtml(timer.context)} · ${escapeHtml(timer.label)}</small></span>
        <button type="button" data-timer-cancel="${timer.id}" aria-label="${timer.done ? 'Убрать таймер' : 'Остановить таймер'} ${escapeHtml(timer.label)}">×</button>
      </div>`).join('');
    if (!timers.some(timer => !timer.done)) { clearInterval(tick); tick = 0; }
  }

  dock.addEventListener('click', event => {
    const cancel = event.target.closest('[data-timer-cancel]');
    if (!cancel) return;
    const index = timers.findIndex(timer => String(timer.id) === cancel.dataset.timerCancel);
    if (index >= 0) timers.splice(index, 1);
    render();
  });
  document.addEventListener('visibilitychange', () => { if (!document.hidden) render(); });

  return {
    start(seconds, context) {
      const total = Number(seconds);
      if (!Number.isFinite(total) || total <= 0) return;
      timers.push({id:Date.now() + Math.random(), endsAt:Date.now() + total * 1000, label:durationLabel(total), context:context || 'Таймер', done:false});
      timers.sort((a, b) => a.endsAt - b.endsAt);
      try { audio ||= new AudioContext(); void audio.resume(); } catch {}
      if ('Notification' in window && Notification.permission === 'default') void Notification.requestPermission().catch(() => {});
      announcer.textContent = `Таймер на ${durationLabel(total)} запущен.`;
      if (!tick) tick = setInterval(render, 1000);
      render();
    },
    get dock() { return dock; },
  };
}

/** Full-screen, step-by-step cooking view. */
export function openCookingMode({title, sections, ingredients, timers, icons = {}}) {
  const steps = sections.flatMap(section => section.steps.map(text => ({section:section.label, text})));
  if (!steps.length) return;
  const opener = document.activeElement;
  let index = 0;
  let wakeLock = null;
  let touchStart = null;
  const overlay = document.createElement('div');
  overlay.className = 'cook-mode';
  overlay.setAttribute('role', 'dialog');
  overlay.setAttribute('aria-modal', 'true');
  overlay.setAttribute('aria-labelledby', 'cookModeTitle');
  overlay.innerHTML = `
    <header class="cook-mode-top">
      <button type="button" class="cook-mode-close" data-cook-close aria-label="Закрыть режим готовки">×</button>
      <div class="cook-mode-heading"><h2 id="cookModeTitle">${escapeHtml(title)}</h2><p data-cook-progress></p></div>
      <button type="button" class="cook-mode-ingredients-toggle" data-cook-ingredients aria-expanded="false">Продукты</button>
    </header>
    <div class="cook-mode-bar" aria-hidden="true"><span data-cook-bar></span></div>
    <section class="cook-mode-ingredients" data-cook-ingredient-list hidden aria-label="Продукты">
      <ul>${ingredients.map(item => `<li><span>${escapeHtml(item.name)}</span><span>${escapeHtml(item.amount)}</span></li>`).join('')}</ul>
    </section>
    <main class="cook-mode-step" data-cook-step aria-live="polite"></main>
    <footer class="cook-mode-nav">
      <button type="button" class="cook-mode-back" data-cook-move="-1">Назад</button>
      <button type="button" class="cook-mode-next" data-cook-move="1">Дальше</button>
    </footer>`;
  const background = [...document.body.children].filter(element => element !== overlay && element !== timers.dock && !element.inert);
  document.body.append(overlay);
  document.body.classList.add('is-cooking');
  background.forEach(element => { element.inert = true; });

  async function keepScreenOn() {
    try { if (!document.hidden && 'wakeLock' in navigator) wakeLock = await navigator.wakeLock.request('screen'); } catch {}
  }
  const onVisibility = () => { if (!document.hidden && overlay.isConnected) void keepScreenOn(); };
  document.addEventListener('visibilitychange', onVisibility);
  void keepScreenOn();

  function render() {
    const step = steps[index];
    overlay.querySelector('[data-cook-progress]').textContent = `Шаг ${index + 1} из ${steps.length}`;
    overlay.querySelector('[data-cook-bar]').style.width = `${(index + 1) / steps.length * 100}%`;
    overlay.querySelector('[data-cook-step]').innerHTML = `
      <p class="cook-mode-section">${escapeHtml(step.section)}</p>
      <p class="cook-mode-text">${escapeHtml(step.text)}</p>
      <div class="cook-mode-timers">${timerButtonsHtml(step.text, `Шаг ${index + 1}`, icons.clock || '')}</div>`;
    overlay.querySelector('[data-cook-move="-1"]').disabled = index === 0;
    overlay.querySelector('[data-cook-move="1"]').textContent = index === steps.length - 1 ? 'Готово' : 'Дальше';
  }

  function close() {
    document.removeEventListener('visibilitychange', onVisibility);
    document.removeEventListener('keydown', onKey);
    void wakeLock?.release().catch(() => {});
    background.forEach(element => { element.inert = false; });
    document.body.classList.remove('is-cooking');
    overlay.remove();
    opener?.focus?.({preventScroll:true});
  }

  function move(direction) {
    if (direction > 0 && index === steps.length - 1) return close();
    index = Math.max(0, Math.min(steps.length - 1, index + direction));
    render();
  }

  function onKey(event) {
    if (event.key === 'Escape') { event.preventDefault(); close(); }
    else if (event.key === 'ArrowRight' && !event.target.closest('button')) move(1);
    else if (event.key === 'ArrowLeft' && !event.target.closest('button')) move(-1);
  }
  document.addEventListener('keydown', onKey);

  overlay.addEventListener('click', event => {
    if (event.target.closest('[data-cook-close]')) return close();
    const moveButton = event.target.closest('[data-cook-move]');
    if (moveButton) return move(Number(moveButton.dataset.cookMove));
    const toggle = event.target.closest('[data-cook-ingredients]');
    if (toggle) {
      const list = overlay.querySelector('[data-cook-ingredient-list]');
      list.hidden = !list.hidden;
      toggle.setAttribute('aria-expanded', String(!list.hidden));
      return;
    }
    const timer = event.target.closest('[data-timer-seconds]');
    if (timer) timers.start(Number(timer.dataset.timerSeconds), timer.dataset.timerContext);
  });
  overlay.addEventListener('touchstart', event => { touchStart = event.touches[0]; }, {passive:true});
  overlay.addEventListener('touchend', event => {
    if (!touchStart || event.target.closest('.cook-mode-ingredients')) return;
    const end = event.changedTouches[0];
    const dx = end.clientX - touchStart.clientX;
    if (Math.abs(dx) > 60 && Math.abs(dx) > Math.abs(end.clientY - touchStart.clientY) * 1.5) move(dx < 0 ? 1 : -1);
    touchStart = null;
  }, {passive:true});

  render();
  overlay.querySelector('[data-cook-move="1"]').focus();
}
