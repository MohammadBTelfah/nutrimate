# Architecture

```
Flutter app ──HTTPS + Supabase JWT──▶ NestJS /api/v1 ──▶ MongoDB Atlas
     │                                    │
     └── Supabase Auth (login/signup)     ├── Supabase Storage (private buckets, signed URLs)
                                          └── AI provider (server-side only)
```

## Decisions
- **Identity:** backend verifies Supabase JWT (JWKS via `jose`) and derives `userId` from `sub`. Client-supplied user IDs are never trusted.
- **AI calls are server-side only.** The app never holds AI keys; the backend sends minimal, relevant context.
- **Calculations are deterministic code**, not AI (BMR/TDEE/macros/daily totals), with unit tests.
- **AI extractions are drafts** until the user confirms them.
- **Telemetry:** the NestJS template's `@nestjs/observe` was removed — no third-party telemetry on health data.
- **Material import:** Flutter 3.50 ships Material as `package:material_ui`; the app imports that.

## Auth & routing (Phase 2)
- Supabase Auth in the app (email/password, confirmation + reset via deep link `com.nutrimate.nutrimate://login-callback`). Session persisted and refreshed by `supabase_flutter`.
- Backend: global `AuthGuard` (deny by default, `@Public()` to opt out) → `SupabaseJwtVerifier` (JWKS, ES256) → `@CurrentUser()`.
- First authenticated request upserts a `users` doc keyed by Supabase `sub`; `healthprofiles.user` references it (unique).
- App routing is a pure function (`lib/app/redirect.dart`): unknown → splash; signed out → login/signup/forgot only; recovery → reset; signed in without profile → onboarding; else home.
- Health estimates are computed **only on the server** and returned with the profile — one source of truth.
- Models are hand-written (no Freezed/codegen yet): small surface, and `build_runner` is unreliable under long Windows paths. Revisit when models grow.

## Mobile layout
`lib/app` (app shell, router) · `lib/core` (theme, config, network, locale) · `lib/shared` (reusable widgets) · `lib/features/<feature>/{data,domain,presentation}`.

## Backend layout
`src/config` (Zod env) · `src/common` · `src/<module>/{*.controller,*.service,schemas,dto,*.spec}`.
Global: Helmet (CSP/HSTS/X-Frame-Options/nosniff), CORS allow-list, throttling, `ValidationPipe` (whitelist + forbid unknown), URI versioning `/api/v1`.

## Theme
Owner palette mapped to Material roles in `mobile/lib/core/theme/app_theme.dart`. Typography left at platform defaults until the owner supplies fonts.
Note: `#C2643F` with white text has ~4:1 contrast — use it for large/bold labels, icons and accents, not small body text.

## Reminders (Phase 7)

- Local notifications only (`flutter_local_notifications`); no push server, no data leaves the phone. Settings live in SharedPreferences (`reminder_settings`), validated on load.
- `planReminders` (pure, unit-tested) builds 7 days of meal and water reminders from the active plan's effective times. It skips today's recorded meals, today's water once the goal is reached, past times and quiet hours (which may cross midnight).
- `reminderSyncProvider` is watched at the app root while signed in, so any change to the settings, plan, logs or water replaces the scheduled set. IDs: meals 1000–4999, water 5000–8999, "remind me later" 9000+ (kept across syncs; cancelled when the meal is recorded).
- Android: `POST_NOTIFICATIONS` and `RECEIVE_BOOT_COMPLETED` plus the plugin's receivers. Alarms are exact (`USE_EXACT_ALARM`, `SCHEDULE_EXACT_ALARM` up to Android 12L), because inexact ones can arrive an hour late. Google Play limits `USE_EXACT_ALARM` to alarm and calendar apps, so a Play release would need the user to grant `SCHEDULE_EXACT_ALARM` instead. compileSdk 37 and core library desugaring are required by the plugin.
- Notification text never contains logged food or health values, only the meal name and time. A tap opens `/schedule` or `/water` (allow-listed). Sign-out cancels all reminders.

## Weekly plans

- A meal may carry `day` (1–7); meals without a day are eaten every day. A plan's cycle length is its highest day. `cycleStart` is the local date counted as day 1 (defaults to the confirmation date); the user can change it from the meals screen ("which day of the plan is today?").
- The day on a date is `((date − cycleStart) mod cycleLength) + 1` (`planDayFor` on the server, `NutritionPlan.dayOn` in the app). The dashboard, meals screen, plan totals and reminders use only that day's meals.
- On a multi-day plan, changing a meal's time applies to the meals with the same name on every day. AI extraction transcribes every day (up to 7). Daily-total checks run per day, and a missing time is flagged once per meal name.

## InBody reports

- Besides the core values, reports store the InBody Score, SMI, obesity degree, recommended calories, target weight, weight/fat/muscle control (signed, as printed: − lose, + gain) and the segmental analysis (`lean|fat` + `RightArm|LeftArm|Trunk|RightLeg|LeftLeg`, in kg and `…Pct` %).
- Each known value may carry `low`/`high`: the normal range printed by the device. The app never computes ranges. A range is kept only if both ends are printed and low ≤ high, and it is dropped if the user switches the value to another metric during review.
- The report screen shows the score, main values with an Under/Normal/Over bar against the printed range, a weight-control card and segment tables. Trend charts use the main values only.

## AI assistant (Phase 6)

All three features call Claude through `DocumentAiService` on the server; the key stays in `backend/.env`.

