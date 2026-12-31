// Daily Light Bible — accounts + cloud sync backend (Cloudflare Worker + D1).
//
// Accounts are optional (Apple / Google / email); the app is fully usable
// as a guest with data only on device. Signing in enables cloud sync of
// the user's library (bookmarks, highlights, notes, journal, streak,
// plans) via PUT/GET /sync, last-write-wins on updatedAt.
//
// Privacy: passwords are PBKDF2 hashes, session tokens stored only as
// salted SHA-256 hashes, IPs stored only as salted hashes for rate
// limiting. No ads, no tracking, no analytics.

const DAY_MS = 86400000;
const SYNC_MAX_BODY_BYTES = 512 * 1024;
const SYNC_RATE_LIMIT_PER_MINUTE = 60;

function nowMs(request, env) {
  if (env.ALLOW_TEST_CLOCK === "1" && request) {
    const header = request.headers.get("x-test-now");
    if (header) {
      const parsed = /^\d+$/.test(header) ? Number(header) : Date.parse(header);
      if (Number.isFinite(parsed)) return parsed;
    }
  }
  return Date.now();
}

async function sha256Hex(text) {
  const digest = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(text)
  );
  return [...new Uint8Array(digest)]
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

function salt(env) {
  return String(env.SESSION_SALT || env.DEVICE_SALT || "dev-only-salt-change-me");
}

async function ipHash(env, request) {
  const ip =
    request.headers.get("cf-connecting-ip") ||
    request.headers.get("x-forwarded-for") ||
    "unknown";
  return sha256Hex(salt(env) + ":ip:" + ip.split(",")[0].trim());
}

function json(body, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      "content-type": "application/json; charset=utf-8",
      "cache-control": "no-store",
      // No Access-Control-Allow-Origin on purpose: the only client is the
      // native app (no browser origin). Browsers therefore cannot read
      // responses cross-origin, which is the lockdown we want for v1.
      "x-content-type-options": "nosniff",
    },
  });
}

function error(code, status) {
  return json({ error: code }, status);
}

// In-memory POST rate limit. Per-isolate, so it is a speed bump against
// naive flooding, not a hard guarantee. v2 hardening: App Attest +
// Cloudflare rate-limiting rules (see README).
const rateBuckets = new Map();
function rateLimited(key, now, limit = RATE_LIMIT_PER_MINUTE) {
  const windowStart = Math.floor(now / 60000);
  const bucketKey = key + ":" + windowStart;
  const count = (rateBuckets.get(bucketKey) || 0) + 1;
  rateBuckets.set(bucketKey, count);
  if (rateBuckets.size > 10000) rateBuckets.clear();
  return count > limit;
}


async function readBody(request, maxBytes = 16384) {
  const declared = Number(request.headers.get("content-length") || 0);
  if (declared > maxBytes) return { tooLarge: true };
  const text = await request.text();
  if (text.length > maxBytes) return { tooLarge: true };
  try {
    return { body: JSON.parse(text || "{}") };
  } catch (_) {
    return { invalid: true };
  }
}

// ------------------------------------------------------------------ auth ---
// Optional accounts. Guest use is unchanged: the whole app works with
// no account and data stays on device. Signing in enables cloud sync
// (PUT/GET /sync) so library/journal/streak survive a new phone.
//
// Providers: Sign in with Apple (identity token verified against Apple
// JWKS), Google (ID token verified against Google JWKS), email+password
// (PBKDF2-HMAC-SHA256 via WebCrypto, per-user salt, never plaintext).
// Sessions are random bearer tokens; only a salted SHA-256 hash is stored.

const APPLE_ISSUER = "https://appleid.apple.com";
const APPLE_JWKS_URL = "https://appleid.apple.com/auth/keys";
const APPLE_AUDIENCE = "com.abdulrahman.dailylightbible"; // bundle id
const GOOGLE_ISSUERS = ["https://accounts.google.com", "accounts.google.com"];
const GOOGLE_JWKS_URL = "https://www.googleapis.com/oauth2/v3/certs";
const SESSION_TTL_MS = 90 * DAY_MS;
const PBKDF2_ITERATIONS = 100000;
const AUTH_RATE_LIMIT_PER_MINUTE = 15;
const AUTH_MAX_BODY_BYTES = 16384; // identity tokens exceed the game cap
const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

