# App Store listing

**Name:** Good Thoughts: CBT Journal
**Home screen name:** Good Thoughts
**Subtitle:** Mood tracker and thought diary
**Category:** Health & Fitness
**Age rating:** Answer "Medical/Treatment Information: Infrequent/Mild" in the questionnaire (usually results in 12+)
**Bundle ID:** com.blakeyoung.freecbt
**SKU:** FREECBT001
**Price:** Free, with in-app subscription

## Promotional text (170)
Meet Buddy. Every CBT tool is free, with on-device Apple Intelligence helpers. Want more? Insight adds AI guidance and mood patterns.

## Description
Good Thoughts helps you work through anxious, low, or stuck moments using cognitive behavioral therapy (CBT), one of the most researched approaches for managing difficult thoughts and feelings.

Buddy, your friendly thought detective, guides you through every step. Every CBT tool in the app is free, with no account and no ads. Your journal stays on your iPhone.

THOUGHT RECORDS
Catch a thought, check it against the evidence, and find a more balanced view. The guided 8-step flow shows you how much your belief and emotions shifted.

THINKING TRAPS
Learn the 12 common patterns, like catastrophizing and mind reading, with real examples and questions to challenge each one.

MOOD CHECK-INS AND TRENDS
Log how you feel in seconds. Charts show your mood over time and the thinking traps you fall into most.

ACTIVITY PLANNER
Low mood makes it hard to start things. Plan small activities, then compare how much you expected to enjoy them with how it actually went.

DAILY NUDGES FROM BUDDY
Optional reminders to move your body and a daily healthy-thinking tip, like self-compassion or catching "should" statements.

CALM YOUR BODY
Guided box breathing, long exhale breathing, and 5-4-3-2-1 grounding for moments when everything feels like too much.

SMART HELP, ON YOUR DEVICE
On iPhones with Apple Intelligence, Buddy can suggest thinking traps, draft balanced thoughts, and help you name a feeling. It all runs privately on your device.

PRIVATE BY DESIGN
No account. No ads. No tracking. Lock the app with Face ID, export your data, or erase it anytime.

INSIGHT SUBSCRIPTION
- Talk it through: an AI guide walks you through CBT techniques one gentle question at a time
- Weekly reflections: a kind, written look back at your week with one idea to try
- Mood patterns: tag sleep, exercise, and more to see what lifts your mood, plus time-of-day trends and full history
- Share a thought record and go deeper together
Insight conversations and reflections are saved only on your phone.

Insight is $9.99/month and renews automatically unless canceled at least 24 hours before the end of the period. Manage or cancel in your App Store account settings.

Good Thoughts is a self-help tool, not a replacement for professional care, and it does not diagnose or treat any condition. If you're in crisis, call or text 988 in the US or contact your local emergency number.

Terms of Use: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
Privacy Policy: https://blakeyoung81.github.io/good-thoughts/privacy.html

## Keywords (100)
cbt,anxiety,thought record,journal,mood tracker,therapy,mental health,breathing,depression,stress

## URLs
- Support: https://blakeyoung81.github.io/good-thoughts/support.html
- Privacy: https://blakeyoung81.github.io/good-thoughts/privacy.html

## In-app purchase
- Type: Auto-renewable subscription
- Group: AI Insight
- Reference name: Insight Monthly
- Product ID: com.blakeyoung.freecbt.insight.monthly
- Duration: 1 month
- Price: $9.99 (Tier equivalent)
- Display name: Insight Monthly
- Description: AI-guided CBT sessions for what's on your mind.
- Review screenshot: the Insight paywall

## App Privacy (nutrition label)
- Purchases > Purchase History: App Functionality, not linked to identity, not used for tracking (RevenueCat)
- Identifiers > User ID: App Functionality, not linked to identity, not used for tracking (RevenueCat anonymous app user id)
- Journal data stays on device. Insight messages and reflection summaries are processed to generate a reply and not retained. Apple Intelligence features run on-device.

## Review notes
Good Thoughts is a self-help CBT journal. All core features work offline with no account.
Insight (the subscription) sends the current conversation to our Supabase edge function, which verifies the StoreKit transaction and streams a reply from Anthropic's Claude. Messages are not stored server-side.
Apple Intelligence helpers (iOS 26+) run on-device via the Foundation Models framework and are skipped when crisis language is detected.
Safety: crisis resources (988, Crisis Text Line, 911) are available from the Today and Tools tabs and inside every Insight session; crisis language shows an in-chat banner, and the AI is instructed to prioritize safety and refer to crisis services.
To test Insight, subscribe using a Sandbox Apple ID.
