# Daily Light Bible backend

Cloudflare Worker + D1: optional accounts (Sign in with Apple, Google,
email + password) and cloud sync of the user's library. The app is fully
usable as a guest; signing in only turns on sync. No ads, no tracking,
no analytics.

Live URL (after deploy): `https://daily-light-api.abdulrahman-apps.workers.dev`

## Endpoints

| Method | Path | Auth | Purpose |
|---|---|---|---|
| GET | `/health` | – | Liveness |
| POST | `/auth/apple` | – | `{identityToken, displayName?}` — Apple token verified server-side against Apple JWKS, audience = bundle id |
| POST | `/auth/google` | – | `{idToken, displayName?}` — Google token verified against Google JWKS, audience in `GOOGLE_CLIENT_IDS` |
| POST | `/auth/email/register` | – | `{email, password}` (≥8 chars, PBKDF2) |
| POST | `/auth/email/login` | – | `{email, password}` |
| GET | `/auth/me` | Bearer | Current user |
| POST | `/auth/logout` | Bearer | Invalidate session |
| DELETE | `/auth/me` (or POST `/auth/delete`) | Bearer | Delete account + synced data |
| GET | `/sync` | Bearer | `{data, updatedAt}` or `{data: null, updatedAt: 0}` |
| PUT | `/sync` | Bearer | `{data, updatedAt}` last-write-wins; stale write returns `{conflict: true, data, updatedAt}` with the newer copy. 512 KB cap |

Sessions are random bearer tokens (90-day expiry); only salted SHA-256
hashes are stored. Same verified email across providers merges into one
account. Auth endpoints are rate-limited (15/min/IP); sync 60/min/IP.

Password reset: `POST /auth/email/reset/request` + `/confirm` (6-digit code,
hashed, 30-min expiry, 5 attempts, sessions invalidated). Codes are only
issued when `RESEND_API_KEY` + `RESET_FROM_EMAIL` secrets are set; otherwise
the endpoint returns `deliveryConfigured:false` and the app says so honestly.
Known gap: no email verification yet.

## Deploy (parent)

```sh
cd backend
npx wrangler d1 create daily-light
# paste the printed database_id into wrangler.toml (REPLACE_WITH_D1_DATABASE_ID)
npx wrangler secret put SESSION_SALT   # any long random string
npx wrangler d1 execute daily-light --remote --file=migrations/schema.sql
npx wrangler deploy
curl https://daily-light-api.abdulrahman-apps.workers.dev/health
```

Tables are also created lazily by the worker, so deploying code before
the migration is safe.

## Tests

```sh
npm test   # node --test, D1 shimmed over node:sqlite, no account needed
```