const AUTH_TABLES_SQL = [
  `CREATE TABLE IF NOT EXISTS users (
     id TEXT PRIMARY KEY,
     email TEXT,
     display_name TEXT,
     password_hash TEXT,
     password_salt TEXT,
     password_iterations INTEGER,
     created_at INTEGER NOT NULL,
     updated_at INTEGER NOT NULL
   )`,
  `CREATE UNIQUE INDEX IF NOT EXISTS idx_users_email
     ON users (email) WHERE email IS NOT NULL`,
  `CREATE TABLE IF NOT EXISTS user_identities (
     provider TEXT NOT NULL,
     subject TEXT NOT NULL,
     user_id TEXT NOT NULL,
     email TEXT,
     created_at INTEGER NOT NULL,
     PRIMARY KEY (provider, subject)
   )`,
  `CREATE INDEX IF NOT EXISTS idx_identities_user ON user_identities (user_id)`,
  `CREATE TABLE IF NOT EXISTS sessions (
     token_hash TEXT PRIMARY KEY,
     user_id TEXT NOT NULL,
     device_hash TEXT,
     created_at INTEGER NOT NULL,
     expires_at INTEGER NOT NULL,
     last_seen INTEGER NOT NULL
   )`,
  `CREATE INDEX IF NOT EXISTS idx_sessions_user ON sessions (user_id)`,
  `CREATE TABLE IF NOT EXISTS password_resets (
     user_id TEXT PRIMARY KEY,
     code_hash TEXT NOT NULL,
     expires_at INTEGER NOT NULL,
     attempts INTEGER NOT NULL DEFAULT 0,
     created_at INTEGER NOT NULL
   )`,
];

const authTablesReadyFor = new WeakSet();
/** Idempotent; also shipped as migrations/0002_accounts.sql. Safe to run
 *  lazily so a deploy that forgets the migration still works. */
async function ensureAuthTables(env) {
  if (authTablesReadyFor.has(env.DB)) return;
  for (const sql of AUTH_TABLES_SQL) {
    await env.DB.prepare(sql).run();
  }
  authTablesReadyFor.add(env.DB);
}

