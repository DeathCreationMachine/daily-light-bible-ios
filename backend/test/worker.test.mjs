// Local tests for the worker. No Cloudflare account needed: the D1 binding
// is shimmed over node:sqlite running the real migrations/schema.sql, and
// time is injected through the ALLOW_TEST_CLOCK-gated x-test-now header.
// Run from backend/:  npm test
import { test } from "node:test";
import assert from "node:assert/strict";
import { DatabaseSync } from "node:sqlite";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { handleRequest } from "../src/index.js";
import { generateKeyPairSync, createSign } from "node:crypto";

const here = dirname(fileURLToPath(import.meta.url));
const SCHEMA = readFileSync(join(here, "..", "migrations", "schema.sql"), "utf8");

/** Minimal D1-shaped shim: prepare().bind().first()/all()/run(). */
class D1Shim {
  constructor() {
    this.db = new DatabaseSync(":memory:");
    this.db.exec(SCHEMA);
  }
  prepare(sql) {
    const stmt = this.db.prepare(sql);
    const wrap = (args) => ({
      first: async () => stmt.get(...args) ?? null,
      all: async () => ({ results: stmt.all(...args) }),
      run: async () => {
        const info = stmt.run(...args);
        return { success: true, meta: { changes: Number(info.changes) } };
      },
    });
    return { ...wrap([]), bind: (...args) => wrap(args) };
  }
}

const T0 = Date.parse("2026-12-20T12:00:00Z");

function makeEnv() {
  return {
    DB: new D1Shim(),
    SESSION_SALT: "test-salt",
    ALLOW_TEST_CLOCK: "1",
    GOOGLE_CLIENT_IDS: "test-ios-client,test-web-client",
  };
}

