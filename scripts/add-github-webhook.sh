#!/usr/bin/env bash
# Adds Taskeni's pull-request webhook to a GitHub repository.
# Get the URL and secret from Taskeni → Settings → Integrations → Connect GitHub (shown once).
#   bash scripts/add-github-webhook.sh [owner/repo]   (default: faisalibnislam/taskeni)
set -euo pipefail
REPO="${1:-faisalibnislam/taskeni}"
printf "Webhook URL from Taskeni (https://…/github/webhook?ws=…): "
read -r URL
printf "Webhook secret (input hidden): "
read -rs SECRET; echo
case "$URL" in https://*/github/webhook\?ws=*) ;; *) echo "That doesn't look like the Taskeni webhook URL."; exit 1;; esac
if [ -z "$SECRET" ]; then echo "No secret entered."; exit 1; fi
gh api "repos/$REPO/hooks" --method POST \
  -f name=web -F active=true -f "events[]=pull_request" \
  -f "config[url]=$URL" -f "config[content_type]=json" -f "config[secret]=$SECRET" -f "config[insecure_ssl]=0" \
  --jq '"Webhook \(.id) added to '"$REPO"'. GitHub sent a ping; check its delivery in the repo settings."'
unset SECRET
