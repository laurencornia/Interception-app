# Windows/PowerShell version of deploy-azure.sh.
# Run from the repo root AFTER "terraform apply" succeeded in terraform\azure:
#   .\scripts\deploy-azure.ps1
$ErrorActionPreference = "Stop"
Set-Location (Join-Path $PSScriptRoot "..")

if (Test-Path app.zip) { Remove-Item app.zip }
# package.json and server.js must be at the TOP of the zip, not inside an app\ folder.
# Use Windows' built-in tar (forward-slash paths) when available; PowerShell 5's
# Compress-Archive can write backslash paths that Linux App Service won't unpack.
if (Get-Command tar -ErrorAction SilentlyContinue) {
  tar -a -c -f app.zip -C app server.js package.json public
} else {
  Compress-Archive -Path app\server.js, app\package.json, app\public -DestinationPath app.zip -Force
}

$rg  = terraform -chdir=terraform/azure output -raw resource_group_name
$app = terraform -chdir=terraform/azure output -raw web_app_name
$url = terraform -chdir=terraform/azure output -raw web_app_url

Write-Host "Deploying app.zip to $app in $rg ..."
az webapp deploy --resource-group $rg --name $app --src-path app.zip --type zip

Write-Host "Done. Open $url (first load can take 30+ seconds)."
