// UniPool push notifications (Cloudflare Worker, free plan).
//
// The app calls this Worker right after something happens. The Worker
// checks the caller's Firebase login, reads Firestore with a service
// account, and sends a Firebase Cloud Messaging (FCM) push, so the phone
// gets the notification even when the app is closed.
//
// POST /notify   Authorization: Bearer <Firebase ID token>
//   { "type": "booking", "bookingId": "<rideId>_<riderUid>" } -> driver
//   { "type": "ride",    "rideId": "..." }                     -> all riders
//   { "type": "cancel",  "rideId": "..." }                     -> booked riders
//   { "type": "riderCancel", "bookingId": "..." }              -> driver
//   { "type": "chat", "bookingId": "...", "messageId": "..." } -> other person
//   { "type": "payment", "bookingId": "..." }                  -> other person
//   { "type": "arrived", "bookingId": "..." }                  -> rider
//
// Admin panel login by username (the real email never reaches the website):
// POST /admin-login  { "username": "adminunipool", "password": "..." }
//   -> { "token": "<Firebase custom token>" }  (only for accounts in admins/)
// POST /admin-reset  { "username": "adminunipool" }
//   -> password reset email to the real address; always { "ok": true }
//
// Settings (Cloudflare dashboard > Worker > Settings > Variables and Secrets):
//   PROJECT_ID               plain text, e.g. unipool-f3fa8
//   FIREBASE_SERVICE_ACCOUNT secret, the whole service-account JSON file
//   FIREBASE_API_KEY         plain text, the web apiKey (public identifier)
//   ADMIN_LOGINS             secret, JSON: {"adminunipool": "real@email.com"}

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'Authorization, Content-Type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

export default {
  async fetch(request, env) {
    if (request.method === 'OPTIONS') return new Response(null, { headers: CORS });
    const url = new URL(request.url);
    if (request.method === 'GET' && url.pathname === '/') {
      return json({ ok: true, service: 'unipool-push' });
    }
    if (request.method === 'POST' && url.pathname === '/admin-login') {
      return adminLogin(request, env).catch((e) => json({ error: 'Sign-in failed. Try again.' }, 500));
    }
    if (request.method === 'POST' && url.pathname === '/admin-reset') {
      return adminReset(request, env).catch(() => json({ ok: true }));
    }
    if (request.method !== 'POST' || url.pathname !== '/notify') {
      return json({ error: 'not found' }, 404);
    }
    try {
      const idToken = (request.headers.get('Authorization') || '').replace(/^Bearer /, '');
      const caller = await verifyFirebaseIdToken(idToken, env.PROJECT_ID);
      const body = await request.json();
      const sa = JSON.parse(env.FIREBASE_SERVICE_ACCOUNT);
      const access = await googleAccessToken(sa);
      const sent = await handle(body, caller, env.PROJECT_ID, access);
      return json({ ok: true, sent });
    } catch (e) {
      return json({ error: String(e.message || e) }, e.status || 500);
    }
  },
};

