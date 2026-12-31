-- Daily Light Bible — accounts + cloud sync schema.
-- Apply remote: npx wrangler d1 execute daily-light --remote --file=migrations/schema.sql
-- The worker also creates these lazily (CREATE TABLE IF NOT EXISTS), so
-- deploying code before this migration is safe; run it anyway for clarity.
--
-- Privacy: passwords are PBKDF2-HMAC-SHA256 hashes with per-user salts.
-- Session tokens are stored only as salted SHA-256 hashes.

CREATE TABLE IF NOT EXISTS users (
  id                  TEXT PRIMARY KEY,
  email               TEXT,
  display_name        TEXT,
  password_hash       TEXT,    -- email accounts only
  password_salt       TEXT,
  password_iterations INTEGER,
  created_at          INTEGER NOT NULL,
  updated_at          INTEGER NOT NULL
);
CREATE UNIQUE INDEX IF NOT EXISTS idx_users_email
  ON users (email) WHERE email IS NOT NULL;

CREATE TABLE IF NOT EXISTS user_identities (
  provider   TEXT NOT NULL,    -- 'apple' | 'google'
  subject    TEXT NOT NULL,    -- provider's stable user id (sub claim)
  user_id    TEXT NOT NULL,
  email      TEXT,
  created_at INTEGER NOT NULL,
  PRIMARY KEY (provider, subject)
);
CREATE INDEX IF NOT EXISTS idx_identities_user ON user_identities (user_id);

CREATE TABLE IF NOT EXISTS sessions (
  token_hash  TEXT PRIMARY KEY, -- salted SHA-256 of the bearer token
  user_id     TEXT NOT NULL,
  device_hash TEXT,
  created_at  INTEGER NOT NULL,
  expires_at  INTEGER NOT NULL,
  last_seen   INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_sessions_user ON sessions (user_id);

CREATE TABLE IF NOT EXISTS password_resets (
  user_id    TEXT PRIMARY KEY,
  code_hash  TEXT NOT NULL,    -- salted SHA-256 of the 6-digit code
  expires_at INTEGER NOT NULL,
  attempts   INTEGER NOT NULL DEFAULT 0,
  created_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS sync_data (
  user_id    TEXT PRIMARY KEY,
  data       TEXT NOT NULL,    -- JSON document: the user's library state
  updated_at INTEGER NOT NULL  -- client ms epoch, last-write-wins
);
