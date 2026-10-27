#!/usr/bin/env bash
# Asks for the Slack app's client ID, client secret, and signing secret (secrets hidden), saves
# them to .env.local, and sets just those three on the cloud Convex deployment (no other keys
# from .env.local are copied). Values are never printed.
# Cloud only: Slack can't reach a local backend, so the keys are no use there.
set -euo pipefail
cd "$(dirname "$0")/.."

# A plain `bash` doesn't load nvm, so look for Node there (and in Homebrew) before asking anything.
if ! command -v node >/dev/null 2>&1; then
  export NVM_DIR="${NVM_DIR:-$HOME/.nvm}"
  if [ -s "$NVM_DIR/nvm.sh" ]; then set +u; . "$NVM_DIR/nvm.sh"; set -u; fi
  for d in /opt/homebrew/bin /usr/local/bin; do
    if ! command -v node >/dev/null 2>&1 && [ -x "$d/node" ]; then PATH="$d:$PATH"; fi
  done
fi
if ! command -v node >/dev/null 2>&1; then
  echo "Node isn't on PATH (and no nvm install was found). Open a shell where \`node -v\` works and run this again."
  exit 1
fi

printf "Slack Client ID: "
read -r ID
printf "Slack Client Secret (hidden): "
read -rs SECRET; echo
printf "Slack Signing Secret (hidden): "
read -rs SIGNING; echo
if [ -z "$ID" ] || [ -z "$SECRET" ] || [ -z "$SIGNING" ]; then echo "All three are needed."; exit 1; fi
touch .env.local
grep -v -e '^SLACK_CLIENT_ID=' -e '^SLACK_CLIENT_SECRET=' -e '^SLACK_SIGNING_SECRET=' .env.local > .env.local.tmp || true
mv .env.local.tmp .env.local
printf 'SLACK_CLIENT_ID=%s\nSLACK_CLIENT_SECRET=%s\nSLACK_SIGNING_SECRET=%s\n' "$ID" "$SECRET" "$SIGNING" >> .env.local
unset ID SECRET SIGNING
echo "Saved to .env.local."
node scripts/sync-env.mjs --cloud --only SLACK_CLIENT_ID,SLACK_CLIENT_SECRET,SLACK_SIGNING_SECRET
echo "Slack is available. Connect it in Taskeni → Settings → Integrations → Slack."