async function handle(body, callerUid, projectId, access) {
  const db = firestore(projectId, access);

  if (body.type === 'booking') {
    const booking = await db.get(`bookings/${body.bookingId}`);
    if (!booking) throw httpError(404, 'booking not found');
    if (booking.passengerId !== callerUid) throw httpError(403, 'not your booking');
    const tokens = await db.tokensOf(booking.driverId);
    const where = booking.time ? `${booking.route} at ${booking.time}` : booking.route;
    return sendAll(projectId, access, tokens, {
      title: `${booking.passengerName || 'A rider'} booked a seat`,
      body: where || 'Open UniPool to see the booking.',
      data: { type: 'booking', rideId: booking.rideId || '' },
    });
  }

  if (body.type === 'ride') {
    const ride = await db.get(`rides/${body.rideId}`);
    if (!ride) throw httpError(404, 'ride not found');
    if (ride.driverId !== callerUid) throw httpError(403, 'not your ride');
    // Riders subscribe to the "new-rides" topic in the app
    await fcm(projectId, access, {
      topic: 'new-rides',
      notification: {
        title: `New ride: ${ride.from} to ${ride.to}`,
        body: `${ride.driverName} leaves at ${ride.time}. Rs ${ride.pricePerSeat} per seat.`,
      },
      data: { type: 'ride', rideId: body.rideId },
      android: { notification: { channel_id: 'unipool_rides', color: '#0F5132' } },
    });
    return 1;
  }

  if (body.type === 'cancel') {
    // Driver cancelled the ride (status = cancelled, with a reason)
    const ride = await db.get(`rides/${body.rideId}`);
    if (!ride) throw httpError(404, 'ride not found');
    if (ride.driverId !== callerUid) throw httpError(403, 'not your ride');
    const bookings = await db.query('bookings', 'rideId', body.rideId);
    const reason = ride.cancelReason ? ` Reason: ${ride.cancelReason}.` : '';
    let sent = 0;
    for (const b of bookings) {
      if (b.status === 'cancelled') continue;
      const tokens = await db.tokensOf(b.passengerId);
      sent += await sendAll(projectId, access, tokens, {
        title: 'Ride cancelled',
        body: `${ride.driverName} cancelled ${ride.from} to ${ride.to} at ${ride.time}.${reason}`,
        data: { type: 'cancel', rideId: body.rideId },
      });
    }
    return sent;
  }

  if (body.type === 'riderCancel') {
    // Rider gave up their seat -> tell the driver
    const b = await db.get(`bookings/${body.bookingId}`);
    if (!b) throw httpError(404, 'booking not found');
    if (b.passengerId !== callerUid) throw httpError(403, 'not your booking');
    const tokens = await db.tokensOf(b.driverId);
    const reason = b.cancelReason ? ` Reason: ${b.cancelReason}.` : '';
    return sendAll(projectId, access, tokens, {
      title: `${b.passengerName || 'A rider'} cancelled their seat`,
      body: `${b.route}${b.time ? ` at ${b.time}` : ''}.${reason}`,
      data: { type: 'riderCancel', bookingId: body.bookingId },
    });
  }

  if (body.type === 'chat') {
    // New chat message -> the other person on this booking
    const b = await db.get(`bookings/${body.bookingId}`);
    if (!b) throw httpError(404, 'booking not found');
    if (b.passengerId !== callerUid && b.driverId !== callerUid) {
      throw httpError(403, 'not your chat');
    }
    const m = await db.get(`bookings/${body.bookingId}/messages/${body.messageId}`);
    if (!m || m.from !== callerUid) throw httpError(404, 'message not found');
    const fromDriver = callerUid === b.driverId;
    const sender = (fromDriver ? b.driverName : b.passengerName) || 'UniPool';
    const to = fromDriver ? b.passengerId : b.driverId;
    const text = String(m.text || '');
    return sendAll(projectId, access, await db.tokensOf(to), {
      title: sender,
      body: text.length > 140 ? `${text.slice(0, 137)}...` : text,
      data: { type: 'chat', bookingId: body.bookingId },
    });
  }

  if (body.type === 'payment') {
    // Rider says "paid" -> driver; driver confirms -> rider gets receipt
    const b = await db.get(`bookings/${body.bookingId}`);
    if (!b) throw httpError(404, 'booking not found');
    if (b.payStatus === 'sent' && b.passengerId === callerUid) {
      return sendAll(projectId, access, await db.tokensOf(b.driverId), {
        title: `${b.passengerName || 'A rider'} says they paid Rs ${b.pricePerSeat || ''}`,
        body: 'Check your account and confirm in UniPool > Bookings.',
        data: { type: 'payment', bookingId: body.bookingId },
      });
    }
    if (b.payStatus === 'paid' && b.driverId === callerUid) {
      return sendAll(projectId, access, await db.tokensOf(b.passengerId), {
        title: 'Payment confirmed',
        body: `${b.driverName || 'The driver'} received Rs ${b.pricePerSeat || ''}. Your receipt is in Trips.`,
        data: { type: 'payment', bookingId: body.bookingId },
      });
    }
    if (b.payStatus === 'refunded' && b.driverId === callerUid) {
      return sendAll(projectId, access, await db.tokensOf(b.passengerId), {
        title: 'Refund sent',
        body: `${b.driverName || 'The driver'} returned Rs ${b.pricePerSeat || ''}. Your refund slip is in Trips.`,
        data: { type: 'payment', bookingId: body.bookingId },
      });
    }
    throw httpError(403, 'nothing to send');
  }

  if (body.type === 'arrived') {
    // Driver reached the pickup point -> tell the rider (like inDrive)
    const b = await db.get(`bookings/${body.bookingId}`);
    if (!b) throw httpError(404, 'booking not found');
    if (b.driverId !== callerUid) throw httpError(403, 'not your booking');
    if (!b.arrivedAt || b.status === 'cancelled') throw httpError(403, 'nothing to send');
    const ride = b.rideId ? await db.get(`rides/${b.rideId}`) : null;
    const car = ride && ride.vehicle
      ? ` ${ride.vehicle}${ride.vehiclePlate ? ` (${ride.vehiclePlate})` : ''}.` : '';
    return sendAll(projectId, access, await db.tokensOf(b.passengerId), {
      title: `${b.driverName || 'Your driver'} has arrived`,
      body: `Your driver is at the pickup point for ${b.route || 'your ride'}.${car} Please come out.`,
      data: { type: 'arrived', bookingId: body.bookingId },
    });
  }

  throw httpError(400, 'unknown type');
}

