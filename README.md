<div align="center">

<img src="mobile/assets/brand/icon.png" width="88" alt="NutriMate logo" />

# NutriMate AI · نيوتري ميت

**Your dietitian's plan, wherever you are.**

**[Website · الموقع](https://nutrimate-azure-alpha.vercel.app)** &nbsp;|&nbsp; **[Download for Android · تنزيل لأندرويد](https://github.com/MohammadBTelfah/nutrimate/releases/latest/download/nutrimate.apk)**

[![Backend](https://github.com/MohammadBTelfah/nutrimate/actions/workflows/backend.yml/badge.svg)](https://github.com/MohammadBTelfah/nutrimate/actions/workflows/backend.yml)
[![Mobile](https://github.com/MohammadBTelfah/nutrimate/actions/workflows/mobile.yml/badge.svg)](https://github.com/MohammadBTelfah/nutrimate/actions/workflows/mobile.yml)
[![Website](https://github.com/MohammadBTelfah/nutrimate/actions/workflows/website.yml/badge.svg)](https://github.com/MohammadBTelfah/nutrimate/actions/workflows/website.yml)

</div>

NutriMate is for people who follow a meal plan from a dietitian. You take a photo of the plan, check what the app read, and then log each meal and see how much is left for the day. It works in Arabic and English, on a phone.

<img src="docs/images/app-screens.webp" alt="Three app screens: reviewing a plan read from a photo, today's calories and macros, and a 7-day plan made by AI" />

## What it does

- **Reads your plan.** Upload a photo or PDF. AI writes down the meals, amounts and times, and nothing is saved until you confirm it.
- **Tracks your day.** One tap logs a meal eaten as planned. Calories, macros and water count against your plan's goal.
- **Fills a week without your dietitian.** AI writes a 7-day plan in the style and calorie level of your last one, taking your saved allergies into account. It is marked as AI-made and can be saved as a PDF.
- **Follows your progress.** InBody reports, weight trends, private progress photos and a weekly PDF report.
- **Keeps up with you.** Meal and water reminders, a fasting timer, a shopping list, food swaps, a home-screen widget, light and dark themes, and meal logging that works offline.

## How it fits together

```mermaid
flowchart LR
  subgraph phone [Phone]
    app[Flutter app]
  end
  subgraph render [Render]
    api[NestJS API]
  end
  subgraph supabase [Supabase]
    auth[Auth]
    files[(Private files)]
  end
  site[Next.js website] -. APK download .-> app
  app -- sign in --> auth
  app -- HTTPS + JWT --> api
  api -- checks JWT keys --> auth
  api --> files
  api --> db[(MongoDB Atlas)]
  api --> claude[Claude API]
```

| Folder | What it is | Built with |
|---|---|---|
| [`mobile/`](mobile) | The app | Flutter 3.50, Riverpod 3, GoRouter, Dio |
| [`backend/`](backend) | The API | NestJS 12, Mongoose 9, Zod, Anthropic SDK |
| [`website/`](website) | The landing page | Next.js 16, Tailwind 4, GSAP, Lenis |
| [`docs/`](docs) | Documentation | |

<img src="docs/images/website.webp" alt="The website's opening scene: a meal plan held by a magnet on a green fridge door" />

## Run it

You need Node.js 26, Flutter 3.50, a MongoDB Atlas cluster and a Supabase project. The AI features also need an Anthropic API key. [docs/setup.md](docs/setup.md) covers the one-time Supabase setup and every variable.

```bash
# API: http://localhost:3000/api/v1/health
cd backend
cp .env.example .env               # fill in your values
npm install
npm run start:dev
```

```bash
# App
cd mobile
cp env/example.json env/dev.json   # API address and Supabase publishable key
flutter pub get
flutter run --dart-define-from-file=env/dev.json
```

```bash
# Website: http://localhost:3100
cd website
npm install
npm run dev
```

**Tests**

```bash
cd backend && npm test && npm run test:e2e
cd mobile  && flutter analyze && flutter test
cd website && npm run build && npm test
```

GitHub Actions runs the same checks for each part when it changes.

## Main decisions

- **AI output is a draft.** Plans and reports read by AI wait for the user's review, and every AI number is labelled as an estimate.
- **Totals are plain code, not AI.** Calorie targets, macros and daily totals come from tested functions.
- **The app holds no secrets.** The AI key, database address and storage key live only on the server, which takes the user's identity from the verified JWT and never from the request body.
- **Health files stay private.** Uploads are checked by file signature, stored in a private bucket and opened with short-lived links. Logs contain no health data.
- **Requests are limited.** Every route has a rate limit. The assistant's AI features also have daily limits per user.
- **SWC builds the API.** It fits in the memory of a free server; type checking runs separately.
- **The website works without motion.** The scroll story is added on top of a complete page, so reduced motion and no JavaScript both show everything.

## Documentation

[Architecture](docs/architecture.md) · [API](docs/api.md) · [Database](docs/database.md) · [Setup](docs/setup.md) · [Deployment](docs/deployment.md) · [Performance and security audit](docs/performance-audit.md)

## Disclaimer

NutriMate supports your dietitian or doctor and doesn't replace them. Review AI-made plans and estimates with a professional.