- **Meal photo** (`POST /assistant/meal-photo`, image ≤5 MB, `?lang=ar|en`): returns estimated foods, grams and macros with a confidence level and warnings. Nothing is saved and the photo is not stored. The user unticks or edits items; saved items carry `basis: "estimate"` so they always show as estimates.
- **Assistant chat** (`POST /assistant/chat`): the client sends the conversation (≤20 turns, ≤2000 chars each); the server adds the user's own data for today (profile goal/allergies, today's and tomorrow's plan meals, recorded meals, water, latest weight). Conversations are not stored. The system prompt forbids diagnosis and changing the dietitian's plan.
- **Weekly summary** (`POST /assistant/insights`): the server counts the last 7 days from records (planned/eaten/skipped, extra meals, average recorded calories, water-goal days, weight change); the AI only writes the summary from those numbers. No AI call when nothing was recorded.
- **Limits:** per user per UTC day: 20 photos, 60 chat messages, 5 summaries (`aiusage` collection: counts only). A failed AI call gives the count back. Over the limit → 429 `AI_DAILY_LIMIT`. Route throttles also apply.
- **Overall cost cap:** `AI_DAILY_BUDGET_USD` per UTC day for all users together, plan and report reading included (`aibudget` collection: one amount per day). Each call sets its highest cost aside first and is then corrected to the real token cost. When a call doesn't fit → `AI_BUDGET_REACHED`. Update `PRICES` in `ai-budget.service.ts` when the model changes.

## Fasting timer

- `fasts` collection: `startedAt`, `targetHours` (1–72), `endedAt` (null while fasting; one running fast per user, enforced by a partial unique index). A start may be backdated up to 48 h.
- The app shows elapsed/remaining time and schedules one local notification (id 20000, route `/fasting`) for when the goal is reached; ending the fast cancels it.

## Weekly plan and InBody updates

- Activating a plan closes the previous active plan (`endedAt`) and starts the new one at day 1 on the user's local date (`cycleStart` sent by the app). The plans list shows when a plan ended.
- Confirming or typing a body report whose visit is the newest sets the profile weight from its weight (so calorie estimates follow). The response carries `profileWeightKg` when it changed.
- The report screen shows the counted change since the previous visit (no AI) and an AI explanation (`POST /assistant/body-report/:id/explain`), loaded automatically for the newest visit and cached on the report per language and previous visit. Limit: 10 explanations per user per day.

## Plan calories, shopping list, report, widget

- **Meal estimates:** a confirmed plan whose meals list foods but no calories gets AI estimates (`POST /assistant/plans/:id/estimate`, 10/day). They are stored on each meal as `estimate`, separate from the dietitian's written values, and always shown as "AI estimate". The app asks once, automatically, the first time the plan is opened. The home "planned today" line and "ate it as planned" use written values first, else the estimate (logged with basis `estimate`); the line is hidden when the plan has no calories at all.
- **Shopping list** (`/shopping`): built on the device from the active plan (amounts summed per name and unit over the plan's days; daily meals count once per day). Ticks are kept in shared preferences per plan.
- **Fasting:** while a fast runs, meal reminders before its goal are not scheduled (water reminders stay). Home shows "fasting until …" or the eating window left after the last fast (24 h − fasting hours).
- **Body composition chart:** weight, fat mass and muscle mass on one chart with the change since the first visit.
- **Dietitian report** (`/report`): a PDF made on the device (last 7 days from the dashboard endpoint, active plan, latest two InBody visits, fasts) and handed to the system share sheet. Fonts (Noto Sans / Noto Naskh Arabic) are fetched from Google Fonts by the printing package the first time.
- **Android home-screen widget** (`NutriMateWidget`, home_widget): today's water and the fasting status, written by the app whenever those change. iOS has no widget yet (needs a WidgetKit extension built in Xcode).

- **Daily target:** the home goal and macro targets follow the active plan for that day (written daily total, else the sum of its meals, AI estimates included and flagged). Without plan calories, the profile estimate is used. `targets.source` is `plan` or `profile`.
- **Plan adherence:** `GET /dashboard/adherence` counts planned meals logged as eaten per day (last 7 days) and the on-plan streak; the home screen shows it as a week strip.
- **Water goal:** with no goal of their own, the user gets one from their profile weight (35 ml/kg), labelled as suggested.
- **Alternatives:** plan items written as alternatives ("أو", "or", " / ") open a picker when logging "as planned"; the pick is stored as `choices` on the log.
- **Weekly reminders:** an on-device reminder on the chosen InBody day, and one 3 hours later to upload the next plan (IDs 8900–8901, rebuilt with the other reminders).
- **Food swap:** the schedule's "swap a food" asks the AI for up to 3 similar foods; an option can be added to today's log as an AI estimate.
- **Dark mode:** `AppTheme.dark()` uses dark tones of the brand colors; Appearance in the drawer cycles phone / light / dark (stored on the device). Widgets use `context.muted`, `context.softSurface` etc. so text and patches follow the mode.
- **Progress photos:** private photos in the same private bucket, reached only through 10-minute signed links; first vs latest side by side.
- **Offline:** `OfflineInterceptor` keeps the last copy of reads (plans, dashboard, logs, water, fasting, profile…) in shared preferences and serves it when there is no connection; meal and water logs made offline are queued, shown at once, and sent in order when a request succeeds again. A banner shows the state. Copies and the queue are cleared on sign-out.
