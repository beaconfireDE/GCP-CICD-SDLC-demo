#!/usr/bin/env bash
# One-time GCP setup so GitHub Actions can deploy Cloud Run functions.
# Default (key mode): APIs, deployer service account, build permissions; then run create_key.sh.
# USE_WIF=1: also sets up Workload Identity Federation (no JSON key; needs roles/iam.workloadIdentityPoolAdmin).
#
# Usage:  bash scripts/setup_gcp.sh <github-owner/repo> [project-id] [region]
#   e.g.  bash scripts/setup_gcp.sh beaconfireDE/GCP-CICD-SDLC-demo
#
# Creates (safe to re-run; existing resources are reused):
#   - APIs: Cloud Functions, Cloud Run, Cloud Build, Artifact Registry, IAM Credentials, STS
#   - Service account "github-deployer" (cloudfunctions.developer, run.admin, iam.serviceAccountUser)
#   - Build permission for the Compute Engine default service account (Cloud Build uses it to build the function)
#   - Optional (USE_WIF=1): Workload Identity pool "github-pool" + provider, limited to ONE GitHub repo.
#     Needs roles/iam.workloadIdentityPoolAdmin. Without it, use a key: scripts/create_key.sh
set -euo pipefail

REPO="${1:?Usage: setup_gcp.sh <github-owner/repo> [project-id] [region]}"
PROJECT_ID="${2:-$(gcloud config get-value project 2>/dev/null)}"
REGION="${3:-us-central1}"
SA_NAME="github-deployer"
SA="${SA_NAME}@${PROJECT_ID}.iam.gserviceaccount.com"
POOL="github-pool"
PROVIDER="github-provider"

retry() {
  # retry <cmd...>: new service accounts take a few seconds to propagate in IAM
  local n
  for n in 1 2 3 4 5 6; do "$@" && return 0; echo "  (waiting for IAM to propagate, retry $n/6)"; sleep 10; done
  return 1
}

echo "Project: $PROJECT_ID | Region: $REGION | GitHub repo: $REPO"
PROJECT_NUMBER=$(gcloud projects describe "$PROJECT_ID" --format='value(projectNumber)')

echo ">>> 1. Enable APIs"
gcloud services enable cloudfunctions.googleapis.com run.googleapis.com cloudbuild.googleapis.com \
  artifactregistry.googleapis.com iamcredentials.googleapis.com sts.googleapis.com --project "$PROJECT_ID"

echo ">>> 2. Deployer service account + roles"
gcloud iam service-accounts describe "$SA" --project "$PROJECT_ID" >/dev/null 2>&1 || \
  gcloud iam service-accounts create "$SA_NAME" --project "$PROJECT_ID" --display-name "GitHub Actions deployer"
for ROLE in roles/cloudfunctions.developer roles/run.admin roles/iam.serviceAccountUser; do
  retry gcloud projects add-iam-policy-binding "$PROJECT_ID" --member "serviceAccount:$SA" \
    --role "$ROLE" --condition=None --quiet >/dev/null
done

echo ">>> 3. Let Cloud Build build the function (it runs as the Compute Engine default service account)"
BUILD_SA="${PROJECT_NUMBER}-compute@developer.gserviceaccount.com"
retry gcloud projects add-iam-policy-binding "$PROJECT_ID" --member "serviceAccount:$BUILD_SA" \
  --role roles/cloudbuild.builds.builder --condition=None --quiet >/dev/null

if [ "${USE_WIF:-0}" != "1" ]; then
  cat <<OUT

Done (key mode). Next:
  1. bash scripts/create_key.sh            # creates ~/gcp-keys/github-deployer-cicd-demo.json
  2. GitHub -> Settings -> Secrets and variables -> Actions:
       Secrets   tab: GCP_SA_KEY     = <contents of that JSON file>
       Variables tab: GCP_PROJECT_ID = ${PROJECT_ID}
                      GCP_REGION     = ${REGION}
  3. Settings -> Environments: create "dev" and "prod"; on "prod" add yourself as a Required reviewer.
     Settings -> Rules -> Rulesets: protect main (PR required, status check "test", bypass = Repository admin).
OUT
  exit 0
fi

echo ">>> 4. Workload Identity Federation (GitHub OIDC -> GCP, no keys)"
gcloud iam workload-identity-pools describe "$POOL" --location global --project "$PROJECT_ID" >/dev/null 2>&1 || \
  gcloud iam workload-identity-pools create "$POOL" --location global --project "$PROJECT_ID" \
    --display-name "GitHub Actions"
gcloud iam workload-identity-pools providers describe "$PROVIDER" --workload-identity-pool "$POOL" \
  --location global --project "$PROJECT_ID" >/dev/null 2>&1 || \
  gcloud iam workload-identity-pools providers create-oidc "$PROVIDER" \
    --workload-identity-pool "$POOL" --location global --project "$PROJECT_ID" \
    --issuer-uri "https://token.actions.githubusercontent.com" \
    --attribute-mapping "google.subject=assertion.sub,attribute.repository=assertion.repository" \
    --attribute-condition "assertion.repository=='${REPO}'"
retry gcloud iam service-accounts add-iam-policy-binding "$SA" --project "$PROJECT_ID" \
  --role roles/iam.workloadIdentityUser \
  --member "principalSet://iam.googleapis.com/projects/${PROJECT_NUMBER}/locations/global/workloadIdentityPools/${POOL}/attribute.repository/${REPO}" \
  --quiet >/dev/null

cat <<OUT

Done. In GitHub: repo -> Settings -> Secrets and variables -> Actions -> "Variables" tab, add:

  GCP_PROJECT_ID = ${PROJECT_ID}
  GCP_REGION     = ${REGION}
  WIF_PROVIDER   = projects/${PROJECT_NUMBER}/locations/global/workloadIdentityPools/${POOL}/providers/${PROVIDER}
  DEPLOY_SA      = ${SA}

Then Settings -> Environments: create "dev" and "prod".
Switch the auth steps in deploy.yml / rollback.yml to workload_identity_provider + service_account.
OUT
