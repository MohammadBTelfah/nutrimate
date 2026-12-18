<div align="center">

<img src="mobile/assets/brand/icon.png" width="96" alt="NutriMate logo" />

# NutriMate AI

**Your dietitian's plan, in your pocket.**
A bilingual (Arabic / English) nutrition companion that reads your dietitian's plan and InBody reports, tracks every meal and glass of water against them, and uses AI only where it helps.

![Flutter](https://img.shields.io/badge/Flutter-3.50-02569B?logo=flutter&logoColor=white)
![NestJS](https://img.shields.io/badge/NestJS-12-E0234E?logo=nestjs&logoColor=white)
![MongoDB](https://img.shields.io/badge/MongoDB-Atlas-47A248?logo=mongodb&logoColor=white)
![Supabase](https://img.shields.io/badge/Supabase-Auth%20%26%20Storage-3ECF8E?logo=supabase&logoColor=white)
![Claude](https://img.shields.io/badge/AI-Claude-C2643F)
![Tests](https://img.shields.io/badge/tests-318%20passing-14402F)

</div>

---

## Features

**Plans**
- Upload your dietitian's plan as a photo or PDF. AI transcribes it, and you review every value before it's saved.
- Weekly plans with a day-by-day view, custom meal times and a shopping list.
- Compare two plans side by side.
- **Make me a plan (AI):** for a week you can't see your dietitian, it writes 7 days in the style of your last plan, at the same calorie level and avoiding your allergies. It's clearly marked as AI-made.
- **Download as PDF:** a branded PDF of any plan, ready to save, print or share.

**Daily tracking**
- One tap for a meal eaten as planned, with a choice of which alternative you ate ("tea or coffee").
- Calories counted against the plan's goal for that day.
- Food search, saved meals, and meal-photo estimates.
- Water goal set automatically from your weight.
- Weekly adherence % and a streak.
- Fasting timer.

**Body & progress**
- InBody reports read by AI, with trends for weight, muscle and fat.
- Private progress photos, shown first vs latest.
- A weekly report PDF for your dietitian.

**Assistant**
- Nutrition chat that knows your plan.
- Weekly insights.
- Food swaps with similar calories and protein.

**App**
- Arabic (RTL) and English, light and dark themes in the brand colors.
- Offline mode: shows cached data and queues meal and water logs until you're back online.
- Reminders for meals, water, InBody day and the next plan.
- Home-screen widget.

> Everything the AI computes is labelled **AI estimate**, and nothing it reads is saved until you confirm it.

## Architecture

```
┌──────────────┐   HTTPS + JWT    ┌────────────────────┐      ┌───────────────┐
│ Flutter app  │ ───────────────▶ │ NestJS API (/api/v1)│ ───▶ │ MongoDB Atlas │
│ Riverpod     │                  │ validation, quotas, │      └───────────────┘
│ GoRouter     │ ◀── sign-in ───┐ │ rate limits         │ ───▶ Supabase Storage (private, signed URLs)
│ Dio + cache  │                │ └────────────────────┘ ───▶ Claude API (server-side only)
└──────────────┘                │
                        Supabase Auth
```

- The app never holds a secret: the AI key, database URI and storage key live only on the server.
- Identity always comes from the verified Supabase JWT, never from the request body.

| Part | Path | Stack |
|---|---|---|
| Mobile | [`mobile/`](mobile) | Flutter 3.50, Riverpod 3, GoRouter, Dio, fl_chart, pdf/printing, local notifications |
| Backend | [`backend/`](backend) | NestJS 12 (ESM), Mongoose 9, class-validator, Zod, Anthropic SDK, Vitest |
| Docs | [`docs/`](docs) | [architecture](docs/architecture.md) · [database](docs/database.md) · [API](docs/api.md) · [setup](docs/setup.md) · [performance & security audit](docs/performance-audit.md) |

## Getting started

**Requirements:**
- Node.js 26+
- Flutter 3.50+
- A MongoDB Atlas cluster
- A Supabase project
- An Anthropic API key, for the AI features

### Backend

```bash
cd backend
cp .env.example .env      # fill in your values; never commit .env
npm install
npm run start:dev         # http://localhost:3000/api/v1/health
```

### Mobile

```bash
cd mobile
cp env/example.json env/dev.json   # API URL + Supabase publishable key
flutter pub get
flutter run --dart-define-from-file=env/dev.json
```

The full walkthrough, including the one-time Supabase setup, is in [docs/setup.md](docs/setup.md).

## Testing

```bash
cd backend && npm test && npm run test:e2e   # 125 unit + 83 e2e
cd mobile  && flutter analyze && flutter test # 110 widget/unit
```

## Security

- **Server-side secrets only.** `.env` and `mobile/env/*.json` are git-ignored.
- **Rate limits** on every route, stricter limits on uploads and AI routes, and daily AI quotas per user.
- **Input checks:** strict DTO validation (unknown fields rejected), text sanitised, regex input escaped, and Mongoose only (no raw queries).
- **Headers:** Helmet with CSP, HSTS, `X-Frame-Options: DENY` and `nosniff`, plus a CORS allow-list.
- **Uploads:** type checked by file signature, size-limited, stored in a private bucket behind short-lived signed URLs.
- **Privacy:** no health data in logs.

Details: [docs/performance-audit.md](docs/performance-audit.md).

## Performance

- API responses are compressed with gzip/Brotli (a plan is ~85% smaller).
- The user lookup on each request is cached, which saves one database round trip per request.
- List endpoints load only the fields they show.
- Every query is indexed.
- The app debounces search, logs optimistically offline, and decodes photo thumbnails at display size.

## Brand

| Token | Hex | Use |
|---|---|---|
| Cream | `#F0E9DA` | background, surfaces |
| Forest green | `#14402F` | text, primary actions |
| Terracotta | `#C2643F` | highlights, active states |

Defined in [`mobile/lib/core/theme/app_colors.dart`](mobile/lib/core/theme/app_colors.dart).

## Disclaimer

NutriMate supports, and doesn't replace, your dietitian or doctor. AI-made plans and estimates are suggestions; review them with a professional.
