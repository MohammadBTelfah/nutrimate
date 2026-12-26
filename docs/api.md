# API (`/api/v1`)

All routes require `Authorization: Bearer <Supabase access token>` unless marked public.
The backend verifies the token against Supabase JWKS (ES256), checks `iss`, `aud=authenticated`, `role=authenticated`, and uses `sub` as the user identity. Client-sent ids are rejected (`forbidNonWhitelisted`).

| Method | Path | Auth | Phase | Status |
|---|---|---|---|---|
| GET | `/health` | public | 1 | ✅ `{status, database}`; 503 when DB down |
| GET | `/profile` | JWT | 2 | ✅ `{profile, estimates}`; 404 `PROFILE_NOT_FOUND` before onboarding |
| PUT | `/profile` | JWT | 2 | ✅ create/update; returns `{profile, estimates}` |
| DELETE | `/account` | JWT | – | ✅ 204; permanently deletes the user's files, records and sign-in. 503 `ACCOUNT_DELETE_FAILED` can be retried. Older tokens then get 401 |
| POST | `/measurements` · DELETE `/measurements/:id` | JWT | 5+ | ✅ weight / waist / hip / chest / arm / thigh / body fat % entry (kg·lb, cm·in converted; range-checked) |
| GET | `/measurements/series?metric=&from=` | JWT | 5+ | ✅ one metric over time from entries + confirmed reports, each point with its source; weight adds target and progress |
| GET | `/plans` | JWT | 3 | ✅ history (newest first, ≤100 summaries) |
| GET | `/plans/active` | JWT | 3 | ✅ active plan; 404 `NO_ACTIVE_PLAN` |
| GET | `/plans/:id` | JWT | 3 | ✅ full plan (poll while `status=extracting`) |
| POST | `/plans` | JWT | 3 | ✅ multipart `file` (PDF/JPEG/PNG) → 202 `status=extracting` |
| POST | `/plans/manual` | JWT | 3 | ✅ typed-in plan (confirm body), no file/AI, saved as `confirmed`; ≤100 plans/user |
| POST | `/plans/:id/retry` | JWT | 3 | ✅ re-run a failed extraction (≤3 attempts) |
| POST | `/plans/:id/confirm` | JWT | 3 | ✅ save the user-reviewed plan (`activate` optional) |
| POST | `/plans/:id/activate` | JWT | 3 | ✅ one active plan per user |
| PUT | `/plans/:id/schedule` | JWT | 3 | ✅ user's own meal times (`{meals:[{mealId,time|null}]}`) |
| PUT | `/plans/:id/cycle` | JWT | 3 | ✅ weekly plans: local date counted as day 1 (`{start:"YYYY-MM-DD"}`) |
| GET | `/plans/:id/file` | JWT | 3 | ✅ 5-minute signed URL to the original file |
| DELETE | `/plans/:id` | JWT | 3 | ✅ 204; not the active plan |
| GET | `/body-reports` | JWT | 4 | ✅ visits (by visit date, newest first, ≤300) |
| GET | `/body-reports/:id` | JWT | 4 | ✅ one report (poll while `status=extracting`) |
| POST | `/body-reports` | JWT | 4 | ✅ multipart `file` (PDF/JPEG/PNG) → 202 `status=extracting` |
| POST | `/body-reports/manual` | JWT | 4 | ✅ typed-in measurements (confirm body), no file/AI, saved as `confirmed` |
| POST | `/body-reports/:id/retry` | JWT | 4 | ✅ re-run a failed extraction (≤3 attempts) |
| POST | `/body-reports/:id/confirm` | JWT | 4 | ✅ save the user-reviewed measurements; records corrections vs the AI reading |
| GET | `/body-reports/:id/file` | JWT | 4 | ✅ 5-minute signed URL to the original report |
| DELETE | `/body-reports/:id` | JWT | 4 | ✅ 204 (also deletes the stored file) |
| GET | `/foods?q=` | JWT | 5 | ✅ search shared + own foods (Arabic/English, ≤30) |
| POST | `/foods` | JWT | 5 | ✅ custom food (≤500/user), never marked verified |
| DELETE | `/foods/:id` | JWT | 5 | ✅ own custom food only |
| GET/POST | `/foods/saved-meals` · DELETE `/foods/saved-meals/:id` | JWT | 5 | ✅ saved meals (≤100/user) |
| GET | `/meal-logs?date=` | JWT | 5 | ✅ day's records + consumed totals |
| POST | `/meal-logs` | JWT | 5 | ✅ record eaten/skipped/later (planned meal: one per day, replaced) |
| PUT/DELETE | `/meal-logs/:id` | JWT | 5 | ✅ edit / undo |
| GET | `/dashboard?date=&time=` | JWT | 5 | ✅ home data from the user's records |
| GET | `/water?date=` | JWT | 5 | ✅ day total, goal, entries |
| POST | `/water` · DELETE `/water/:id` | JWT | 5 | ✅ add (1–5000 ml) / remove; returns the day |
| PUT | `/water/goal` | JWT | 5 | ✅ `{goalMl: 250–10000 or null}`; no default goal |
| GET | `/water/history?from=&to=` | JWT | 5 | ✅ daily totals (≤366 days) |
| POST | `/food/analyze` · `/ai/chat` | JWT | 6 | planned |
| GET | `/progress/summary` · `/reports/weekly` | JWT | 7 | planned |

