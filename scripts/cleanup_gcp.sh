#!/usr/bin/env bash
# Delete everything setup_gcp.sh and the workflows created (run after the class).
# Usage: bash scripts/cleanup_gcp.sh [project-id] [region]
set -euo pipefail
PROJECT_ID="${1:-$(gcloud config get-value project 2>/dev/null)}"
REGION="${2:-us-central1}"
SA="github-deployer@${PROJECT_ID}.iam.gserviceaccount.com"
echo "This deletes the Cloud Run functions sales-api-dev/prod,"
echo "service account github-deployer and Workload Identity pool github-pool in ${PROJECT_ID}."
read -r -p "Type the project id to confirm: " CONFIRM
[ "$CONFIRM" = "$PROJECT_ID" ] || { echo "Cancelled."; exit 1; }
for FN in sales-api-dev sales-api-prod; do
  gcloud functions delete "$FN" --gen2 --region "$REGION" --project "$PROJECT_ID" --quiet || true
done
gcloud iam workload-identity-pools delete github-pool --location global --project "$PROJECT_ID" --quiet || true
for ROLE in roles/cloudfunctions.developer roles/run.admin roles/iam.serviceAccountUser; do
  gcloud projects remove-iam-policy-binding "$PROJECT_ID" --member "serviceAccount:$SA" --role "$ROLE" --condition=None --quiet >/dev/null || true
done
gcloud iam service-accounts delete "$SA" --project "$PROJECT_ID" --quiet || true
rm -f "$HOME/gcp-keys/github-deployer-cicd-demo.json"
echo "Cleanup finished. (Deleting the service account also revoked its JSON keys; remove the GCP_SA_KEY secret in GitHub too.)"
echo "The build images Google made for the functions stay in Artifact Registry repo gcf-artifacts; delete them in the console if you like."
