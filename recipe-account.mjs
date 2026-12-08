const guestPrefix = 'soupasta.recipe-history.';
const pendingPrefix = uid => 'soupasta.recipe-pending.' + uid + '.';
const firebaseSdk = 'https://www.gstatic.com/firebasejs/13.4.0/';
const isText = value => typeof value === 'string' && value.length > 0;

function historyEntry(id, value) {
  if (!/^[a-z0-9-]{1,80}$/.test(id) || !Number.isFinite(value?.createdAt)
    || !Number.isFinite(new Date(value.createdAt).getTime())) return null;
  const {request, recipes} = value;
  if (!isText(request?.text) || !['pantry', 'dish'].includes(request.kind)
    || !Array.isArray(request.pantry) || !request.pantry.every(isText)
    || !Array.isArray(recipes) || !recipes.length || recipes.length > 3) return null;
  if (!recipes.every((recipe, index) => recipe?.id === 'generated-' + id + '-' + index
    && isText(recipe.title) && isText(recipe.description) && isText(recipe.category) && isText(recipe.difficulty)
    && isText(recipe.art) && Number.isInteger(recipe.servings) && recipe.servings > 0 && Number.isFinite(recipe.time)
    && Array.isArray(recipe.ingredients) && recipe.ingredients.every(item =>
      isText(item?.name) && isText(item.unit) && isText(item.key) && Number.isFinite(item.amount))
    && Array.isArray(recipe.steps) && recipe.steps.every(isText))) return null;
  return {id, createdAt:value.createdAt, request, recipes};
}

function readLocalEntries(prefix) {
  const entries = new Map();
  try {
    for (const key of Object.keys(localStorage)) {
      if (!key.startsWith(prefix)) continue;
      try {
        const entry = historyEntry(key.slice(prefix.length), JSON.parse(localStorage.getItem(key)));
        if (entry) entries.set(entry.id, entry);
      } catch {
        // A damaged entry should not hide the other recipes.
      }
    }
  } catch {
    // History can still be used in memory if browser storage is unavailable.
  }
  return entries;
}

export function createRecipeHistory(onChange) {
  const guests = readLocalEntries(guestPrefix);
  const pendingByOwner = new Map();
  let session = null;
  let remote = new Map();
  let storageFailed = false;

  function pending(uid) {
    if (!pendingByOwner.has(uid)) pendingByOwner.set(uid, readLocalEntries(pendingPrefix(uid)));
    return pendingByOwner.get(uid);
  }

  function storeEntry(entries, prefix, entry) {
    entries.set(entry.id, entry);
    try {
      localStorage.setItem(prefix + entry.id, JSON.stringify(entry));
    } catch {
      storageFailed = true;
    }
  }

  async function flush() {
    const active = session;
    if (!active || active.flushing || !active.loaded) return;
    active.flushing = true;
    active.writeError = false;
    const entries = pending(active.uid);
    try {
      for (const [id, entry] of entries) {
        if (session !== active) break;
        if (!remote.has(id)) await active.write(entry);
        entries.delete(id);
        try { localStorage.removeItem(pendingPrefix(active.uid) + id); } catch {}
        if (session === active) remote.set(id, entry);
      }
    } catch {
      active.writeError = true;
    } finally {
      active.flushing = false;
      if (session === active) onChange();
    }
  }

  return {
    get owner() { return session?.uid ?? null; },
    get entries() {
      const entries = session ? new Map([...pending(session.uid), ...remote]) : guests;
      return [...entries.values()].sort((a, b) => b.createdAt - a.createdAt);
    },
    get guestCount() {
      if (!session?.loaded) return 0;
      for (const [id, entry] of readLocalEntries(guestPrefix)) guests.set(id, entry);
      return [...guests.keys()].filter(id => !remote.has(id) && !pending(session.uid).has(id)).length;
    },
    get status() {
      if (session?.readError || session?.writeError) return 'Синхронизация временно недоступна.';
      if (session && (!session.loaded || pending(session.uid).size)) return 'Синхронизирую историю…';
      if (session) return 'История синхронизирована.';
      return storageFailed ? 'Часть истории доступна до закрытия страницы.' : '';
    },
    get canRetry() { return Boolean(session?.readError || session?.writeError); },
    useAccount(uid, write) {
      if ((session?.uid ?? null) === uid) return;
      session = uid ? {uid, write, loaded:false, flushing:false, readError:false, writeError:false} : null;
      remote = new Map();
      onChange(true);
    },
    receive(uid, documents) {
      if (session?.uid !== uid) return;
      for (const {id, payload} of documents) {
        try {
          const entry = historyEntry(id, JSON.parse(payload));
          if (entry) remote.set(id, entry);
        } catch {}
      }
      session.loaded = true;
      session.readError = false;
      onChange();
      void flush();
    },
    readFailed(uid) {
      if (session?.uid !== uid) return;
      session.readError = true;
      onChange();
    },
    add(entry, uid) {
      if (uid) storeEntry(pending(uid), pendingPrefix(uid), entry);
      else storeEntry(guests, guestPrefix, entry);
      if ((session?.uid ?? null) === uid) {
        onChange();
        void flush();
      }
    },
    importGuests() {
      if (!session?.loaded) return;
      for (const [id, entry] of readLocalEntries(guestPrefix)) guests.set(id, entry);
      const queue = pending(session.uid);
      for (const [id, entry] of guests) {
        if (!remote.has(id) && !queue.has(id)) storeEntry(queue, pendingPrefix(session.uid), entry);
      }
      onChange();
      void flush();
    },
  };
}

