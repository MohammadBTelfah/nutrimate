# Deployment

Three parts are published separately: the API on Render, the Android app on GitHub Releases, and the website on Vercel. Deploy them in this order, because each one needs the address of the one before it.

Never put a secret in git. `.env`, `mobile/env/*.json`, `key.properties` and signing keys are ignored; only `.env.example` files are committed.

## 1. API on Render (free plan)

**Before you start:** a MongoDB Atlas cluster, a Supabase project (see [setup.md](setup.md)) and an Anthropic API key.

1. In Render, choose **New → Blueprint** and pick this repository. [`render.yaml`](../render.yaml) holds the settings. For a service made by hand, use the same values:

   | Setting | Value |
   |---|---|
   | Root directory | `backend` |
   | Build command | `npm ci --include=dev && npm run build` |
   | Start command | `node dist/main.js` |
   | Health check path | `/api/v1/health` |

2. Enter the secrets in Render: `MONGODB_URI`, `SUPABASE_URL`, `SUPABASE_SECRET_KEY`, `ANTHROPIC_API_KEY`. The [variables table](setup.md#environment-variables) explains each one.
3. In Atlas, open **Network Access**. The free Render plan has no fixed address, so `0.0.0.0/0` is needed. Protect the database with a strong password and a user limited to `readWrite` on this database.
4. Check `https://<service>.onrender.com/api/v1/health`.

**Good to know**
- The free service sleeps after 15 minutes without requests. Waking took 28 seconds when measured, so the app waits up to 90 seconds for a reply.
- `TRUST_PROXY_HOPS` must match the number of proxies in front of the server, or the rate limit counts the wrong address. On Render, 3 was measured to give one steady counter per address that forged `X-Forwarded-For` headers can't change. Measure again after moving hosts: call `/api/v1/health` repeatedly, with and without a forged header, and check that `x-ratelimit-remaining` drops by one each time.
- The build uses SWC because `tsc` needs more memory than the free plan has. `npm run typecheck` runs in GitHub Actions instead.
- A push to `main` that changes `backend/` deploys again.

## 2. Android app

1. Create `mobile/env/prod.json` from `mobile/env/example.json`, with `API_BASE_URL` set to `https://<service>.onrender.com/api/v1`. It is git-ignored.
2. Build:

   ```bash
   cd mobile
   flutter build apk --release --dart-define-from-file=env/prod.json
   ```

3. Attach the APK to a GitHub release. The newest one is then always at:
   `https://github.com/<account>/<repository>/releases/latest/download/<file>.apk`

### Signing key

Release builds use the key described by `~/nutrimate-signing/key.properties` (`storeFile`, `storePassword`, `keyAlias`, `keyPassword`), outside the project. Set `NUTRIMATE_KEY_PROPERTIES` to use another path. Without that file the build falls back to the debug key, which is fine for trying the app but must not be published.

Back up the whole folder somewhere private. Installed apps only accept updates signed with the same key, so losing it means everyone has to uninstall and install again.

Check the signature before publishing: `apksigner verify --print-certs <file>.apk` should show `CN=NutriMate`.

If the build stops in `lintVitalAnalyzeRelease` with `NoSuchMethodError`, run it with Java 21 or newer, for example the one inside Android Studio:

```bash
GRADLE_OPTS='-Dorg.gradle.java.home="C:/Program Files/Android/Android Studio/jbr"' flutter build apk --release --dart-define-from-file=env/prod.json
```

The link works for everyone only if the repository is public.

## 3. Website on Vercel

1. Import this repository and set **Root Directory** to `website`. Vercel detects Next.js.
2. Add the variables from [`website/.env.example`](../website/.env.example):

   | Variable | Value |
   |---|---|
   | `APK_URL` | The release link above. Empty hides the download buttons |
   | `GITHUB_URL` | The repository. Empty hides the link |
   | `SITE_URL` | The site's own `https://` address, for link previews and the sitemap |

3. Deploy, then check `/`, `/en`, and that both buttons work. Redeploy after changing a variable.

### Updating the app screens on the website

The screens are drawn from the app's own code with demo data. From `mobile/`:

```bash
SITE_LANG=ar SITE_FONTS=<fonts> MATERIAL_FONTS=<fonts> flutter test tool/site_screens_test.dart --update-goldens
```

- `SITE_FONTS`: a folder with the "full" builds of Noto Naskh Arabic UI, named `full-Regular.ttf`, `full-Medium.ttf` and `full-Bold.ttf`.
- `MATERIAL_FONTS`: `bin/cache/artifacts/material_fonts` inside the Flutter SDK.

Run it again with `SITE_LANG=en`. The PNGs land in `website/.shots`; save them as 600 px wide WebP files in `website/public/screens`. The link-preview images come from `node scripts/og.mjs` in `website/` while the site is running.
