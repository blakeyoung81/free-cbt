#!/usr/bin/env bash
# Good Thoughts one-time setup.
#
# Walks you through everything that needs your accounts and keys:
#   1. Supabase: log in, link, push the database migration
#   2. Anthropic: paste your API key (stored as a Supabase secret, never in the repo)
#   3. Deploy the insight-chat edge function and smoke test it
#   4. RevenueCat: paste a v2 secret key, auto-create app/products/entitlement/offering,
#      and write the public SDK key into the app
#   5. App Store Connect: create the subscription (guided)
#   6. Privacy policy hosting on GitHub Pages (optional)
#   7. Build a new archive and open it in Xcode for upload
#
# Keys are entered in macOS pop-up dialogs (hidden input), passed to tools through
# temporary files readable only by you, and deleted immediately. Safe to re-run.
#
# Usage:  ./scripts/setup.sh

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

PROJECT_REF="yycillqxfvpanihnfgvt"
SUPABASE_URL="https://${PROJECT_REF}.supabase.co"
PUBLISHABLE_KEY="$(sed -n 's/.*supabasePublishableKey = "\(.*\)".*/\1/p' FreeCBT/App/AppConfig.swift)"
ASC_APP_ID="6811934468"

BOLD=$'\033[1m'; GREEN=$'\033[32m'; YELLOW=$'\033[33m'; RED=$'\033[31m'; DIM=$'\033[2m'; RESET=$'\033[0m'

TMP_FILES=()
cleanup() { for f in "${TMP_FILES[@]:-}"; do [ -n "$f" ] && rm -f "$f"; done; }
trap cleanup EXIT

secure_tmp() {
  local f
  f="$(mktemp -t goodthoughts)"
  chmod 600 "$f"
  TMP_FILES+=("$f")
  echo "$f"
}

step() { printf "\n%s==> %s%s\n" "$BOLD" "$1" "$RESET"; }
ok() { printf "%s  ✓ %s%s\n" "$GREEN" "$1" "$RESET"; }
warn() { printf "%s  ! %s%s\n" "$YELLOW" "$1" "$RESET"; }
fail() { printf "%s  ✗ %s%s\n" "$RED" "$1" "$RESET"; }
note() { printf "%s    %s%s\n" "$DIM" "$1" "$RESET"; }

confirm() {
  local reply
  read -r -p "  $1 [Y/n] " reply </dev/tty || reply=""
  [[ -z "$reply" || "$reply" =~ ^[Yy] ]]
}

# ONLY_STEPS="2 4" limits which numbered steps run (default: all).
wants() { [ -z "${ONLY_STEPS:-}" ] || [[ " ${ONLY_STEPS} " == *" $1 "* ]]; }

pause() { read -r -p "  Press Return when you're done... " _ </dev/tty || true; }

# Pops up a macOS dialog with hidden input. Prints the value (empty if skipped).
ask_secret() {
  local title="$1" message="$2" answer=""
  if command -v osascript >/dev/null 2>&1; then
    answer="$(osascript \
      -e 'on run argv' \
      -e 'try' \
      -e 'set r to display dialog (item 2 of argv) with title (item 1 of argv) default answer "" with hidden answer buttons {"Skip", "Save"} default button "Save" with icon note' \
      -e 'if button returned of r is "Skip" then return ""' \
      -e 'return text returned of r' \
      -e 'on error' \
      -e 'return ""' \
      -e 'end try' \
      -e 'end run' \
      "$title" "$message" 2>/dev/null)" || answer=""
  else
    read -r -s -p "  $message: " answer </dev/tty || answer=""
    echo
  fi
  # trim whitespace and newlines
  answer="$(printf '%s' "$answer" | tr -d '[:space:]')"
  printf '%s' "$answer"
}

ensure_tool() {
  local cmd="$1" formula="$2"
  if ! command -v "$cmd" >/dev/null 2>&1; then
    warn "$cmd not found. Installing with Homebrew..."
    brew install "$formula"
  fi
  ok "$cmd $("$cmd" --version 2>/dev/null | head -1)"
}

printf "%sGood Thoughts setup%s\n" "$BOLD" "$RESET"
note "Each step asks before doing anything. You can skip steps and re-run later."

# ---------------------------------------------------------------------------
step "0. Checking tools"
command -v brew >/dev/null 2>&1 || { fail "Homebrew is required: https://brew.sh"; exit 1; }
ensure_tool supabase supabase/tap/supabase
ensure_tool xcodegen xcodegen
ensure_tool gh gh
command -v python3 >/dev/null 2>&1 || { fail "python3 is required"; exit 1; }
ok "python3"