## PUT /profile body
| Field | Type | Rules |
|---|---|---|
| fullName | string | 1–100, control chars and `<>` stripped |
| dateOfBirth | `YYYY-MM-DD` | age 16–100 |
| gender | `male` \| `female` | used only for BMR formula |
| heightCm | number | 100–250, ≤1 decimal |
| weightKg, targetWeightKg | number | 30–300, ≤1 decimal |
| activityLevel | `sedentary` \| `light` \| `moderate` \| `active` \| `very_active` | |
| goal | `lose` \| `maintain` \| `gain` | |
| dietaryPreferences, allergies, intolerances, medicalConditions | string[] | ≤30 items, each ≤60, deduped |
| sleepTime, wakeTime | `HH:mm` | 24h |

## Estimates (deterministic, no AI)
- BMR: Mifflin-St Jeor. TDEE: BMR × activity factor (1.2 / 1.375 / 1.55 / 1.725 / 1.9).
- Target: lose = TDEE − min(500, 20%) and never below BMR; gain = TDEE + min(300, 10%); maintain = TDEE.
- Macros: protein 1.6 g/kg (1.2 maintain), capped at 35% kcal; fat 25% kcal; carbs remainder.
- Every response carries `isEstimate: true`.

## Nutrition plans (Phase 3)

**Flow:** `POST /plans` → `extracting` → (AI) → `review` or `failed` → user edits → `POST /plans/:id/confirm` → `confirmed` (optionally active). AI output is only ever a draft; nothing reaches the schedule until the user confirms it.

**Upload rules:** file type detected from magic bytes (client type/name ignored); images ≤5 MB, PDFs ≤ `PLAN_MAX_UPLOAD_MB` (10). Max 20 uploads per user per 24 h, one extraction at a time, 3 attempts per plan, 5 requests/min on upload/retry. Stored at `<userObjectId>/<planId>.<ext>` in a private bucket.

**AI:** Claude Opus 5.5 (`claude-opus-5-5`), structured outputs (Zod schema), server-side refusal fallback enabled. Only the file is sent: no name, email or profile data. The model is told to transcribe, never estimate, and to treat document text as data.

**Consistency flags (`issues[]`, never auto-corrected):** `MISSING_TIME`, `MISSING_QUANTITY`, `MACRO_CALORIE_MISMATCH` (4P+4C+9F vs written kcal, >max(50, 15%)), `DAILY_TOTAL_MISMATCH` (sum of meals vs written daily kcal, >max(100, 10%)), `ALLERGY_CONFLICT` (food text matches a profile allergy; Arabic-normalized, word match only, not a guarantee), `NO_MEALS`.

**Failure codes:** `NOT_A_PLAN`, `FILE_UNREADABLE`, `AI_BUSY`, `AI_UNAVAILABLE`, `AI_REFUSED`, `AI_TRUNCATED`, `AI_INVALID_OUTPUT`, `AI_NOT_CONFIGURED`, `AI_BUDGET_REACHED`, `INTERRUPTED`, `INTERNAL`.
**Error codes:** `FILE_REQUIRED` 400, `UNSUPPORTED_FILE` 415, `FILE_TOO_LARGE` 413, `UPLOAD_LIMIT`/`RETRY_LIMIT` 429, `EXTRACTION_IN_PROGRESS` 409, `PLAN_NOT_IN_REVIEW`/`PLAN_NOT_CONFIRMED`/`PLAN_ACTIVE` 409, `STORAGE_NOT_CONFIGURED`/`AI_NOT_CONFIGURED` 503.

## Body composition (Phase 4)

**Flow:** same as plans: `POST /body-reports` → `extracting` → `review`/`failed` → user checks each value against the original → `POST /body-reports/:id/confirm` → `confirmed`. Same upload rules, quotas and AI model as plans; stored at `body-reports/<userObjectId>/<reportId>.<ext>` (plans now under `plans/…`) in one private bucket.

