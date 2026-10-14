#!/usr/bin/env bash
# Asks for a Google AI Studio key (input hidden), saves it to .env.local, and copies it to the
# local and cloud Convex deployments. The key is never printed.
set -euo pipefail
cd "$(dirname "$0")/.."
printf "Paste your Gemini API key (from aistudio.google.com/apikey) and press Enter: "
read -rs KEY; echo
if [ -z "$KEY" ]; then echo "No key entered."; exit 1; fi
touch .env.local
grep -v '^GEMINI_API_KEY=' .env.local > .env.local.tmp || true
mv .env.local.tmp .env.local
printf 'GEMINI_API_KEY=%s\n' "$KEY" >> .env.local
unset KEY
echo "Saved to .env.local."
node scripts/sync-env.mjs
node scripts/sync-env.mjs --cloud
echo "AI is available. Turn it on in Taskeni → Settings → This workspace → AI helpers."