# ---------------------------------------------------------------------------
step "1. Supabase database"
if wants 1 && confirm "Log in to Supabase, link project ${PROJECT_REF}, and push the database migration?"; then
  if ! supabase projects list >/dev/null 2>&1; then
    note "A browser window will open to log in to Supabase."
    supabase login
  fi
  ok "Logged in to Supabase"

  DB_PASSWORD="$(ask_secret "Supabase database password" "Paste your Supabase database password (Project Settings > Database). Click Skip if you don't have it and the CLI will ask in the terminal.")"
  if [ -n "$DB_PASSWORD" ]; then export SUPABASE_DB_PASSWORD="$DB_PASSWORD"; fi

  (cd supabase/.. && supabase link --project-ref "$PROJECT_REF")
  ok "Linked to ${PROJECT_REF}"
  supabase db push --linked
  ok "Database migration applied"
  unset SUPABASE_DB_PASSWORD DB_PASSWORD
fi

# ---------------------------------------------------------------------------
step "2. Anthropic API key (powers Insight chat and weekly reflections)"
if wants 2 && confirm "Add your Anthropic API key to Supabase secrets?"; then
  ANTHROPIC_KEY="$(ask_secret "Anthropic API key" "Paste your Anthropic API key (starts with sk-ant-). It is stored only as a Supabase secret.")"
  if [ -z "$ANTHROPIC_KEY" ]; then
    warn "Skipped. Insight AI features won't work until a key is set."
  else
    header_file="$(secure_tmp)"
    printf 'x-api-key: %s\nanthropic-version: 2023-06-01\n' "$ANTHROPIC_KEY" > "$header_file"
    status="$(curl -s -o /dev/null -w '%{http_code}' -H @"$header_file" https://api.anthropic.com/v1/models || echo 000)"
    rm -f "$header_file"
    if [ "$status" = "200" ]; then
      ok "Key verified with Anthropic"
    else
      warn "Anthropic returned HTTP ${status} for this key. Saving it anyway; double-check it if Insight fails."
    fi

    env_file="$(secure_tmp)"
    printf 'ANTHROPIC_API_KEY=%s\n' "$ANTHROPIC_KEY" > "$env_file"
    supabase secrets set --env-file "$env_file" --project-ref "$PROJECT_REF"
    rm -f "$env_file"
    unset ANTHROPIC_KEY
    ok "ANTHROPIC_API_KEY saved to Supabase"
    note "Checking the live Insight backend picks up the key..."
    for attempt in 1 2 3 4 5 6; do
      probe="$(curl -s -o /dev/null -w '%{http_code}' -X POST "${SUPABASE_URL}/functions/v1/insight-chat" \
        -H "apikey: ${PUBLISHABLE_KEY}" -H "Content-Type: application/json" \
        -d '{"messages":[{"role":"user","content":"hello"}]}' || echo 000)"
      [ "$probe" = "401" ] && break
      sleep 5
    done
    if [ "$probe" = "401" ]; then ok "Insight backend is live and configured"; else warn "Backend returned HTTP ${probe}. It can take a minute; re-run later to check."; fi
  fi
fi

# ---------------------------------------------------------------------------
step "3. Deploy the insight-chat edge function"
if wants 3 && confirm "Deploy insight-chat to Supabase?"; then
  supabase functions deploy insight-chat --project-ref "$PROJECT_REF" --no-verify-jwt --use-api
  ok "Function deployed"

  note "Smoke testing (expecting 'subscription required', which proves it's live and configured)..."
  response_file="$(secure_tmp)"
  status="$(curl -s -o "$response_file" -w '%{http_code}' -X POST "${SUPABASE_URL}/functions/v1/insight-chat" \
    -H "apikey: ${PUBLISHABLE_KEY}" -H "Content-Type: application/json" \
    -d '{"messages":[{"role":"user","content":"hello"}]}' || echo 000)"
  body="$(cat "$response_file")"
  case "$status" in
    401|402) ok "Function is live and the Anthropic key is configured (HTTP ${status})" ;;
    503) if grep -q not_configured <<<"$body"; then warn "Function is live but ANTHROPIC_API_KEY is missing. Re-run step 2."; else warn "HTTP 503: ${body}"; fi ;;
    404) fail "Function not found. Check the deploy output above." ;;
    *) warn "Unexpected HTTP ${status}: ${body}" ;;
  esac
fi