**Confirm/manual body:** `{visitDate: "YYYY-MM-DD" (2000…today), device?, notes?, measurements: [{key, value, label?, unit?}] (1–40)}`. Known keys (canonical unit, accepted range): weight (kg), bodyFatPercent (%), bodyFatMass, skeletalMuscleMass, totalMuscleMass, fatFreeMass, protein, minerals (kg), bmi (kg/m²), visceralFatLevel (level), totalBodyWater (L), bmr (kcal), waist, hip (cm), waistHipRatio. Each known key at most once; the server always stores its canonical unit. `key: "other"` needs a `label` and keeps its free-text `unit`.

**AI rules:** copy only printed values for this session, never estimate or assume a metric exists; ignore reference ranges and history graphs. Units are converted server-side (lb→kg, in→cm, kJ→kcal); impossible values or unconvertible units are dropped and reported as warnings (`OUT_OF_RANGE:<key>`, `UNIT_UNSUPPORTED:<key>`). The visit date is kept only if it is a real past date.

**Failure codes:** plan codes plus `NOT_A_REPORT`, `NO_MEASUREMENTS`. **Error codes:** `INVALID_VISIT_DATE`, `INVALID_MEASUREMENT` 400, `REPORT_NOT_IN_REVIEW`/`REPORT_NOT_FAILED`/`REPORT_EXTRACTING` 409, `REPORT_LIMIT` 429.

**Comparison and summary** are computed in the app from confirmed visits (no AI yet): metric differences plus plain sentences about recorded numbers only, with a note that hydration and conditions affect readings. AI progress analysis is Phase 6.

## Daily tracking (Phase 5)

**Days are the user's local calendar day** (`date=YYYY-MM-DD` sent by the app; accepted from ~2 years back to 1 day ahead of UTC). The dashboard also takes the local `time=HH:mm` to pick the next meal.

**Nutrition engine** (`src/nutrition/nutrition.ts`, unit-tested, no AI): values per reference serving × (amount ÷ serving). Unknown values stay null, are never guessed, and totals report `incompleteItems` (the total is then a lower bound).

**Kept separate:** every logged item has a `basis`: `verified` / `database` (shared food, verified or not), `custom` (user's food), `plan` (copied from the dietitian's plan by "ate as planned"), `user` (typed in), `estimate` (reserved for photo analysis, Phase 6). With a `foodId` the server computes the values and ignores client numbers. The dashboard returns `targets` (profile estimate), `planned` (active plan) and `consumed` (eaten records only) separately; a planned meal counts only once recorded as eaten.

**Meal log body:** `{date, status: eaten|skipped|later, planMealId?, asPlanned?, name, time?, items?: [{foodId?, name, amount?, unit?, calories?, proteinG?, carbsG?, fatG?}] (≤40), notes?}`. `skipped`/`later` store no food; `later` = "ate it, will record details". Max 30 records per day.

**Food database:** 19 starter foods (basic foods with typical USDA values; mansaf, maqluba and musakhan as rough recipe estimates). None is marked `verified`: the values were not checked against a label or the cited database for this app, and the app says so.

**Error codes:** `INVALID_DATE`, `INVALID_TIME`, `INVALID_RANGE`, `ITEMS_REQUIRED`, `AMOUNT_REQUIRED`, `PLAN_MEAL_REQUIRED`, `LOG_IDENTITY_IMMUTABLE` 400; `PLAN_MEAL_NOT_FOUND`, `FOOD_NOT_FOUND`, `LOG_NOT_FOUND`, `WATER_NOT_FOUND`, `SAVED_MEAL_NOT_FOUND` 404; `LOG_LIMIT`, `WATER_LIMIT`, `FOOD_LIMIT`, `SAVED_MEAL_LIMIT` 429.

## Weight & measurements

Entries: `{type, value, unit, date, source: home|clinic|gym|other, note?}`; stored in kg / cm / %. Errors: `UNIT_MISMATCH`, `OUT_OF_RANGE`, `INVALID_METRIC` 400; `MEASUREMENT_NOT_FOUND` 404; `MEASUREMENT_LIMIT` 429 (50/day, 10,000 total). Series metrics: weight, bodyFatPercent, bodyFatMass, skeletalMuscleMass, waist, hip, chest, arm, thigh (body-fat mass and muscle only from reports). Progress = (start − current) ÷ (start − target) over the chosen range; plain arithmetic. The dashboard's current weight is the newest of the latest entry and latest report.

## Assistant (AI)

| Method | Path | Body | Notes |
|---|---|---|---|
| POST | /assistant/meal-photo?lang=ar|en | multipart `file` (JPEG/PNG/WebP ≤5 MB) | → `{isFood, items[{name, estimatedGrams, calories, proteinG, carbsG, fatG, confidence}], warnings[], basis:"estimate"}`. Not saved. |
| POST | /assistant/chat | `{messages[{role:user|assistant, content}], date, time?, lang}` | ≤20 messages, last one from the user → `{reply}`. Not stored. |
| POST | /assistant/insights | `{to, lang}` | → `{stats, summary: {headline, wins[], focus[], tip} | null}` |

