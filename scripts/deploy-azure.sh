#!/usr/bin/env bash
# Zips app/ and deploys it to the Azure web app for the current Terraform workspace.
# Run from the repo root AFTER "terraform apply" succeeded in terraform/azure:
#   ./scripts/deploy-azure.sh
set -euo pipefail

cd "$(dirname "$0")/.."
rm -f app.zip
# package.json and server.js must be at the TOP of the zip, not inside an app/ folder.
(cd app && zip -r ../app.zip . -x "test.js")

RG=$(terraform -chdir=terraform/azure output -raw resource_group_name)
APP=$(terraform -chdir=terraform/azure output -raw web_app_name)
URL=$(terraform -chdir=terraform/azure output -raw web_app_url)

echo "Deploying app.zip to $APP in $RG ..."
az webapp deploy --resource-group "$RG" --name "$APP" --src-path app.zip --type zip

echo "Done. Open $URL (first load can take 30+ seconds)."
