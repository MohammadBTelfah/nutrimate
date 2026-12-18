# Performance & security audit (2026-12-18)

The app is a native Flutter app with a NestJS API, MongoDB Atlas and Supabase (auth and private file storage). Web-only techniques (SSR, browser caching, code splitting, third-party scripts) don't apply to a native app, so they're marked N/A rather than forced in.

Status: ✅ in place · 🔧 improved in this pass · ⚠️ worth doing later · ➖ not applicable / not worth it now.

| # | Criterion | Status | Finding | Priority / impact |
|---|---|---|---|---|
| 1 | Skeleton loading | ⚠️ | Screens use spinners (18 places); home keeps the last cached day offline. | Low: perceived speed only, would change the look. |
| 2 | WebP / AVIF | ✅ | Photos are resized to ≤2400 px at quality 85 before upload. Thumbnails were decoded at full size. | 🔧 thumbnails now decode at 720 px (less memory and jank on slow phones). |
| 3 | Duplicate API calls | ✅ | Riverpod providers cache per screen; refresh is explicit (`invalidate`). | — |
| 4 | Debounce | ✅ | Food search waits 350 ms after typing. | — |
| 5 | Pagination | ✅ | Every list is bounded server-side (plans 100, photos 300, foods search limit, fasts 30). Data per user stays small. | — |
| 6 | CDN | ➖ | No public static assets; files are private and served by short-lived signed URLs. | — |
| 7 | Background job queue | ✅/⚠️ | Plan extraction runs in the background with stale-job recovery. In-process, fine for one instance. | Later: a queue (BullMQ) only when running several instances. |
| 8 | N+1 queries | ✅ | No queries in loops; dashboard queries run in parallel. | — |
| 9 | Brotli / Gzip | 🔧 | API sent JSON uncompressed. A plan response: 14.4 KB → 2.1 KB gzip (−85%). | High on weak networks. |
| 10 | Redis caching | ➖ | One instance, per-user data, small reads. An in-process cache covers the hot path (see 19). | Later, with several instances. |
| 11 | Unused dependencies | 🔧 | 7 unused Flutter packages (incl. a native plugin). Removed: 191 → 159 resolved packages. | Medium: smaller app, faster builds. |
| 12 | API timeouts | ✅ | App: 15 s connect / 30 s receive (longer only for AI calls). Server: Mongo 10 s, AI 240 s with 2 retries. | — |
| 13 | AI streaming | ⚠️ | Long AI jobs stream server-side; chat replies arrive whole. | Medium: perceived latency in chat only. |
| 14 | Optimistic UI | ✅ | Offline meal and water logs show at once and sync later. | — |
| 15 | Lazy loading | ✅ | Lists build lazily; providers load per screen. | — |
| 16 | Parallel requests | ✅ | `Promise.all` in dashboard, adherence, AI context building. | — |
| 17 | Database indexes | ✅ | Every query has a matching compound index (`user` + date/createdAt); unique partial indexes for active plan and open fast. | — |
| 18 | OpenTelemetry | ⚠️ | No tracing. | Later, at deployment. |
| 19 | Server / DB proximity | 🔧/⚠️ | One DB round trip from here is ~215 ms, and every request did an extra write just to look up the user. That lookup is now cached (10 min, bounded): one round trip less per request. | High. Deploy the API in the same region as the Atlas cluster. |
| 20 | SSR / static generation | ➖ | Native app. | — |
| 21 | Third-party scripts | ➖ | Native app; no analytics/ads SDKs. | — |
| 22 | Code splitting | ➖ | Not meaningful for a mobile binary. | — |
| 23 | Virtualization | ✅ | The plans list builds lazily; other lists are short and bounded server-side. | — |
| 24 | Required columns only | 🔧 | Plans list loaded every meal of every plan. Now loads only what the list shows: 12.8 KB → 0.55 KB per plan. | Medium; grows with plan history. |
| 25 | Connection pooling | ✅ | Mongoose pool (default 100), one connection per process. | — |
| 26 | Unnecessary re-renders | ✅ | Riverpod rebuilds only the widgets that watch a provider. Not profiled frame by frame; no obvious hot spots in the code. | — |
| 27 | Browser caching | ➖ | Native app; offline cache in the app instead. | — |
| 28 | Load balancing | ➖ | One instance for now. Rate limits and the user cache are per process; move them to a shared store when scaling out. | Later. |
| 29 | Font optimization | ✅ | System font; PDF fonts are downloaded once and cached. | — |
| 30 | Real user monitoring | ⚠️ | None. | Later, at release (e.g. crash and performance reporting). |
| 31 | Performance testing | 🔧 | Added a DB/payload benchmark (numbers below); load testing belongs with deployment. | — |

## Security (32)

| Check | Result |
|---|---|
| Rate limiting | ✅ Global limit on every route, plus tighter limits on 13 expensive routes (uploads, AI). Daily AI quotas per user. |
| Injection (SQL/NoSQL) | ✅ MongoDB via Mongoose only, no raw query strings. DTO validation with whitelist and `forbidNonWhitelisted` drops unknown fields and operator objects. Search input is escaped before use in a regex. No `$where` or `eval`. |
| Keys in the app | ✅ The AI key, Supabase secret key and DB URI live only in `backend/.env` (ignored by git). The app holds only the API URL and the Supabase publishable key, which is designed to be public. The app never calls the AI or the database directly. |
| Auth | ✅ Global auth guard (only `/health` is public); identity comes from the verified Supabase JWT, never the request. |
| Headers / CORS | ✅ Helmet: CSP `default-src 'none'`, HSTS, `X-Frame-Options: DENY`, `nosniff`, no referrer; CORS allow-list. |
| Uploads | ✅ Size limits, type checked by magic bytes, private bucket, opaque paths, signed URLs that expire. |
| Logs | ✅ No health data or secrets logged. |

## Measurements (before → after)

From this machine to the Atlas cluster, averaged:

| What | Before | After |
|---|---|---|
| User lookup on every request | 217 ms (a DB write) | ~0 ms (cached; one DB call per user every 10 min) |
| Plans list from the DB (1 plan) | 12.8 KB, 259 ms | 0.55 KB, 215 ms |
| One plan response over the network | 14.4 KB | 2.1 KB gzip / 1.6 KB Brotli |
| Flutter packages resolved | 191 | 159 |

On a slow 2G-class link (~6 KB/s) the plan response drops from about 2.4 s to about 0.35 s of transfer (computed from the sizes, not measured on a device).
