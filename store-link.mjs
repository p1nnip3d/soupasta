import { createCipheriv, createDecipheriv, createHash, randomBytes } from 'node:crypto';

const phonePattern = /^\+374\d{8}$/;
const sessionDomain = Buffer.from('soupasta:yerevan-city:v1:');

function shopSession(value) {
  if (!phonePattern.test(value?.phone || '') || typeof value.userToken !== 'string'
    || !value.userToken || value.userToken.length > 12000 || /\s/u.test(value.userToken)) return null;
  return {phone:value.phone, userToken:value.userToken};
}

function expired(jwt) {
  try {
    const {exp} = JSON.parse(Buffer.from(jwt.split('.')[1], 'base64url').toString('utf8'));
    return Number.isFinite(exp) && exp * 1000 <= Date.now();
  } catch {
    return false;
  }
}

export function createStoreLinks(firebase, encodedKey, HttpError) {
  if (!firebase || !/^[A-Za-z0-9_-]{43}$/.test(encodedKey || '')) return null;
  const key = Buffer.from(encodedKey, 'base64url');
  const identityUrl = 'https://identitytoolkit.googleapis.com/v1/accounts:lookup?key=' + firebase.apiKey;
  const documentBase = 'https://firestore.googleapis.com/v1/projects/' + firebase.projectId
    + '/databases/(default)/documents/users/';
  const identities = new Map();

  function aad(uid) {
    return Buffer.concat([sessionDomain, Buffer.from(firebase.projectId + '/' + uid)]);
  }
  function encrypt(uid, session) {
    const iv = randomBytes(12);
    const cipher = createCipheriv('aes-256-gcm', key, iv);
    cipher.setAAD(aad(uid));
    const data = Buffer.concat([cipher.update(JSON.stringify(session), 'utf8'), cipher.final()]);
    return 'v1.' + Buffer.concat([iv, cipher.getAuthTag(), data]).toString('base64url');
  }
  function decrypt(uid, ciphertext) {
    try {
      if (typeof ciphertext !== 'string' || !/^v1\.[A-Za-z0-9_-]{39,24000}$/.test(ciphertext)) throw Error();
      const bytes = Buffer.from(ciphertext.slice(3), 'base64url');
      const decipher = createDecipheriv('aes-256-gcm', key, bytes.subarray(0, 12));
      decipher.setAAD(aad(uid));
      decipher.setAuthTag(bytes.subarray(12, 28));
      const data = Buffer.concat([decipher.update(bytes.subarray(28)), decipher.final()]);
      const session = shopSession(JSON.parse(data.toString('utf8')));
      if (session) return session;
    } catch {
      // An unreadable record cannot authorize a store request.
    }
    throw new HttpError(503, 'Не удалось открыть сохранённый вход в магазин. Можно отключить привязку и подключить магазин снова.');
  }

  async function request(url, options) {
    try {
      const response = await fetch(url, {...options, signal:AbortSignal.timeout(12000)});
      const result = await response.json().catch(() => null);
      return {response, result};
    } catch {
      throw new HttpError(503, 'Привязка магазина временно недоступна. Попробуй чуть позже.');
    }
  }

  async function verify(token) {
    const {response, result} = await request(identityUrl, {
      method:'POST', headers:{'Content-Type':'application/json'}, body:JSON.stringify({idToken:token}),
    });
    if (response.status >= 500 || response.status === 429) throw new HttpError(503, 'Проверка аккаунта SouPasta временно недоступна.');
    const user = result?.users?.[0];
    if (!response.ok || typeof user?.localId !== 'string' || !/^[A-Za-z0-9_-]{1,128}$/.test(user.localId)) {
      throw new HttpError(401, 'Войди в аккаунт SouPasta снова.');
    }
    if (user.emailVerified !== true || user.disabled === true) throw new HttpError(403, 'Подтверди почту аккаунта SouPasta.');
    return user.localId;
  }

  async function account(authorization) {
    const token = /^Bearer ([A-Za-z0-9_.-]{20,8192})$/.exec(authorization || '')?.[1];
    if (!token) throw new HttpError(401, 'Войди в аккаунт SouPasta.');
    const now = Date.now();
    const fingerprint = createHash('sha256').update(token).digest('hex');
    let entry = identities.get(fingerprint);
    if (!entry || entry.until <= now) {
      for (const [key, cached] of identities) if (cached.until <= now) identities.delete(key);
      if (identities.size >= 128) identities.delete(identities.keys().next().value);
      entry = {uid:verify(token), until:now + 30000};
      identities.set(fingerprint, entry);
    }
    try {
      return {uid:await entry.uid, token};
    } catch (error) {
      if (identities.get(fingerprint) === entry) identities.delete(fingerprint);
      throw error;
    }
  }

  async function firestore(owner, method, updateTime, fields) {
    const url = new URL(documentBase + encodeURIComponent(owner.uid) + '/storeConnections/yerevan-city');
    if (method !== 'GET') {
      if (updateTime) url.searchParams.set('currentDocument.updateTime', updateTime);
      else if (method === 'PATCH') url.searchParams.set('currentDocument.exists', 'false');
    }
    const {response, result} = await request(url, {
      method,
      headers:{Authorization:'Bearer ' + owner.token, 'Content-Type':'application/json'},
      body:fields && JSON.stringify({fields}),
    });
    if (response.ok) return result;
    if (response.status === 404 && method === 'GET' && result?.error?.status === 'NOT_FOUND') return null;
    if (response.status === 401 || response.status === 403) throw new HttpError(401, 'Проверь вход и подтверждение почты в SouPasta.');
    if (response.status === 409 || result?.error?.status === 'FAILED_PRECONDITION') {
      throw new HttpError(409, 'Привязка магазина изменилась на другом устройстве. Обнови её состояние.');
    }
    throw new HttpError(503, 'Не удалось сохранить или получить привязку магазина. Попробуй ещё раз.');
  }

  return {
    account,
    async load(owner) {
      const doc = await firestore(owner, 'GET');
      return doc && {ciphertext:doc.fields?.ciphertext?.stringValue, updateTime:doc.updateTime};
    },
    session(owner, record) {
      if (!record) return null;
      const session = decrypt(owner.uid, record.ciphertext);
      return {...session, expired:expired(session.userToken)};
    },
    async save(owner, current, value) {
      const session = shopSession(value);
      if (!session) throw new HttpError(502, 'Магазин не вернул действующую сессию. Запроси новый код.');
      await firestore(owner, 'PATCH', current?.updateTime, {
        ciphertext:{stringValue:encrypt(owner.uid, session)},
      });
    },
    async unlink(owner, current) {
      if (current) await firestore(owner, 'DELETE', current.updateTime);
    },
  };
}