function base64UrlEncode(bytes) {
  let binary = "";
  for (const b of bytes) binary += String.fromCharCode(b);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function base64UrlDecode(text) {
  const padded = text.replace(/-/g, "+").replace(/_/g, "/")
    .padEnd(Math.ceil(text.length / 4) * 4, "=");
  const binary = atob(padded);
  return Uint8Array.from(binary, (c) => c.charCodeAt(0));
}

function randomToken() {
  return base64UrlEncode(crypto.getRandomValues(new Uint8Array(32)));
}

async function sessionTokenHash(env, token) {
  return sha256Hex(salt(env) + ":session:" + token);
}

const jwksCache = new Map(); // url -> {keys, fetchedAt}
async function fetchJwks(url) {
  const cached = jwksCache.get(url);
  if (cached && Date.now() - cached.fetchedAt < 3600000) return cached.keys;
  const res = await fetch(url);
  if (!res.ok) throw new Error("jwks_fetch_failed");
  const body = await res.json();
  const keys = Array.isArray(body.keys) ? body.keys : [];
  jwksCache.set(url, { keys, fetchedAt: Date.now() });
  return keys;
}

/** Verify an RS256 JWT against a JWKS endpoint. Returns claims or null. */
async function verifyJwt(token, { jwksUrl, issuers, audiences, now }) {
  if (typeof token !== "string" || token.length > 8192) return null;
  const parts = token.split(".");
  if (parts.length !== 3) return null;
  let header, claims;
  try {
    header = JSON.parse(new TextDecoder().decode(base64UrlDecode(parts[0])));
    claims = JSON.parse(new TextDecoder().decode(base64UrlDecode(parts[1])));
  } catch (_) {
    return null;
  }
  if (header.alg !== "RS256" || typeof header.kid !== "string") return null;
  if (!issuers.includes(claims.iss)) return null;
  const auds = Array.isArray(claims.aud) ? claims.aud : [claims.aud];
  if (!auds.some((a) => audiences.includes(a))) return null;
  const nowSec = Math.floor(now / 1000);
  if (typeof claims.exp !== "number" || claims.exp <= nowSec) return null;
  if (typeof claims.sub !== "string" || !claims.sub) return null;

  let keys;
  try {
    keys = await fetchJwks(jwksUrl);
  } catch (_) {
    return null;
  }
  const jwk = keys.find((k) => k.kid === header.kid && k.kty === "RSA");
  if (!jwk) {
    jwksCache.delete(jwksUrl); // key rotation: refetch once
    try {
      keys = await fetchJwks(jwksUrl);
    } catch (_) {
      return null;
    }
  }
  const retryJwk = keys.find((k) => k.kid === header.kid && k.kty === "RSA");
  if (!retryJwk) return null;
  try {
    const key = await crypto.subtle.importKey(
      "jwk",
      { kty: "RSA", n: retryJwk.n, e: retryJwk.e, alg: "RS256", ext: true },
      { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
      false,
      ["verify"]
    );
    const valid = await crypto.subtle.verify(
      "RSASSA-PKCS1-v1_5",
      key,
      base64UrlDecode(parts[2]),
      new TextEncoder().encode(parts[0] + "." + parts[1])
    );
    return valid ? claims : null;
  } catch (_) {
    return null;
  }
}

async function hashPassword(password, saltBytes, iterations) {
  const material = await crypto.subtle.importKey(
    "raw", new TextEncoder().encode(password), "PBKDF2", false, ["deriveBits"]
  );
  const bits = await crypto.subtle.deriveBits(
    { name: "PBKDF2", hash: "SHA-256", salt: saltBytes, iterations },
    material,
    256
  );
  return base64UrlEncode(new Uint8Array(bits));
}

function timingSafeEqual(a, b) {
  if (typeof a !== "string" || typeof b !== "string" || a.length !== b.length) {
    return false;
  }
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

async function publicUser(env, userId) {
  const user = await env.DB
    .prepare("SELECT id, email, display_name, created_at FROM users WHERE id = ?")
    .bind(userId)
    .first();
  if (!user) return null;
  const { results: identities } = await env.DB
    .prepare("SELECT provider FROM user_identities WHERE user_id = ?")
    .bind(userId)
    .all();
  const providers = identities.map((r) => r.provider);
  const me = await env.DB
    .prepare("SELECT password_hash FROM users WHERE id = ?")
    .bind(userId)
    .first();
  if (me && me.password_hash && !providers.includes("email")) providers.push("email");
  return {
    id: user.id,
    email: user.email,
    displayName: user.display_name,
    providers,
    createdAt: new Date(user.created_at).toISOString(),
  };
}

async function createSession(env, userId, now) {
  const token = randomToken();
  await env.DB
    .prepare(
      `INSERT INTO sessions
         (token_hash, user_id, device_hash, created_at, expires_at, last_seen)
       VALUES (?, ?, NULL, ?, ?, ?)`
    )
    .bind(await sessionTokenHash(env, token), userId, now, now + SESSION_TTL_MS, now)
    .run();
  return token;
}

async function authSuccess(env, userId, now) {
  const token = await createSession(env, userId, now);
  return json({
    ok: true,
    token,
    expiresAt: new Date(now + SESSION_TTL_MS).toISOString(),
    user: await publicUser(env, userId),
  });
}

/** Resolve Authorization: Bearer <token> to a user id, or null. */
async function sessionUserId(request, env, now) {
  const header = request.headers.get("authorization") || "";
  const match = /^Bearer\s+(.+)$/i.exec(header.trim());
  if (!match) return null;
  await ensureAuthTables(env);
  const row = await env.DB
    .prepare("SELECT user_id, expires_at FROM sessions WHERE token_hash = ?")
    .bind(await sessionTokenHash(env, match[1].trim()))
    .first();
  if (!row || row.expires_at <= now) return null;
  return row.user_id;
}

async function findOrCreateProviderUser(env, provider, claims, displayName, now) {
  const existing = await env.DB
    .prepare("SELECT user_id FROM user_identities WHERE provider = ? AND subject = ?")
    .bind(provider, claims.sub)
    .first();
  if (existing) {
    if (displayName) {
      await env.DB
        .prepare(
          "UPDATE users SET display_name = COALESCE(display_name, ?), updated_at = ? WHERE id = ?"
        )
        .bind(displayName, now, existing.user_id)
        .run();
    }
    return existing.user_id;
  }
  const email =
    typeof claims.email === "string" && EMAIL_RE.test(claims.email)
      ? claims.email.toLowerCase()
      : null;
  // Same verified email as an existing account: attach this provider to it
  // instead of creating a duplicate account.
  if (email && claims.email_verified !== false && claims.email_verified !== "false") {
    const byEmail = await env.DB
      .prepare("SELECT id FROM users WHERE email = ?")
      .bind(email)
      .first();
    if (byEmail) {
      await env.DB
        .prepare(
          `INSERT OR IGNORE INTO user_identities
             (provider, subject, user_id, email, created_at) VALUES (?, ?, ?, ?, ?)`
        )
        .bind(provider, claims.sub, byEmail.id, email, now)
        .run();
      return byEmail.id;
    }
  }
  const userId = crypto.randomUUID();
  await env.DB
    .prepare(
      `INSERT INTO users (id, email, display_name, created_at, updated_at)
       VALUES (?, ?, ?, ?, ?)`
    )
    .bind(userId, email, displayName || null, now, now)
    .run();
  await env.DB
    .prepare(
      `INSERT INTO user_identities (provider, subject, user_id, email, created_at)
       VALUES (?, ?, ?, ?, ?)`
    )
    .bind(provider, claims.sub, userId, email, now)
    .run();
  return userId;
}

function cleanDisplayName(value) {
  if (typeof value !== "string") return null;
  const trimmed = value.trim().slice(0, 80);
  return trimmed || null;
}

async function readAuthBody(request) {
  const result = await readBody(request, AUTH_MAX_BODY_BYTES);
  if (result.tooLarge) return { response: error("payload_too_large", 413) };
  if (result.invalid || !result.body || typeof result.body !== "object") {
    return { response: error("invalid_json", 400) };
  }
  return { body: result.body };
}

async function handleAuthApple(request, env, now) {
  const { body, response } = await readAuthBody(request);
  if (response) return response;
  await ensureAuthTables(env);
  const claims = await verifyJwt(body.identityToken, {
    jwksUrl: env.APPLE_JWKS_URL || APPLE_JWKS_URL,
    issuers: [APPLE_ISSUER],
    audiences: [env.APPLE_AUDIENCE || APPLE_AUDIENCE],
    now,
  });
  if (!claims) return error("invalid_apple_token", 401);
  const userId = await findOrCreateProviderUser(
    env, "apple", claims, cleanDisplayName(body.displayName), now
  );
  return authSuccess(env, userId, now);
}

async function handleAuthGoogle(request, env, now) {
  const { body, response } = await readAuthBody(request);
  if (response) return response;
  const audiences = String(env.GOOGLE_CLIENT_IDS || "")
    .split(",").map((s) => s.trim()).filter(Boolean)
    .filter((s) => !s.startsWith("TODO"));
  if (audiences.length === 0) return error("google_not_configured", 503);
  await ensureAuthTables(env);
  const claims = await verifyJwt(body.idToken, {
    jwksUrl: env.GOOGLE_JWKS_URL || GOOGLE_JWKS_URL,
    issuers: GOOGLE_ISSUERS,
    audiences,
    now,
  });
  if (!claims) return error("invalid_google_token", 401);
  const userId = await findOrCreateProviderUser(
    env, "google", claims, cleanDisplayName(body.displayName || claims.name), now
  );
  return authSuccess(env, userId, now);
}

function validCredentials(body) {
  const email =
    typeof body.email === "string" ? body.email.trim().toLowerCase() : "";
  const password = typeof body.password === "string" ? body.password : "";
  if (!EMAIL_RE.test(email) || email.length > 254) return null;
  if (password.length < 8 || password.length > 200) return null;
  return { email, password };
}

async function handleEmailRegister(request, env, now) {
  const { body, response } = await readAuthBody(request);
  if (response) return response;
  const creds = validCredentials(body);
  if (!creds) return error("invalid_email_or_password", 400);
  await ensureAuthTables(env);
  const existing = await env.DB
    .prepare("SELECT id FROM users WHERE email = ?")
    .bind(creds.email)
    .first();
  if (existing) return error("email_already_registered", 409);
  const saltBytes = crypto.getRandomValues(new Uint8Array(16));
  const passwordHash = await hashPassword(creds.password, saltBytes, PBKDF2_ITERATIONS);
  const userId = crypto.randomUUID();
  await env.DB
    .prepare(
      `INSERT INTO users
         (id, email, display_name, password_hash, password_salt,
          password_iterations, created_at, updated_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?)`
    )
    .bind(
      userId, creds.email, cleanDisplayName(body.displayName),
      passwordHash, base64UrlEncode(saltBytes), PBKDF2_ITERATIONS, now, now
    )
    .run();
  return authSuccess(env, userId, now);
}

async function handleEmailLogin(request, env, now) {
  const { body, response } = await readAuthBody(request);
  if (response) return response;
  const creds = validCredentials(body);
  if (!creds) return error("invalid_credentials", 401);
  await ensureAuthTables(env);
  const user = await env.DB
    .prepare(
      `SELECT id, password_hash, password_salt, password_iterations
         FROM users WHERE email = ?`
    )
    .bind(creds.email)
    .first();
  // Always run PBKDF2 so unknown emails cost the same as wrong passwords.
  const saltBytes = user && user.password_salt
    ? base64UrlDecode(user.password_salt)
    : new Uint8Array(16);
  const iterations =
    user && user.password_iterations ? user.password_iterations : PBKDF2_ITERATIONS;
  const candidate = await hashPassword(creds.password, saltBytes, iterations);
  if (!user || !user.password_hash || !timingSafeEqual(candidate, user.password_hash)) {
    return error("invalid_credentials", 401);
  }
  return authSuccess(env, user.id, now);
}

// ------------------------------------------------------- password reset --
// Real flow, honest gate: codes are only issued when an email provider is
// configured (RESEND_API_KEY + RESET_FROM_EMAIL secrets). Without them the
// request endpoint reports deliveryConfigured:false and the app tells the
// user reset is unavailable — it never pretends a code was sent.
// Codes: 6 digits, stored only as salted SHA-256, 30-minute expiry,
// max 5 attempts, single use; a successful reset invalidates all sessions.
const RESET_TTL_MS = 30 * 60 * 1000;

function resetDeliveryConfigured(env) {
  return Boolean(env.RESEND_API_KEY && env.RESET_FROM_EMAIL);
}

async function handlePasswordResetRequest(request, env, now) {
  const { body, response } = await readAuthBody(request);
  if (response) return response;
  const email = typeof body.email === "string" ? body.email.trim().toLowerCase() : "";
  if (!EMAIL_RE.test(email) || email.length > 254) {
    return error("invalid_email_or_password", 400);
  }
  if (!resetDeliveryConfigured(env)) {
    return json({ ok: true, deliveryConfigured: false });
  }
  await ensureAuthTables(env);
  const user = await env.DB
    .prepare("SELECT id FROM users WHERE email = ? AND password_hash IS NOT NULL")
    .bind(email)
    .first();
  // Always the same response: no account enumeration.
  if (user) {
    const code = String(crypto.getRandomValues(new Uint32Array(1))[0] % 1000000).padStart(6, "0");
    const codeHash = await sha256Hex(salt(env) + ":reset:" + user.id + ":" + code);
    await env.DB
      .prepare(
        `INSERT INTO password_resets (user_id, code_hash, expires_at, attempts, created_at)
         VALUES (?, ?, ?, 0, ?)
         ON CONFLICT(user_id) DO UPDATE SET
           code_hash = excluded.code_hash, expires_at = excluded.expires_at,
           attempts = 0, created_at = excluded.created_at`
      )
      .bind(user.id, codeHash, now + RESET_TTL_MS, now)
      .run();
    try {
      await fetch("https://api.resend.com/emails", {
        method: "POST",
        headers: {
          authorization: "Bearer " + env.RESEND_API_KEY,
          "content-type": "application/json",
        },
        body: JSON.stringify({
          from: env.RESET_FROM_EMAIL,
          to: [email],
          subject: "Daily Light Bible password reset code",
          text: "Your Daily Light Bible password reset code is " + code +
            ". It expires in 30 minutes. If you did not request this, ignore this email.",
        }),
      });
    } catch (_) { /* response stays identical either way */ }
  }
  return json({ ok: true, deliveryConfigured: true });
}

async function handlePasswordResetConfirm(request, env, now) {
  const { body, response } = await readAuthBody(request);
  if (response) return response;
  const email = typeof body.email === "string" ? body.email.trim().toLowerCase() : "";
  const code = typeof body.code === "string" ? body.code.trim() : "";
  const password = typeof body.password === "string" ? body.password : "";
  if (!EMAIL_RE.test(email) || !/^\d{6}$/.test(code) ||
      password.length < 8 || password.length > 200) {
    return error("invalid_reset_code", 400);
  }
  await ensureAuthTables(env);
  const user = await env.DB
    .prepare("SELECT id FROM users WHERE email = ? AND password_hash IS NOT NULL")
    .bind(email)
    .first();
  if (!user) return error("invalid_reset_code", 400);
  const reset = await env.DB
    .prepare("SELECT code_hash, expires_at, attempts FROM password_resets WHERE user_id = ?")
    .bind(user.id)
    .first();
  if (!reset || reset.expires_at < now || reset.attempts >= 5) {
    return error("invalid_reset_code", 400);
  }
  const candidate = await sha256Hex(salt(env) + ":reset:" + user.id + ":" + code);
  if (!timingSafeEqual(candidate, reset.code_hash)) {
    await env.DB
      .prepare("UPDATE password_resets SET attempts = attempts + 1 WHERE user_id = ?")
      .bind(user.id)
      .run();
    return error("invalid_reset_code", 400);
  }
  const saltBytes = crypto.getRandomValues(new Uint8Array(16));
  const passwordHash = await hashPassword(password, saltBytes, PBKDF2_ITERATIONS);
  await env.DB
    .prepare(
      `UPDATE users SET password_hash = ?, password_salt = ?,
         password_iterations = ?, updated_at = ? WHERE id = ?`
    )
    .bind(passwordHash, base64UrlEncode(saltBytes), PBKDF2_ITERATIONS, now, user.id)
    .run();
  await env.DB.prepare("DELETE FROM password_resets WHERE user_id = ?").bind(user.id).run();
  await env.DB.prepare("DELETE FROM sessions WHERE user_id = ?").bind(user.id).run();
  return json({ ok: true });
}

async function handleAuthMe(request, env, now) {
  const userId = await sessionUserId(request, env, now);
  if (!userId) return error("unauthorized", 401);
  const user = await publicUser(env, userId);
  if (!user) return error("unauthorized", 401);
  return json({ ok: true, user });
}

async function handleAuthLogout(request, env, now) {
  const header = request.headers.get("authorization") || "";
  const match = /^Bearer\s+(.+)$/i.exec(header.trim());
  if (match) {
    await ensureAuthTables(env);
    await env.DB
      .prepare("DELETE FROM sessions WHERE token_hash = ?")
      .bind(await sessionTokenHash(env, match[1].trim()))
      .run();
  }
  return json({ ok: true });
}

/** Apple requires in-app account deletion. Removes the account, its
 *  sessions/identities, and its synced library data. */
async function handleDeleteAccount(request, env, now) {
  const userId = await sessionUserId(request, env, now);
  if (!userId) return error("unauthorized", 401);
  await env.DB.prepare("DELETE FROM password_resets WHERE user_id = ?").bind(userId).run();
  await env.DB.prepare("DELETE FROM sync_data WHERE user_id = ?").bind(userId).run();
  await env.DB.prepare("DELETE FROM sessions WHERE user_id = ?").bind(userId).run();
  await env.DB.prepare("DELETE FROM user_identities WHERE user_id = ?").bind(userId).run();
  await env.DB.prepare("DELETE FROM users WHERE id = ?").bind(userId).run();
  return json({ ok: true, deleted: true });
}



// ------------------------------------------------------------------ sync ---
// One JSON document per user (the app's library state). Last-write-wins
// on the client-supplied updatedAt (ms epoch): a stale write is rejected
// with the newer server copy so the client can adopt it instead of
// clobbering another device's changes.

async function handleSyncGet(request, env, now) {
  const userId = await sessionUserId(request, env, now);
  if (!userId) return error("unauthorized", 401);
  const row = await env.DB
    .prepare("SELECT data, updated_at FROM sync_data WHERE user_id = ?")
    .bind(userId)
    .first();
  if (!row) return json({ ok: true, data: null, updatedAt: 0 });
  let data = null;
  try { data = JSON.parse(row.data); } catch (_) {}
  return json({ ok: true, data, updatedAt: row.updated_at });
}

async function handleSyncPut(request, env, now) {
  const userId = await sessionUserId(request, env, now);
  if (!userId) return error("unauthorized", 401);
  const { body, invalid, tooLarge } = await readBody(request, SYNC_MAX_BODY_BYTES);
  if (tooLarge) return error("payload_too_large", 413);
  if (invalid || !body || typeof body !== "object" ||
      !body.data || typeof body.data !== "object" || Array.isArray(body.data) ||
      typeof body.updatedAt !== "number" || !Number.isFinite(body.updatedAt) ||
      body.updatedAt <= 0 || body.updatedAt > now + 86400000) {
    return error("invalid_sync_payload", 400);
  }
  const existing = await env.DB
    .prepare("SELECT data, updated_at FROM sync_data WHERE user_id = ?")
    .bind(userId)
    .first();
  if (existing && existing.updated_at > body.updatedAt) {
    let data = null;
    try { data = JSON.parse(existing.data); } catch (_) {}
    return json({ ok: true, conflict: true, data, updatedAt: existing.updated_at });
  }
  await env.DB
    .prepare(
      `INSERT INTO sync_data (user_id, data, updated_at) VALUES (?, ?, ?)
       ON CONFLICT(user_id) DO UPDATE SET
         data = excluded.data, updated_at = excluded.updated_at`
    )
    .bind(userId, JSON.stringify(body.data), Math.floor(body.updatedAt))
    .run();
  return json({ ok: true, conflict: false, updatedAt: Math.floor(body.updatedAt) });
}

// ----------------------------------------------------------------- entry ---

export async function handleRequest(request, env) {
  const now = nowMs(request, env);
  const url = new URL(request.url);
  const path = url.pathname.replace(/\/+$/, "") || "/";

  try {
    if (request.method === "GET" && path === "/health") {
      return json({ ok: true });
    }
    if (request.method === "GET" && path === "/auth/me") {
      return await handleAuthMe(request, env, now);
    }
    if (request.method === "GET" && path === "/sync") {
      return await handleSyncGet(request, env, now);
    }
    if (request.method === "PUT" && path === "/sync") {
      const ip = await ipHash(env, request);
      if (rateLimited("sync:" + ip, now, SYNC_RATE_LIMIT_PER_MINUTE)) {
        return error("rate_limited", 429);
      }
      return await handleSyncPut(request, env, now);
    }
    if (request.method === "DELETE" && path === "/auth/me") {
      const ip = await ipHash(env, request);
      if (rateLimited("auth:" + ip, now, AUTH_RATE_LIMIT_PER_MINUTE)) {
        return error("rate_limited", 429);
      }
      return await handleDeleteAccount(request, env, now);
    }
    if (request.method === "POST" && path.startsWith("/auth/")) {
      const ip = await ipHash(env, request);
      if (rateLimited("auth:" + ip, now, AUTH_RATE_LIMIT_PER_MINUTE)) {
        return error("rate_limited", 429);
      }
      if (path === "/auth/apple") return await handleAuthApple(request, env, now);
      if (path === "/auth/google") return await handleAuthGoogle(request, env, now);
      if (path === "/auth/email/register") return await handleEmailRegister(request, env, now);
      if (path === "/auth/email/login") return await handleEmailLogin(request, env, now);
      if (path === "/auth/email/reset/request") return await handlePasswordResetRequest(request, env, now);
      if (path === "/auth/email/reset/confirm") return await handlePasswordResetConfirm(request, env, now);
      if (path === "/auth/logout") return await handleAuthLogout(request, env, now);
      if (path === "/auth/delete") return await handleDeleteAccount(request, env, now);
      return error("not_found", 404);
    }
    if (request.method === "OPTIONS") return new Response(null, { status: 204 });
    return error("not_found", 404);
  } catch (err) {
    console.error("worker error", err && err.stack ? err.stack : err);
    return error("internal", 500);
  }
}

export default {
  fetch(request, env) {
    return handleRequest(request, env);
  },
  async scheduled(_event, env) {
    const now = Date.now();
    try {
      await ensureAuthTables(env);
      await env.DB
        .prepare("DELETE FROM sessions WHERE expires_at < ?")
        .bind(now)
        .run();
    } catch (_) {}
  },
};