Errors: 429 `AI_DAILY_LIMIT` (daily limit), 503 `AI_NOT_CONFIGURED` or `AI_BUDGET_REACHED` (daily cost cap for all users), 502 `AI_BUSY`/`AI_UNAVAILABLE`/`AI_INVALID_OUTPUT`/`AI_REFUSED`.
Meal log items without `foodId` accept `basis: "estimate"` (values from a reviewed photo estimate).

## Fasting

| Method | Path | Body | Notes |
|---|---|---|---|
| GET | /fasting | | → `{current: Fast | null, history: Fast[]}` (last 30). Fast = `{id, startedAt, targetHours, endedAt}` |
| POST | /fasting | `{targetHours: 1–72, startedAt?}` | 409 `FAST_RUNNING`; 400 `INVALID_START` (future or >48 h ago) |
| POST | /fasting/:id/end | `{endedAt?}` | 409 `FAST_ENDED` |
| DELETE | /fasting/:id | | 204 |

Plans: `POST /plans/:id/activate` accepts `{cycleStart?}` (day 1); list/detail include `endedAt`.
Body reports: confirm/manual responses include `profileWeightKg`; reports include `explanation` when generated.
| POST | /assistant/body-report/:id/explain | `{lang}` | → `{lang, previousId, headline, changes[], meaning[], focus[]}` (cached) |
| POST | /assistant/plans/:id/estimate | | Confirmed plan only. Estimates meals with no written calories → `{estimatedAt, meals:[{id, estimate}]}`. 429 `AI_DAILY_LIMIT` |

Plans: each meal includes `estimate` (`{calories, proteinG, carbsG, fatG}` or null); plans include `estimatedAt`. Dashboard `planned` includes `estimated: boolean`.

## Adherence
| Method | Path | Notes |
|---|---|---|
| GET | `/dashboard/adherence?date=YYYY-MM-DD` | Last 7 days ending `date`: per day `planned`, `eaten` (planned meals logged as eaten), `ratio`, `onPlan` (≥80%). Plus `onPlanDays`, `countedDays`, `percent` (average ratio) and `streak` (consecutive on-plan days ending today, or yesterday while today is open; up to 60 days back). Days before the plan started, or with no real meals, don't count. |

## Water goal
`GET /water`, `GET /water/history` and `PUT /water/goal` return `goalMl` and `goalSource`: `user` (the user's own goal), `auto` (none set: ~35 ml per kg of profile weight, rounded to 50 ml, 1.5–4.5 L, follows weight changes) or `null` (no goal and no weight).

## Meal logs: picked alternatives
`POST /meal-logs` and `PUT /meal-logs/:id` accept `choices: string[]` (≤20 × 120 chars) with `asPlanned: true`: which option was eaten for plan items such as "tea or coffee". Values stay the plan's; choices are cleaned and returned on the log. Ignored for other statuses.

## Food swap (AI)
`POST /assistant/food-swap` `{food, amount?, unit?, lang}` → `{food, original: {calories, proteinG} | null, options: [{name, amount, unit, calories, proteinG, carbsG, fatG, note}]}` (≤3). AI estimates; avoids the profile's allergies and intolerances; nothing is saved. Quota `foodSwap` 20/day; 5/min.

`POST /assistant/plans/generate` `{lang}` → 201 `{id, target, days}`. Writes a 7-day plan modeled on the last confirmed dietitian plan (same meals, times, calorie level; never below 1500 kcal male / 1200 female), avoiding allergies and intolerances. Each plan gets a random variety focus and is told to move away from the dishes of the last 3 AI plans. Saved as a confirmed, **inactive** plan with `generated: true`; every meal value goes in `estimate`, and days more than 15% off target get a `DAY_OFF_TARGET:<day>:<kcal>` warning. Sends no name, email or body measurements. 409 `PROFILE_REQUIRED`. Quota `planGenerate` 3/day; 2/min. Plan responses now include `generated`.

## Progress photos
| Method | Path | Notes |
|---|---|---|
| GET | `/progress-photos` | Newest first: `{id, date, url}`; `url` is a signed link valid 10 minutes. The storage path is never sent. |
| POST | `/progress-photos?date=YYYY-MM-DD` | multipart `file`: JPEG/PNG ≤5 MB (checked by magic bytes; PDFs refused). Max 300 per user (429 `PHOTO_LIMIT`). 10/min. |
| DELETE | `/progress-photos/:id` | Own photos only; removes the file from the private bucket. |
