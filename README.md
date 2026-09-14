# Free CBT

A free cognitive behavioral therapy (CBT) app for iPhone, with an optional **Insight** subscription ($9.99/month) that lets an AI guide walk you through what's on your mind.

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

**Insight subscription ($9.99/month)**
- AI-guided CBT sessions powered by Claude, streamed in real time
- "Talk it through with Insight" from any thought record
- Crisis-language detection with an in-chat safety banner, plus a safety-first system prompt

## Architecture

| Layer | Tech |
| --- | --- |
| App | SwiftUI, SwiftData, Swift Charts, StoreKit 2, iOS 17+ |
| Project | [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`project.yml`) |
| Backend | Supabase Edge Function `insight-chat` (Deno) + Postgres |
| AI | Claude (`claude-opus-5` by default) via the Anthropic TypeScript SDK |

**Privacy by design.** Journal data never leaves the phone. Insight conversations are stored only on the device; the edge function forwards them to Claude to generate a reply and stores nothing but a daily request counter keyed by a SHA-256 hash of the subscription's original transaction id.

**No accounts.** The edge function authenticates each request by verifying the Apple-signed StoreKit 2 transaction (JWS): x5c chain to Apple Root CA G3, Apple OID markers, ES256 signature, bundle id, product id, expiry, and revocation.

```
iPhone ──(transaction JWS + messages)──▶ insight-chat edge function
                                          ├─ verify Apple JWS
                                          ├─ consume_insight_quota() in Postgres
                                          └─ stream Claude reply (SSE) ──▶ iPhone
```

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
| `ALLOW_XCODE_TRANSACTIONS` | unset | Set `true` only while testing with the local StoreKit config. Never in production. |

`--no-verify-jwt` is intentional: the function does its own authentication with the Apple-signed transaction.

## App Store

1. In App Store Connect, create the app with bundle id `com.blakeyoung.freecbt`.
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

Free CBT is a self-help tool. It is not a medical device and does not provide diagnosis or treatment. If you are in crisis, call or text 988 (US) or your local emergency number.