async function call(env, method, path, { body, now = T0, ip = "203.0.113.1", token } = {}) {
  const req = new Request("https://api.test" + path, {
    method,
    headers: {
      "content-type": "application/json",
      "x-test-now": String(now),
      "cf-connecting-ip": ip,
      ...(token ? { authorization: "Bearer " + token } : {}),
    },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const res = await handleRequest(req, env);
  return { status: res.status, json: await res.json() };
}

function makeJwtSigner(kid) {
  const { publicKey, privateKey } = generateKeyPairSync("rsa", { modulusLength: 2048 });
  const jwk = publicKey.export({ format: "jwk" });
  jwk.kid = kid;
  jwk.alg = "RS256";
  jwk.use = "sig";
  const b64 = (obj) => Buffer.from(JSON.stringify(obj)).toString("base64url");
  return {
    jwk,
    sign(claims) {
      const input = b64({ alg: "RS256", kid, typ: "JWT" }) + "." + b64(claims);
      const signature = createSign("RSA-SHA256").update(input).sign(privateKey);
      return input + "." + signature.toString("base64url");
    },
  };
}

function stubJwks(map) {
  const original = globalThis.fetch;
  globalThis.fetch = async (url) => {
    const keys = map[String(url)];
    if (!keys) throw new Error("unexpected fetch " + url);
    return new Response(JSON.stringify({ keys }), {
      headers: { "content-type": "application/json" },
    });
  };
  return () => { globalThis.fetch = original; };
}

test("health + unknown route", async () => {
  const env = makeEnv();
  const health = await call(env, "GET", "/health");
  assert.equal(health.status, 200);
  assert.equal(health.json.ok, true);
  const missing = await call(env, "GET", "/nope");
  assert.equal(missing.status, 404);
});

test("email account: register, login, me, logout", async () => {
  const env = makeEnv();
  const ip = "198.51.100.90";

  let r = await call(env, "POST", "/auth/email/register", {
    body: { email: "Reader@Example.com", password: "correct horse" }, ip,
  });
  assert.equal(r.status, 200);
  assert.ok(r.json.token.length >= 32);
  assert.equal(r.json.user.email, "reader@example.com");
  assert.deepEqual(r.json.user.providers, ["email"]);
  const token = r.json.token;

  // Password stored only as PBKDF2 hash + salt; session only as hash.
  const userRow = env.DB.db.prepare("SELECT * FROM users").get();
  assert.ok(!JSON.stringify(userRow).includes("correct horse"));
  assert.ok(userRow.password_salt && userRow.password_iterations >= 100000);
  const sessionRow = env.DB.db.prepare("SELECT * FROM sessions").get();
  assert.match(sessionRow.token_hash, /^[0-9a-f]{64}$/);
  assert.notEqual(sessionRow.token_hash, token);

  r = await call(env, "POST", "/auth/email/register", {
    body: { email: "reader@example.com", password: "another password" }, ip,
  });
  assert.equal(r.status, 409);
  r = await call(env, "POST", "/auth/email/register", {
    body: { email: "new@example.com", password: "short" }, ip,
  });
  assert.equal(r.status, 400);
  r = await call(env, "POST", "/auth/email/login", {
    body: { email: "reader@example.com", password: "wrong password" }, ip,
  });
  assert.equal(r.status, 401);
  r = await call(env, "POST", "/auth/email/login", {
    body: { email: "nobody@example.com", password: "whatever123" }, ip,
  });
  assert.equal(r.status, 401);
  r = await call(env, "POST", "/auth/email/login", {
    body: { email: "reader@example.com", password: "correct horse" }, ip,
  });
  assert.equal(r.status, 200);

  r = await call(env, "GET", "/auth/me", { token, ip });
  assert.equal(r.status, 200);
  assert.equal(r.json.user.email, "reader@example.com");
  r = await call(env, "GET", "/auth/me", { ip });
  assert.equal(r.status, 401);

  r = await call(env, "POST", "/auth/logout", { body: {}, token, ip });
  assert.equal(r.status, 200);
  r = await call(env, "GET", "/auth/me", { token, ip });
  assert.equal(r.status, 401);
});

test("apple + google sign-in verify JWTs, reject bad audience/expiry", async () => {
  const env = makeEnv();
  const apple = makeJwtSigner("apple-test-kid");
  const google = makeJwtSigner("google-test-kid");
  const restore = stubJwks({
    "https://appleid.apple.com/auth/keys": [apple.jwk],
    "https://www.googleapis.com/oauth2/v3/certs": [google.jwk],
  });
  const ip = "198.51.100.91";
  const exp = Math.floor(T0 / 1000) + 600;
  try {
    const appleToken = apple.sign({
      iss: "https://appleid.apple.com",
      aud: "com.abdulrahman.dailylightbible",
      sub: "apple-subject-1",
      email: "relay@privaterelay.appleid.com",
      email_verified: "true",
      exp,
    });
    let r = await call(env, "POST", "/auth/apple", {
      body: { identityToken: appleToken, displayName: "Abdul" }, ip,
    });
    assert.equal(r.status, 200);
    assert.deepEqual(r.json.user.providers, ["apple"]);
    assert.equal(r.json.user.displayName, "Abdul");
    const appleUserId = r.json.user.id;

    r = await call(env, "POST", "/auth/apple", {
      body: { identityToken: appleToken }, ip,
    });
    assert.equal(r.json.user.id, appleUserId, "same account on re-sign-in");

    const badAud = apple.sign({
      iss: "https://appleid.apple.com", aud: "com.other.app",
      sub: "apple-subject-1", exp,
    });
    r = await call(env, "POST", "/auth/apple", { body: { identityToken: badAud }, ip });
    assert.equal(r.status, 401);

    const expired = apple.sign({
      iss: "https://appleid.apple.com",
      aud: "com.abdulrahman.dailylightbible", sub: "x", exp: exp - 7200,
    });
    r = await call(env, "POST", "/auth/apple", { body: { identityToken: expired }, ip });
    assert.equal(r.status, 401);

    const googleToken = google.sign({
      iss: "https://accounts.google.com",
      aud: "test-ios-client",
      sub: "google-subject-1",
      email: "reader@gmail.com",
      email_verified: true,
      name: "Reader One",
      exp,
    });
    r = await call(env, "POST", "/auth/google", {
      body: { idToken: googleToken }, ip,
    });
    assert.equal(r.status, 200);
    assert.deepEqual(r.json.user.providers, ["google"]);
    assert.equal(r.json.user.displayName, "Reader One");
  } finally {
    restore();
  }
});

test("google returns 503 until client IDs are configured", async () => {
  const env = makeEnv();
  env.GOOGLE_CLIENT_IDS = "TODO_FILL";
  const r = await call(env, "POST", "/auth/google", {
    body: { idToken: "x.y.z" }, ip: "198.51.100.92",
  });
  assert.equal(r.status, 503);
  assert.equal(r.json.error, "google_not_configured");
});

test("sync: auth required, put/get, last-write-wins conflict, validation", async () => {
  const env = makeEnv();
  const ip = "198.51.100.93";
  let r = await call(env, "GET", "/sync", { ip });
  assert.equal(r.status, 401);
  r = await call(env, "PUT", "/sync", { body: { data: {}, updatedAt: T0 }, ip });
  assert.equal(r.status, 401);

  r = await call(env, "POST", "/auth/email/register", {
    body: { email: "sync@example.com", password: "sync password" }, ip,
  });
  const token = r.json.token;

  r = await call(env, "GET", "/sync", { token, ip });
  assert.equal(r.status, 200);
  assert.equal(r.json.data, null);
  assert.equal(r.json.updatedAt, 0);

  const data = { bookmarks: ["PSA.23.1"], journal: [{ title: "Thanks" }] };
  r = await call(env, "PUT", "/sync", { body: { data, updatedAt: T0 }, token, ip });
  assert.equal(r.status, 200);
  assert.equal(r.json.conflict, false);

  r = await call(env, "GET", "/sync", { token, ip });
  assert.deepEqual(r.json.data, data);
  assert.equal(r.json.updatedAt, T0);

  // Stale write loses and receives the newer server copy.
  r = await call(env, "PUT", "/sync", {
    body: { data: { bookmarks: [] }, updatedAt: T0 - 1000 }, token, ip,
  });
  assert.equal(r.status, 200);
  assert.equal(r.json.conflict, true);
  assert.deepEqual(r.json.data, data);
  assert.equal(r.json.updatedAt, T0);

  // Newer write wins.
  const data2 = { bookmarks: ["PSA.23.1", "JHN.1.5"] };
  r = await call(env, "PUT", "/sync", {
    body: { data: data2, updatedAt: T0 + 1000 }, token, now: T0 + 1000, ip,
  });
  assert.equal(r.json.conflict, false);
  r = await call(env, "GET", "/sync", { token, ip });
  assert.deepEqual(r.json.data, data2);

  // Validation: non-object data, missing/future updatedAt, oversized.
  r = await call(env, "PUT", "/sync", { body: { data: [1], updatedAt: T0 }, token, ip });
  assert.equal(r.status, 400);
  r = await call(env, "PUT", "/sync", { body: { data: {} }, token, ip });
  assert.equal(r.status, 400);
  r = await call(env, "PUT", "/sync", {
    body: { data: {}, updatedAt: T0 + 2 * 86400000 }, token, ip,
  });
  assert.equal(r.status, 400);
  r = await call(env, "PUT", "/sync", {
    body: { data: { blob: "x".repeat(600 * 1024) }, updatedAt: T0 + 2000 },
    token, now: T0 + 2000, ip,
  });
  assert.equal(r.status, 413);
});

test("sync is per-user; delete account removes sync data", async () => {
  const env = makeEnv();
  const ip = "198.51.100.94";
  let r = await call(env, "POST", "/auth/email/register", {
    body: { email: "a@example.com", password: "password aaa" }, ip,
  });
  const tokenA = r.json.token;
  r = await call(env, "POST", "/auth/email/register", {
    body: { email: "b@example.com", password: "password bbb" }, ip,
  });
  const tokenB = r.json.token;

  await call(env, "PUT", "/sync", {
    body: { data: { notes: ["mine"] }, updatedAt: T0 }, token: tokenA, ip,
  });
  r = await call(env, "GET", "/sync", { token: tokenB, ip });
  assert.equal(r.json.data, null, "other user sees no data");

  r = await call(env, "DELETE", "/auth/me", { token: tokenA, ip });
  assert.equal(r.status, 200);
  assert.equal(r.json.deleted, true);
  r = await call(env, "GET", "/auth/me", { token: tokenA, ip });
  assert.equal(r.status, 401);
  assert.equal(env.DB.db.prepare("SELECT COUNT(*) AS n FROM sync_data").get().n, 0);
  assert.equal(env.DB.db.prepare("SELECT COUNT(*) AS n FROM users").get().n, 1);

  // Email free to register again after deletion.
  r = await call(env, "POST", "/auth/email/register", {
    body: { email: "a@example.com", password: "password aaa" }, ip,
  });
  assert.equal(r.status, 200);
});

test("auth endpoints are rate limited", async () => {
  const env = makeEnv();
  const ip = "198.51.100.95";
  let last;
  for (let i = 0; i < 16; i++) {
    last = await call(env, "POST", "/auth/email/login", {
      body: { email: "x@example.com", password: "whatever123" }, ip,
    });
  }
  assert.equal(last.status, 429);
  assert.equal(last.json.error, "rate_limited");
});

test("password reset: honest gate, code flow, session invalidation", async () => {
  const env = makeEnv();
  const ip = "198.51.100.92";
  let r = await call(env, "POST", "/auth/email/register", {
    body: { email: "reset@example.com", password: "old password" }, ip,
  });
  assert.equal(r.status, 200);
  const oldToken = r.json.token;

  // No email provider configured: honest deliveryConfigured=false, no code row.
  r = await call(env, "POST", "/auth/email/reset/request", {
    body: { email: "reset@example.com" }, ip,
  });
  assert.equal(r.status, 200);
  assert.equal(r.json.deliveryConfigured, false);
  assert.equal(env.DB.db.prepare("SELECT COUNT(*) AS n FROM password_resets").get().n, 0);

  // Provider configured: capture the emailed code via fetch stub.
  env.RESEND_API_KEY = "test-key";
  env.RESET_FROM_EMAIL = "Daily Light <reset@example.com>";
  let emailed = "";
  const originalFetch = globalThis.fetch;
  globalThis.fetch = async (url, opts) => {
    assert.equal(String(url), "https://api.resend.com/emails");
    emailed = JSON.parse(opts.body).text;
    return new Response("{}", { status: 200 });
  };
  try {
    r = await call(env, "POST", "/auth/email/reset/request", {
      body: { email: "reset@example.com" }, ip,
    });
    assert.equal(r.json.deliveryConfigured, true);
    // Unknown email: identical response, no enumeration.
    const r2 = await call(env, "POST", "/auth/email/reset/request", {
      body: { email: "nobody@example.com" }, ip,
    });
    assert.deepEqual(r2.json, r.json);
  } finally {
    globalThis.fetch = originalFetch;
  }
  const code = emailed.match(/\b(\d{6})\b/)[1];
  const row = env.DB.db.prepare("SELECT * FROM password_resets").get();
  assert.ok(!JSON.stringify(row).includes(code), "code stored only as hash");

  r = await call(env, "POST", "/auth/email/reset/confirm", {
    body: { email: "reset@example.com", code: "000000" === code ? "111111" : "000000", password: "new password" }, ip,
  });
  assert.equal(r.status, 400);
  r = await call(env, "POST", "/auth/email/reset/confirm", {
    body: { email: "reset@example.com", code, password: "new password" }, ip,
  });
  assert.equal(r.status, 200);
  // Old session invalidated, old password dead, new password works, code single-use.
  r = await call(env, "GET", "/auth/me", { token: oldToken, ip });
  assert.equal(r.status, 401);
  r = await call(env, "POST", "/auth/email/login", {
    body: { email: "reset@example.com", password: "old password" }, ip,
  });
  assert.equal(r.status, 401);
  r = await call(env, "POST", "/auth/email/login", {
    body: { email: "reset@example.com", password: "new password" }, ip,
  });
  assert.equal(r.status, 200);
  r = await call(env, "POST", "/auth/email/reset/confirm", {
    body: { email: "reset@example.com", code, password: "third password" }, ip,
  });
  assert.equal(r.status, 400);
});
