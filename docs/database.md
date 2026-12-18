# Database (MongoDB Atlas + Mongoose)

Every user-owned document carries `userId` (Supabase `sub`, indexed) and `timestamps`. All queries are scoped by the authenticated `userId`.

| Collection | Key fields | Indexes | Notes |
|---|---|---|---|
| users | supabaseId, email, locale | `supabaseId` unique | |
| healthprofiles | userId, dob, heightCm, gender, activityLevel, goal, allergies[], conditions[] | `userId` unique | 1:1 |
| healthgoals | userId, targetWeightKg, calorieTarget, macros | `userId` | |
| healthmeasurements | userId, type, value, unit, date, source, note | `{userId, type, date:-1}` | weight, waist… |
| nutritionplans | user, status(extracting/review/confirmed/failed), isActive, source{path,mime,size}, meals[]{name,day?(1–7),time,scheduledTime,items[],kcal,P/C/F}, cycleStart?, dailyTotals, issues[], aiWarnings[], attempts | `{user, createdAt:-1}`, `{user, isActive}` unique where active | AI draft until confirmed; `scheduledTime` is the user's override, `time` stays as written |
| foods | owner (null = shared), seedId?, nameEn, nameAr, servingAmount, servingUnit, calories/P/C/F (nullable), source, verified, searchText | `{owner, searchText}`, `seedId` unique sparse | starter rows upserted on boot; custom foods per user |
| savedmeals | user, name, items[] | `user` | user's reusable meals |
| meallogs | user, date (local YYYY-MM-DD), status(eaten/skipped/later), planMealId?, planId?, name, time, items[]{foodId?, name, amount, unit, kcal/P/C/F nullable, basis}, notes | `{user, date}`, `{user, date, planMealId}` unique where planMealId | planned ≠ consumed |
| bodycompositionreports | user, status, visitDate, device, measurements[]{key,label?,value,unit,low?,high?}, extracted[] (AI reading), corrections[]{key,from,to}, source{path,mime,size}?, notes, aiWarnings[], attempts | `{user, visitDate:-1}`, `{user, createdAt:-1}` | one record per visit; only measured metrics stored |
| aiusage | user, kind (mealPhoto/chat/insights), day (UTC), count | `{user, kind, day}` unique | Daily AI call counts only; no prompts or answers |
| fasts | user, startedAt, targetHours, endedAt | `{user, startedAt:-1}`, `{user}` unique where endedAt null | Fasting timer |
| dietitianvisits | userId, date, notes, reportIds[] | `{userId, date:-1}` | |
| waterlogs | user, date, ml | `{user, date}` | |
| aiconversations | userId, messages[] (capped), createdAt | `{userId, updatedAt:-1}` | bounded growth |
| notifications | userId, fcmTokens[], schedule | `userId` | |
| uploadedfiles | userId, bucket, path, mime, size, purpose | `{userId, purpose}` | private bucket |
| userpreferences | user, waterGoalMl (null = none) | `user` unique | more settings later |

Collections are created phase-by-phase. **Live since Phase 2:** `users` (`supabaseId` unique) and `healthprofiles` (`user` ObjectId ref, unique; weight/height/target stored here until the measurements collection lands in Phase 5). **Phase 3:** `nutritionplans` (original files live in the private Supabase bucket, not in Mongo). **Phase 4:** `bodycompositionreports`. **Phase 5:** `foods`, `savedmeals`, `meallogs`, `waterlogs`, `userpreferences`, `healthmeasurements` (user, type, value in kg/cm/%, unit, date, source, note; index `{user, type, date}`).

- `nutritionplans.meals[].estimate` (AI estimate, separate from written values) and `nutritionplans.estimatedAt`.
- `aiusage.kind` also counts `planEstimate` (limit 10/day).

## progressphotos
`user`, `date` (YYYY-MM-DD, the user's local day), `file` `{path, mimeType, size}` (private bucket, `progress-photos/<userId>/<id>.<ext>`), `createdAt`. Index `{user, date: -1}`.

## meallogs.choices
Optional `string[]`: alternatives picked for plan items when a meal is logged "as planned".
