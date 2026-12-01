#!/usr/bin/env bash
# Create a JSON key for the github-deployer service account (key mode, no Workload Identity).
# The key is written OUTSIDE the repo with owner-only permissions. Never commit it.
# Usage: bash scripts/create_key.sh [project-id]
set -euo pipefail
PROJECT_ID="${1:-$(gcloud config get-value project 2>/dev/null)}"
SA="github-deployer@${PROJECT_ID}.iam.gserviceaccount.com"
KEY="$HOME/gcp-keys/github-deployer-cicd-demo.json"
mkdir -p "$(dirname "$KEY")" && chmod 700 "$(dirname "$KEY")"
gcloud iam service-accounts keys create "$KEY" --iam-account "$SA" --project "$PROJECT_ID"
chmod 600 "$KEY"
cat <<OUT

Key saved to $KEY
Copy it to the clipboard and paste it into the GitHub Secret GCP_SA_KEY:
  pbcopy < "$KEY"
Then delete the local copy:
  rm "$KEY"
After class, scripts/cleanup_gcp.sh deletes the service account and all of its keys.
OUT