const errorCopy = {
  'auth/invalid-credential': 'Проверь адрес почты и пароль.',
  'auth/user-not-found': 'Проверь адрес почты и пароль.',
  'auth/wrong-password': 'Проверь адрес почты и пароль.',
  'auth/invalid-email': 'Проверь адрес электронной почты.',
  'auth/weak-password': 'Используй пароль длиной не меньше 8 символов.',
  'auth/email-already-in-use': 'Этот адрес уже зарегистрирован. Войди или восстанови пароль.',
  'auth/too-many-requests': 'Слишком много попыток. Попробуй немного позже.',
  'auth/network-request-failed': 'Не удалось подключиться. Проверь интернет.',
};

export async function connectRecipeAccount(config, history, refreshHistory, setStoreOwner) {
  const dialog = document.getElementById('accountDialog');
  const button = document.getElementById('accountButton');
  const form = document.getElementById('accountForm');
  const email = form.elements.email;
  const password = form.elements.password;
  const title = document.getElementById('accountTitle');
  const flowNote = document.getElementById('accountFlowNote');
  const submit = document.getElementById('accountSubmit');
  const swap = document.getElementById('accountSwap');
  const reset = document.getElementById('accountReset');
  const back = document.getElementById('accountBack');
  const message = document.getElementById('accountMessage');
  const summary = document.getElementById('accountSummary');
  const footer = document.getElementById('accountFooter');
  const verification = document.getElementById('accountVerification');
  const address = document.getElementById('accountAddress');
  const details = document.getElementById('accountDetails');
  const confirm = document.getElementById('accountConfirm');
  const resend = document.getElementById('accountResend');
  const leave = document.getElementById('accountLeave');
  const importButton = document.getElementById('importGuestHistory');
  const retryButton = document.getElementById('retryHistorySync');
  const setMessage = (text, error = false) => {
    message.textContent = text;
    message.classList.toggle('error', error);
  };
  button.hidden = false;
  button.addEventListener('click', () => dialog.showModal());
  document.getElementById('accountClose').addEventListener('click', () => dialog.close());
  dialog.addEventListener('close', () => { password.value = ''; });

  let appSdk, authSdk, firestore;
  try {
    [appSdk, authSdk, firestore] = await Promise.all([
      import(firebaseSdk + 'firebase-app.js'), import(firebaseSdk + 'firebase-auth.js'), import(firebaseSdk + 'firebase-firestore.js'),
    ]);
  } catch {
    title.textContent = 'Аккаунт SouPasta';
    setMessage('Вход временно недоступен. Обнови страницу и попробуй снова.', true);
    return;
  }
  const app = appSdk.initializeApp(config);
  const auth = authSdk.getAuth(app);
  auth.languageCode = 'ru';
  const database = firestore.getFirestore(app);
  let mode = 'login';
  let busy = false;
  let authReady = false;
  let updateUser = null;
  let stopHistory = null;

  function renderAccount() {
    const user = updateUser;
    flowNote.hidden = Boolean(user);
    flowNote.textContent = {
      login: 'Войди, чтобы сохранять историю рецептов между устройствами и подключить Yerevan City.',
      register: 'После регистрации подтвердим твой адрес по ссылке в письме.',
      reset: 'Пришлём ссылку для восстановления пароля на твою почту.',
    }[mode];
    form.hidden = Boolean(user);
    summary.hidden = !user;
    footer.hidden = !user;
    const buttonLabel = user ? 'Профиль' : 'Войти';
    button.setAttribute('aria-label', buttonLabel);
    button.title = buttonLabel;
    title.textContent = user ? 'Профиль'
      : {login:'Войти', register:'Создать аккаунт', reset:'Восстановить пароль'}[mode];
    address.textContent = user?.email || '';
    details.textContent = user?.emailVerified ? 'История доступна на устройствах, где ты вошёл.'
      : 'Подтверди адрес по ссылке в письме, чтобы синхронизировать историю.';
    verification.hidden = confirm.hidden = resend.hidden = !user || user.emailVerified;
    password.closest('label').hidden = mode === 'reset';
    password.required = mode !== 'reset';
    password.autocomplete = mode === 'register' ? 'new-password' : 'current-password';
    if (mode === 'register') password.minLength = 8;
    else password.removeAttribute('minlength');
    submit.textContent = {login:'Войти', register:'Создать аккаунт', reset:'Отправить письмо'}[mode];
    swap.hidden = reset.hidden = mode !== 'login';
    back.hidden = mode === 'login';
  }

  function listenToHistory(uid) {
    stopHistory?.();
    const collection = firestore.collection(database, 'users', uid, 'recipeHistory');
    history.useAccount(uid, entry => firestore.setDoc(firestore.doc(collection, entry.id), {payload:JSON.stringify(entry)}));
    stopHistory = firestore.onSnapshot(collection, {includeMetadataChanges:true}, snapshot => {
      if (snapshot.metadata.fromCache) return;
      history.receive(uid, snapshot.docs.filter(doc => !doc.metadata.hasPendingWrites)
        .map(doc => ({id:doc.id, payload:doc.data().payload})));
    }, () => history.readFailed(uid));
  }

  function syncUser(user) {
    updateUser = user;
    const uid = user?.emailVerified ? user.uid : null;
    setStoreOwner(uid, uid ? () => user.getIdToken() : null);
    if (uid !== history.owner) {
      if (uid) listenToHistory(uid);
      else {
        stopHistory?.();
        stopHistory = null;
        history.useAccount(null);
      }
    }
    renderAccount();
    refreshHistory();
  }

  function changeMode(next) {
    mode = next;
    password.value = '';
    setMessage('');
    renderAccount();
    email.focus();
  }

  async function act(action, failure = 'Не удалось выполнить запрос. Попробуй ещё раз.') {
    if (busy) return;
    busy = true;
    dialog.querySelectorAll('button:not(#accountClose)').forEach(item => { item.disabled = true; });
    setMessage('');
    try {
      await action();
    } catch (error) {
      setMessage(errorCopy[error.code] || failure, true);
    } finally {
      busy = false;
      dialog.querySelectorAll('button:not(#accountClose)').forEach(item => { item.disabled = false; });
    }
  }

  authSdk.onIdTokenChanged(auth, user => {
    if (!authReady) {
      authReady = true;
      setMessage('');
    }
    syncUser(user);
  }, () => setMessage('Не удалось проверить вход. Обнови страницу и попробуй снова.', true));
  swap.addEventListener('click', () => changeMode('register'));
  reset.addEventListener('click', () => changeMode('reset'));
  back.addEventListener('click', () => changeMode('login'));
  form.addEventListener('submit', event => {
    event.preventDefault();
    void act(async () => {
      const address = email.value.trim();
      if (mode === 'reset') {
        await authSdk.sendPasswordResetEmail(auth, address).catch(error => {
          if (error.code !== 'auth/user-not-found') throw error;
        });
        setMessage('Если аккаунт существует, на этот адрес придёт письмо для сброса пароля.');
      } else if (mode === 'register') {
        const {user} = await authSdk.createUserWithEmailAndPassword(auth, address, password.value);
        syncUser(user);
        await authSdk.sendEmailVerification(user);
        setMessage('Отправил письмо для подтверждения почты.');
      } else {
        const {user} = await authSdk.signInWithEmailAndPassword(auth, address, password.value);
        syncUser(user);
        if (user.emailVerified) dialog.close();
      }
    });
    password.value = '';
  });
  confirm.addEventListener('click', () => void act(async () => {
    const user = auth.currentUser;
    if (!user) return;
    await authSdk.reload(user);
    await authSdk.getIdToken(user, true);
    if (auth.currentUser?.uid !== user.uid) return;
    syncUser(user);
    setMessage(user.emailVerified ? 'Почта подтверждена.' : 'Подтверждение пока не получено. Открой ссылку из письма.');
  }));
  resend.addEventListener('click', () => void act(async () => {
    await authSdk.sendEmailVerification(auth.currentUser);
    setMessage('Отправил письмо для подтверждения почты.');
  }));
  leave.addEventListener('click', () => void act(async () => {
    await authSdk.signOut(auth);
    syncUser(null);
    changeMode('login');
    dialog.close();
  }));
  importButton.addEventListener('click', () => history.importGuests());
  retryButton.addEventListener('click', () => {
    if (history.owner) listenToHistory(history.owner);
  });
}
