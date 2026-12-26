# Setup

## Requirements (verified 2026-12-17)
- Flutter 3.50.2 / Dart 3.14.2
- Node.js 26.12 / npm 11.20
- JDK 17 (Android builds), Xcode on macOS (iOS builds)

> **Windows:** keep the repo in a short path (e.g. `C:\dev\nutrimate-ai`).
> Deep paths exceed the 260-char limit and break Flutter native-asset hooks and Gradle.

## Backend
```powershell
cd backend
Copy-Item .env.example .env   # then set MONGODB_URI
npm install
npm run start:dev             # http://localhost:3000/api/v1/health
npm test; npm run test:e2e
```

## Mobile
```powershell
cd mobile
Copy-Item env/example.json env/dev.json   # fill values; dev.json is git-ignored
flutter pub get
flutter run --dart-define-from-file=env/dev.json
flutter test
```
Android emulator reaches the host via `10.0.2.2`; iOS simulator uses `localhost`.

## Supabase dashboard (one-time)
1. **Authentication → URL Configuration → Redirect URLs**: add `com.nutrimate.nutrimate://login-callback`
   (used by email confirmation and password reset deep links; registered in `AndroidManifest.xml` and `Info.plist`).
2. **Authentication → Providers → Email**: keep enabled. "Confirm email" on is recommended.
3. Free-tier Supabase email sending is rate-limited (a few per hour). Configure custom SMTP before real use.

## Environment variables
| Var | Where | Required | Notes |
|---|---|---|---|
| `MONGODB_URI` | backend | yes | Atlas connection string |
| `PORT` | backend | no | default 3000 |
| `CORS_ORIGINS` | backend | no | browser origins only |
| `THROTTLE_TTL_MS`, `THROTTLE_LIMIT` | backend | no | rate limit |
| `TRUST_PROXY_HOPS` | backend | no | proxies before the server, default 3 (Render); wrong values break the per-visitor rate limit |
| `SUPABASE_URL` | backend | yes | https; JWT issuer / JWKS source |
| `SUPABASE_SECRET_KEY` | backend | for plans | `sb_secret_…`, server only; private Storage bucket |
| `SUPABASE_STORAGE_BUCKET` | backend | no | default `nutrimate-files` (folders `plans/`, `body-reports/`); created private on boot |
| `ANTHROPIC_API_KEY` | backend | for plans | server only; reads uploaded plans (~$0.10–0.15 per plan) |
| `AI_DAILY_BUDGET_USD` | backend | no | default 3; highest AI spend per UTC day for all users together, 0 turns the AI off |
| `PLAN_MAX_UPLOAD_MB` | backend | no | default 10 (images are always ≤5 MB) |
| `API_BASE_URL` | mobile | no | backend base URL |
| `SUPABASE_URL`, `SUPABASE_ANON_KEY` | mobile | yes | publishable key only (`sb_publishable_…`) |

Server-only secrets (Supabase secret key, AI provider key) must never be placed in `mobile/`.
