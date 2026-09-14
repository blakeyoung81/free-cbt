# Good Thoughts

A free cognitive behavioral therapy (CBT) app for iPhone, guided by **Buddy** the mascot, with an optional **Insight** subscription ($9.99/month) for AI-powered guidance and mood patterns.

## Features

**Free, forever, on-device**
- **Thought records**: the 8-step CBT exercise (situation, emotions, automatic thought, thinking traps, evidence for and against, balanced thought, re-rating) with a before/after summary
- **Mood check-ins** with emotion tagging and notes
- **Activity planner** (behavioral activation) with predicted vs. actual enjoyment
- **Guided breathing** (box and long exhale) and **5-4-3-2-1 grounding**
- **Thinking traps library**: 12 cognitive distortions with examples and challenge questions
- **Trends**: mood chart, most common thinking traps, belief shift, activity insights
- **Journal** with search, **App Lock** (Face ID), daily reminders, JSON export, delete everything
- **Crisis resources** (988, Crisis Text Line, 911, international) always one tap away
- **Buddy's nudges**: optional daily notifications to move your body and practice a healthy mindset (rotating messages, scheduled locally)

**Free Apple Intelligence helpers** (iOS 26+, on-device, nothing leaves the phone)
- "Ask Buddy to spot traps" suggests likely thinking traps with a reason for each
- "Get ideas from Buddy" drafts balanced thoughts you can edit
- "Help me name the feeling" suggests emotions from a check-in note
- Crisis language is never sent to a model; crisis resources open instead

**Insight subscription ($9.99/month, via RevenueCat)**
- AI-guided CBT chat powered by Claude, streamed in real time
- Weekly reflections: Claude writes a kind look back on your week
- Mood patterns: tag factors (sleep, exercise, social time, ...) and see what lifts your mood, plus time-of-day trends
- 90-day and all-time trend history
- "Talk it through with Insight" from any thought record
- Crisis-language detection with an in-chat safety banner, plus safety-first system prompts

## Architecture

| Layer | Tech |
| --- | --- |
| App | SwiftUI, SwiftData, Swift Charts, iOS 17+ |
| On-device AI | Apple Foundation Models (Apple Intelligence), iOS 26+ |
| Payments | RevenueCat (`purchases-ios-spm`), StoreKit 2 fallback |
| Project | [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`project.yml`) |
| Backend | Supabase Edge Function `insight-chat` (Deno) + Postgres |
| AI | Claude (`claude-opus-5` by default) via the Anthropic TypeScript SDK |

**Privacy by design.** Journal data never leaves the phone. Insight conversations are stored only on the device; the edge function forwards them to Claude to generate a reply and stores nothing but a daily request counter keyed by a SHA-256 hash of the subscription's original transaction id.

**No accounts.** The edge function authenticates each request by verifying the Apple-signed StoreKit 2 transaction (JWS): x5c chain to Apple Root CA G3, Apple OID markers, ES256 signature, bundle id, product id, expiry, and revocation. If that's missing or expired, it can fall back to checking the RevenueCat entitlement for the app's RevenueCat user id (set `REVENUECAT_SECRET_API_KEY`).

```
iPhone ──(transaction JWS + messages)──▶ insight-chat edge function
                                          ├─ verify Apple JWS
                                          ├─ consume_insight_quota() in Postgres
                                          └─ stream Claude reply (SSE) ──▶ iPhone
```

## One-command setup

```bash
./scripts/setup.sh
```

The script walks you through Supabase login and migration, your Anthropic API key, deploying the edge function, RevenueCat (auto-creates the app, products, `insight` entitlement, and default offering, then writes the public SDK key into the app), App Store Connect, GitHub Pages for the privacy policy, and a new archive. Keys are entered in hidden macOS pop-ups and are never written to the repo.

## Getting started

```bash
brew install xcodegen
xcodegen generate
open FreeCBT.xcodeproj
```

Run the **FreeCBT** scheme. It uses `StoreKit/FreeCBT.storekit`, so you can test the subscription purchase in the simulator without App Store Connect.

Tests:

```bash
xcodebuild -project FreeCBT.xcodeproj -scheme FreeCBT -destination 'platform=iOS Simulator,name=iPhone 17' test
cd supabase && npm install && npm test
```

## RevenueCat setup

1. Create a RevenueCat project and add the iOS app (bundle id `com.blakeyoung.freecbt`), connecting App Store Connect with an in-app purchase key.
2. Create an entitlement with identifier **`insight`**.
3. Import the products `com.blakeyoung.freecbt.insight.monthly` (and optionally `...insight.annual`) and attach them to `insight`.
4. Create the **default** offering with a Monthly package (and optionally Annual).
5. Paste the public Apple SDK key (`appl_...`) into `AppConfig.revenueCatAPIKey`.
6. Optional: `supabase secrets set REVENUECAT_SECRET_API_KEY=sk_...` so the server can honor RevenueCat-granted entitlements.

Until a key is set, the app uses StoreKit 2 directly, which works with `StoreKit/FreeCBT.storekit` when run from Xcode.

## Supabase setup

Project: `yycillqxfvpanihnfgvt`

```bash
supabase login
supabase link --project-ref yycillqxfvpanihnfgvt
supabase db push
supabase secrets set ANTHROPIC_API_KEY=your-key
supabase functions deploy insight-chat --no-verify-jwt
```

Optional function secrets:

| Secret | Default | Purpose |
| --- | --- | --- |
| `CLAUDE_MODEL` | `claude-opus-5` | Model used for Insight |
| `CLAUDE_EFFORT` | `medium` | `low`, `medium`, `high`, `xhigh`, `max` |
| `INSIGHT_DAILY_MESSAGE_LIMIT` | `150` | Per-subscriber daily cap |
| `REVENUECAT_SECRET_API_KEY` | unset | Enables the RevenueCat entitlement fallback |
| `REVENUECAT_ENTITLEMENT_ID` | `insight` | Entitlement checked in RevenueCat |
| `ALLOW_XCODE_TRANSACTIONS` | unset | Set `true` only while testing with the local StoreKit config. Never in production. |

`--no-verify-jwt` is intentional: the function does its own authentication with the Apple-signed transaction.

## App Store

1. The App Store Connect record exists (created as "CBT Mood Therapy"). Rename it to **Good Thoughts: CBT Journal** under App Information.
2. Add an auto-renewable subscription `com.blakeyoung.freecbt.insight.monthly` ($9.99, 1 month) in a group named "AI Insight".
3. Host `docs/privacy.html` and `docs/support.html` (GitHub Pages works) and add the URLs.
4. Use the listing copy in `docs/app-store-listing.md`.
5. Archive and upload:

```bash
xcodebuild -project FreeCBT.xcodeproj -scheme FreeCBT -configuration Release \
  -destination 'generic/platform=iOS' -archivePath build/FreeCBT.xcarchive -allowProvisioningUpdates archive
xcodebuild -exportArchive -archivePath build/FreeCBT.xcarchive \
  -exportOptionsPlist ExportOptions.plist -exportPath build/export -allowProvisioningUpdates
```

## Disclaimer

Good Thoughts is a self-help tool. It is not a medical device and does not provide diagnosis or treatment. If you are in crisis, call or text 988 (US) or your local emergency number.