// ---------- FCM ----------

async function sendAll(projectId, access, tokens, msg) {
  let sent = 0;
  for (const token of tokens) {
    try {
      await fcm(projectId, access, {
        token,
        notification: { title: msg.title, body: msg.body },
        data: msg.data,
        android: { priority: 'HIGH', notification: { channel_id: 'unipool_rides', color: '#0F5132' } },
      });
      sent++;
    } catch (_) {
      // Old or uninstalled device; skip
    }
  }
  return sent;
}

async function fcm(projectId, access, message) {
  const res = await fetch(`https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${access}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ message }),
  });
  if (!res.ok) throw new Error(`FCM ${res.status}: ${await res.text()}`);
}

// ---------- Admin panel login (username -> real email stays here) ----------

const WRONG_LOGIN = 'Wrong username or password.';

function adminEmail(env, username) {
  const map = JSON.parse(env.ADMIN_LOGINS || '{}');
  const name = String(username || '').trim().toLowerCase();
  return Object.prototype.hasOwnProperty.call(map, name) ? map[name] : '';
}

async function identityToolkit(env, method, body) {
  const res = await fetch(
    `https://identitytoolkit.googleapis.com/v1/accounts:${method}?key=${env.FIREBASE_API_KEY}`,
    { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) },
  );
  return { ok: res.ok, data: await res.json().catch(() => ({})) };
}

async function adminLogin(request, env) {
  const { username, password } = await request.json().catch(() => ({}));
  const email = adminEmail(env, username);
  if (!email || !password) return json({ error: WRONG_LOGIN }, 401);

  // Password Firebase hi check karta hai (hum kahin save nahi karte).
  // Google access token saath saath le lo taake login jaldi ho.
  const sa = JSON.parse(env.FIREBASE_SERVICE_ACCOUNT);
  const accessP = googleAccessToken(sa);
  accessP.catch(() => {});
  const r = await identityToolkit(env, 'signInWithPassword', {
    email, password, returnSecureToken: false,
  });
  if (!r.ok) {
    const code = String(r.data?.error?.message || '');
    if (code.startsWith('TOO_MANY_ATTEMPTS')) {
      return json({ error: 'Too many tries. Please wait a little.' }, 429);
    }
    if (code.startsWith('USER_DISABLED')) return json({ error: 'This account is disabled.' }, 403);
    return json({ error: WRONG_LOGIN }, 401);
  }
  const uid = r.data.localId;

  const access = await accessP;
  const admin = await firestore(env.PROJECT_ID, access).get(`admins/${uid}`);
  if (!admin) return json({ error: 'This account has no admin access.' }, 403);

  // Firebase custom token: website isi se sign in karti hai
  const now = Math.floor(Date.now() / 1000);
  const token = await signJwt(
    { alg: 'RS256', typ: 'JWT' },
    {
      iss: sa.client_email,
      sub: sa.client_email,
      aud: 'https://identitytoolkit.googleapis.com/google.identity.identitytoolkit.v1.IdentityToolkit',
      iat: now,
      exp: now + 3600,
      uid,
      // admins/{uid} abhi check ho chuka: website dobara Firestore se na pooche
      claims: { admin: true },
    },
    sa.private_key,
  );
  return json({ token });
}

async function adminReset(request, env) {
  const { username } = await request.json().catch(() => ({}));
  const email = adminEmail(env, username);
  if (email) {
    await identityToolkit(env, 'sendOobCode', { requestType: 'PASSWORD_RESET', email });
  }
  // Hamesha ok, taake koi username guess na kar sake
  return json({ ok: true });
}

// ---------- Firestore REST (service account = admin) ----------

function firestore(projectId, access) {
  const base = `https://firestore.googleapis.com/v1/projects/${projectId}/databases/(default)/documents`;
  const headers = { Authorization: `Bearer ${access}` };
  return {
    async get(path) {
      const res = await fetch(`${base}/${path}`, { headers });
      if (res.status === 404) return null;
      if (!res.ok) throw new Error(`Firestore ${res.status}`);
      return fromFields((await res.json()).fields || {});
    },
    async query(collection, field, value) {
      const res = await fetch(`${base}:runQuery`, {
        method: 'POST',
        headers: { ...headers, 'Content-Type': 'application/json' },
        body: JSON.stringify({
          structuredQuery: {
            from: [{ collectionId: collection }],
            where: { fieldFilter: { field: { fieldPath: field }, op: 'EQUAL', value: { stringValue: value } } },
          },
        }),
      });
      if (!res.ok) throw new Error(`Firestore query ${res.status}`);
      return (await res.json()).filter((r) => r.document).map((r) => fromFields(r.document.fields || {}));
    },
    async tokensOf(uid) {
      if (!uid) return [];
      const doc = await this.get(`users/${uid}/private/push`);
      return Array.isArray(doc?.tokens) ? doc.tokens : [];
    },
  };
}

