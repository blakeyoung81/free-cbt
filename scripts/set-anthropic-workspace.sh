#!/usr/bin/env bash
# Your Anthropic API key isn't scoped to a workspace, so every request must name one.
# Find the ID at https://platform.claude.com/settings/workspaces (it starts with wrkspc_).
set -euo pipefail
cd "$(dirname "$0")/.."

WORKSPACE_ID="${1:-}"
if [ -z "$WORKSPACE_ID" ]; then
  open "https://platform.claude.com/settings/workspaces" || true
  WORKSPACE_ID="$(osascript -e 'text returned of (display dialog "Paste your Anthropic workspace ID (starts with wrkspc_). Settings > Workspaces in the Claude Console." with title "Anthropic workspace" default answer "")' 2>/dev/null | tr -d '[:space:]')"
fi
[[ "$WORKSPACE_ID" == wrkspc_* ]] || { echo "That doesn't look like a workspace ID (should start with wrkspc_)."; exit 1; }

supabase secrets set "ANTHROPIC_WORKSPACE_ID=${WORKSPACE_ID}" --project-ref yycillqxfvpanihnfgvt
echo "Checking Insight backend..."
for attempt in 1 2 3 4 5 6; do
  result="$(curl -s "https://yycillqxfvpanihnfgvt.supabase.co/functions/v1/insight-chat?health=1" \
    -H "apikey: sb_publishable_ZQWMFvGuOZPSmIg6JhJIAg_N4vdxLOi")"
  if grep -q '"anthropic":"ok"' <<<"$result"; then echo "✓ Insight is live: $result"; exit 0; fi
  sleep 5
done
echo "Backend says: $result"
exit 1