# ---------------------------------------------------------------------------
step "4. RevenueCat subscriptions"
if wants 4 && confirm "Connect RevenueCat (creates the app, product, entitlement, and offering for you)?"; then
  note "In RevenueCat:"
  note "  a) Create a project named \"Good Thoughts\" if you don't have one."
  note "  b) Project settings > API keys > + New secret API key"
  note "     Version: V2 (not V1!). Permissions: Project configuration > Read & write."
  if confirm "Open the RevenueCat dashboard now?"; then open "https://app.revenuecat.com/"; fi
  pause

  RC_KEY="$(ask_secret "RevenueCat secret key" "Paste your RevenueCat V2 secret API key (starts with sk_). It's only used on this Mac to configure your project and isn't saved.")"
  if [ -z "$RC_KEY" ]; then
    warn "Skipped RevenueCat. The app keeps using StoreKit directly."
  else
    ANNUAL=""
    if confirm "Also offer a yearly plan (com.blakeyoung.freecbt.insight.annual)?"; then ANNUAL="com.blakeyoung.freecbt.insight.annual"; fi

    result_file="$(secure_tmp)"
    if RC_SECRET_KEY="$RC_KEY" ANNUAL_PRODUCT_ID="$ANNUAL" python3 scripts/revenuecat_setup.py > "$result_file"; then
      unset RC_KEY
      PUBLIC_KEY="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["public_api_key"])' "$result_file")"
      RC_PROJECT="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["project_id"])' "$result_file")"
      RC_APP="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["app_id"])' "$result_file")"
      python3 - "$PUBLIC_KEY" <<'PY'
import re, sys
path = "FreeCBT/App/AppConfig.swift"
source = open(path).read()
updated = re.sub(r'static let revenueCatAPIKey = ".*"', f'static let revenueCatAPIKey = "{sys.argv[1]}"', source)
open(path, "w").write(updated)
PY
      ok "RevenueCat configured. Public SDK key written to AppConfig.swift"
      note "Last step in RevenueCat: connect App Store Connect so purchases validate."
      note "  App settings > In-App Purchase Key: upload a .p8 key from App Store Connect"
      note "  (Users and Access > Integrations > In-App Purchase), with its Key ID and Issuer ID."
      if confirm "Open the RevenueCat app settings page?"; then
        open "https://app.revenuecat.com/projects/${RC_PROJECT}/apps/${RC_APP}"
      fi
      pause
    else
      unset RC_KEY
      fail "RevenueCat setup failed (see message above). You can re-run this step."
    fi
  fi
fi

# ---------------------------------------------------------------------------
step "5. App Store Connect subscription"
if wants 5 && confirm "Walk through creating the Insight subscription in App Store Connect?"; then
  note "In App Store Connect > Good Thoughts (currently named \"CBT Mood Therapy\"):"
  note "  1. App Information: rename to \"Good Thoughts: CBT Journal\"."
  note "  2. Monetization > Subscriptions > + Subscription Group: \"AI Insight\"."
  note "  3. + Subscription: Reference name \"Insight Monthly\","
  note "     Product ID com.blakeyoung.freecbt.insight.monthly, Duration 1 month, Price \$9.99."
  note "     Display name \"Insight Monthly\", description \"AI-guided CBT sessions and mood patterns.\""
  note "  4. (Optional) Yearly: com.blakeyoung.freecbt.insight.annual, 1 year."
  note "  5. Add a review screenshot of the Insight paywall."
  if confirm "Open App Store Connect now?"; then open "https://appstoreconnect.apple.com/apps/${ASC_APP_ID}/distribution/subscriptions"; fi
  pause
  ok "App Store Connect step done"
fi

# ---------------------------------------------------------------------------
step "6. Privacy policy"
ok "Hosted at https://blakeyoung81.github.io/good-thoughts/privacy.html (repo blakeyoung81/good-thoughts)"
note "Edit docs/privacy.html here, then copy it to that repo to update the live page."

# ---------------------------------------------------------------------------
step "7. Build a new App Store archive"
if wants 7 && confirm "Bump the build number, archive, and open it in Xcode for upload?"; then
  python3 - <<'PY'
import re
path = "project.yml"
source = open(path).read()
match = re.search(r'CURRENT_PROJECT_VERSION: "(\d+)"', source)
build = int(match.group(1)) + 1
open(path, "w").write(source.replace(match.group(0), f'CURRENT_PROJECT_VERSION: "{build}"'))
print(f"  Build number is now {build}")
PY
  xcodegen generate
  rm -rf build/FreeCBT.xcarchive
  note "Archiving (this takes a few minutes; approve any keychain prompt)..."
  if xcodebuild -project FreeCBT.xcodeproj -scheme FreeCBT -configuration Release \
      -destination 'generic/platform=iOS' -archivePath build/FreeCBT.xcarchive \
      -allowProvisioningUpdates archive > build/archive.log 2>&1; then
    ok "Archive built"
    open build/FreeCBT.xcarchive
    note "In Xcode Organizer: Distribute App > App Store Connect > Upload."
  else
    fail "Archive failed. See build/archive.log"
  fi
fi

# ---------------------------------------------------------------------------
if [ -n "$(git status --porcelain)" ] && confirm "Commit and push the config changes to GitHub?"; then
  git add -A
  git commit -q -m "Configure RevenueCat and bump build number"
  git push -q
  ok "Pushed to GitHub"
fi

printf "\n%sAll done.%s Re-run ./scripts/setup.sh any time to repeat a step.\n" "$BOLD" "$RESET"