function fromFields(fields) {
  const out = {};
  for (const [k, v] of Object.entries(fields)) out[k] = fromValue(v);
  return out;
}

function fromValue(v) {
  if ('stringValue' in v) return v.stringValue;
  if ('integerValue' in v) return Number(v.integerValue);
  if ('doubleValue' in v) return v.doubleValue;
  if ('booleanValue' in v) return v.booleanValue;
  if ('timestampValue' in v) return v.timestampValue;
  if ('arrayValue' in v) return (v.arrayValue.values || []).map(fromValue);
  if ('mapValue' in v) return fromFields(v.mapValue.fields || {});
  return null;
}

// ---------- Google auth (service account -> OAuth access token) ----------

let cachedToken = null;

async function googleAccessToken(sa) {
  const now = Math.floor(Date.now() / 1000);
  if (cachedToken && cachedToken.exp - 60 > now) return cachedToken.value;
  const jwt = await signJwt(
    { alg: 'RS256', typ: 'JWT' },
    {
      iss: sa.client_email,
      scope: 'https://www.googleapis.com/auth/firebase.messaging https://www.googleapis.com/auth/datastore',
      aud: 'https://oauth2.googleapis.com/token',
      iat: now,
      exp: now + 3600,
    },
    sa.private_key,
  );
  const res = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: `grant_type=urn%3Aietf%3Aparams%3Aoauth%3Agrant-type%3Ajwt-bearer&assertion=${jwt}`,
  });
  if (!res.ok) throw new Error(`Google auth ${res.status}`);
  const data = await res.json();
  cachedToken = { value: data.access_token, exp: now + data.expires_in };
  return data.access_token;
}

async function signJwt(header, payload, pem) {
  const enc = (o) => b64url(new TextEncoder().encode(JSON.stringify(o)));
  const input = `${enc(header)}.${enc(payload)}`;
  const der = pemToDer(pem);
  const key = await crypto.subtle.importKey(
    'pkcs8', der, { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['sign'],
  );
  const sig = await crypto.subtle.sign('RSASSA-PKCS1-v1_5', key, new TextEncoder().encode(input));
  return `${input}.${b64url(new Uint8Array(sig))}`;
}

// ---------- Firebase ID token check (who is calling) ----------

let jwks = null;

async function verifyFirebaseIdToken(token, projectId) {
  if (!token) throw httpError(401, 'missing login');
  const [h, p, s] = token.split('.');
  if (!s) throw httpError(401, 'bad token');
  const header = JSON.parse(new TextDecoder().decode(b64urlDecode(h)));
  const payload = JSON.parse(new TextDecoder().decode(b64urlDecode(p)));
  const now = Math.floor(Date.now() / 1000);
  if (payload.aud !== projectId || payload.iss !== `https://securetoken.google.com/${projectId}`) {
    throw httpError(401, 'wrong project');
  }
  if (payload.exp < now || !payload.sub) throw httpError(401, 'expired login');

  if (!jwks || jwks.exp < now) {
    const res = await fetch(
      'https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com',
    );
    const maxAge = Number((res.headers.get('cache-control') || '').match(/max-age=(\d+)/)?.[1] || 3600);
    jwks = { keys: (await res.json()).keys, exp: now + maxAge };
  }
  const jwk = jwks.keys.find((k) => k.kid === header.kid);
  if (!jwk) throw httpError(401, 'unknown key');
  const key = await crypto.subtle.importKey(
    'jwk', jwk, { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['verify'],
  );
  const ok = await crypto.subtle.verify(
    'RSASSA-PKCS1-v1_5', key, b64urlDecode(s), new TextEncoder().encode(`${h}.${p}`),
  );
  if (!ok) throw httpError(401, 'bad signature');
  return payload.sub; // Firebase uid
}

// ---------- helpers ----------

function json(obj, status = 200) {
  return new Response(JSON.stringify(obj), {
    status,
    headers: { 'Content-Type': 'application/json', ...CORS },
  });
}

function httpError(status, message) {
  const e = new Error(message);
  e.status = status;
  return e;
}

function b64url(bytes) {
  let s = '';
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

function b64urlDecode(str) {
  const s = str.replace(/-/g, '+').replace(/_/g, '/');
  const bin = atob(s + '='.repeat((4 - (s.length % 4)) % 4));
  return Uint8Array.from(bin, (c) => c.charCodeAt(0));
}

function pemToDer(pem) {
  const b64 = pem.replace(/-----[^-]+-----/g, '').replace(/\s+/g, '');
  return Uint8Array.from(atob(b64), (c) => c.charCodeAt(0)).buffer;
}
