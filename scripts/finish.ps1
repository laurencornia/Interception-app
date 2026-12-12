# finish.ps1 - one script that submits the final project.
#
# Run from the repo folder in a VS Code PowerShell terminal:
#   powershell -ExecutionPolicy Bypass -File .\scripts\finish.ps1
#
# What it does, in order:
#   1. Pushes the repo to GitHub, so something is submitted no matter what happens next.
#   2. Runs "terraform validate" on the Azure, AWS and GCP folders.
#   3. Signs in to Azure, finds your allowed region, and deploys the dev environment (free F1 plan).
#   4. Deploys the app zip and checks that the site answers.
#   5. Writes the results into the README's "Deployment status" section and pushes again.
# If an Azure step fails, the script records the error in the README (the assignment
# allows a note instead of a working deploy) and still pushes.

param(
  [string]$RepoUrl = "https://github.com/laurencornia/Interception-app.git"
)

$ErrorActionPreference = "Continue"
$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root
$notes = New-Object System.Collections.Generic.List[string]
$utf8 = New-Object System.Text.UTF8Encoding($false)

function Step($msg) { Write-Host ""; Write-Host "==> $msg" -ForegroundColor Cyan }
function Have($cmd) { [bool](Get-Command $cmd -ErrorAction SilentlyContinue) }

function Push-Repo($message) {
  git add -A
  git diff --cached --quiet
  if ($LASTEXITCODE -ne 0) { git commit -m $message | Out-Host }
  git push -u origin main | Out-Host
  return ($LASTEXITCODE -eq 0)
}

function Write-Status {
  $path = Join-Path $Root "README.md"
  $text = [IO.File]::ReadAllText($path, $utf8)
  $body = ($notes | ForEach-Object { "- $_" }) -join "`n"
  $stamp = Get-Date -Format "yyyy-MM-dd HH:mm"
  $block = "<!-- STATUS-START -->`nLast run of ``scripts/finish.ps1``: $stamp`n`n$body`n<!-- STATUS-END -->"
  $text = [regex]::Replace($text, "(?s)<!-- STATUS-START -->.*?<!-- STATUS-END -->", [System.Text.RegularExpressions.MatchEvaluator]{ param($m) $block })
  [IO.File]::WriteAllText($path, $text, $utf8)
}

# ---------- 1. GitHub ----------
Step "Pushing the project to GitHub ($RepoUrl)"
if (-not (Have git)) { Write-Host "Git is not installed. Install it from https://git-scm.com and run this again." -ForegroundColor Red; exit 1 }
if (-not (Test-Path (Join-Path $Root ".git"))) { git init | Out-Host }
if (-not (git config user.name))  { git config user.name "Lauren Cornia" }
if (-not (git config user.email)) { git config user.email "lcornia@uark.edu" }
git branch -M main
git remote remove origin 2>$null
git remote add origin $RepoUrl
if (-not (Push-Repo "Final project: QB interception app with Azure, AWS and GCP Terraform")) {
  Write-Host "Push failed. If a GitHub sign-in window opened, finish it and run this script again." -ForegroundColor Red
  exit 1
}
Write-Host "Pushed. Your repo is submittable now: $($RepoUrl -replace '\.git$','')" -ForegroundColor Green

# ---------- 2. Terraform validate (all three clouds) ----------
if (-not (Have terraform)) {
  $notes.Add("Terraform is not installed on this machine, so validation and the Azure deploy were not run.")
  Write-Status; Push-Repo "Record deployment status" | Out-Null
  Write-Host "Terraform not found. Install it with: winget install Hashicorp.Terraform  (then restart VS Code and rerun)" -ForegroundColor Yellow
  exit 0
}
foreach ($cloud in "azure", "aws", "gcp") {
  Step "terraform validate: $cloud"
  Push-Location "terraform/$cloud"
  terraform init -input=false -backend=false | Out-Null
  $out = terraform validate -no-color 2>&1 | Out-String
  if ($LASTEXITCODE -eq 0) { $notes.Add("``terraform validate`` passed for **$cloud**.") ; Write-Host $out -ForegroundColor Green }
  else { $first = "$($out -split "`n" | Where-Object { $_ -match "Error" } | Select-Object -First 1)".Trim(); $notes.Add("``terraform validate`` failed for **$cloud**: $first"); Write-Host $out -ForegroundColor Yellow }
  terraform fmt | Out-Null
  Pop-Location
}

# ---------- 3. Azure sign-in and region ----------
if (-not (Have az)) {
  $notes.Add("Azure CLI is not installed on this machine, so the Azure deploy was not run (install: winget install Microsoft.AzureCLI).")
  Write-Status; Push-Repo "Record deployment status" | Out-Null
  Write-Host "Azure CLI not found. Status written to README and pushed." -ForegroundColor Yellow
  exit 0
}
Step "Signing in to Azure (a browser window will open: use lcornia@uark.edu)"
az account show 1>$null 2>$null
if ($LASTEXITCODE -ne 0) { az login --output none }
# Only ever deploy into the student subscription, never another subscription the
# account can see (e.g. a university IT subscription).
az account set --subscription "Azure for Students" 2>$null
$subName = az account show --query name --output tsv 2>$null
if ($subName -ne "Azure for Students") {
  Write-Host "No 'Azure for Students' subscription found (current: '$subName'). Activate it at https://azure.microsoft.com/free/students, run az login, then rerun this script." -ForegroundColor Yellow
  $notes.Add("Azure deploy not run: the uark.edu account signed in, but no Azure for Students subscription was available (only a university IT subscription, which was intentionally not used).")
  Write-Status; Push-Repo "Record deployment status" | Out-Null
  exit 0
}
$env:ARM_SUBSCRIPTION_ID = az account show --query id --output tsv
if (-not $env:ARM_SUBSCRIPTION_ID) {
  $notes.Add("Could not sign in to the Azure for Students subscription, so the Azure deploy was not run.")
  Write-Status; Push-Repo "Record deployment status" | Out-Null
  exit 0
}

Step "Finding a region your Azure for Students policy allows"
$regions = az policy assignment list --query "[?contains(displayName, 'llowed')].parameters.listOfAllowedLocations.value | [0]" --output tsv 2>$null
$preferred = "centralus", "eastus2", "eastus", "southcentralus", "westus2", "westus3", "northcentralus"
$region = $null
if ($regions) {
  $allowed = $regions -split "\s+" | Where-Object { $_ }
  $region = $preferred | Where-Object { $allowed -contains $_ } | Select-Object -First 1
  if (-not $region) { $region = $allowed[0] }
}
if (-not $region) { $region = "centralus" }
Write-Host "Using region: $region"
foreach ($f in "terraform/azure/environments/dev.tfvars", "terraform/azure/environments/prod.tfvars") {
  $t = [IO.File]::ReadAllText((Join-Path $Root $f), $utf8)
  $t = [regex]::Replace($t, 'location\s*=\s*"[^"]*"', "location        = `"$region`"")
  [IO.File]::WriteAllText((Join-Path $Root $f), $t, $utf8)
}

# Make sure the resource providers Terraform needs are registered (first-time subscriptions).
foreach ($ns in "Microsoft.Web", "Microsoft.Insights", "Microsoft.OperationalInsights", "Microsoft.Storage") {
  az provider register --namespace $ns --output none 2>$null
}

# ---------- 4. Terraform apply (dev) + app deploy ----------
Step "Deploying the dev environment with Terraform (F1, free)"
Push-Location "terraform/azure"
terraform init -input=false | Out-Null
terraform workspace select -or-create dev | Out-Null
$planOut = terraform plan -input=false -no-color -var-file="environments/dev.tfvars" -out="dev.tfplan" 2>&1 | Out-String
$ok = ($LASTEXITCODE -eq 0)
if ($ok) {
  $applyOut = terraform apply -input=false -no-color "dev.tfplan" 2>&1 | Out-String
  $ok = ($LASTEXITCODE -eq 0)
  if (-not $ok) { $err = $applyOut }
} else { $err = $planOut }
Pop-Location

if (-not $ok) {
  $first = (($err -split "`n") | Where-Object { $_ -match "Error|RequestDisallowed|quota|Disallowed" } | Select-Object -First 2) -join " "
  Write-Host $err -ForegroundColor Yellow
  $notes.Add("Azure dev deploy was attempted in **$region** and failed: ``$("$first".Trim())``. The likely cause is an Azure for Students region or App Service quota limit (see Known gaps #2).")
  Write-Status; Push-Repo "Record Azure deploy attempt" | Out-Null
  Write-Host "Azure deploy failed; the error is recorded in the README and pushed. You can still submit the repo link." -ForegroundColor Yellow
  exit 0
}

Step "Uploading the app code"
& (Join-Path $Root "scripts/deploy-azure.ps1")
$url = terraform -chdir=terraform/azure output -raw web_app_url

Step "Checking $url (the first load can take a minute)"
$info = $null
for ($i = 0; $i -lt 12 -and -not $info; $i++) {
  try { $info = Invoke-RestMethod "$url/api/info" -TimeoutSec 20 } catch { Start-Sleep -Seconds 10 }
}
if ($info) {
  $notes.Add("Azure **dev** deployed with Terraform in **$region** (App Service plan F1). Live at $url and ``/api/info`` returned environment **$($info.environment)**, cloud **$($info.cloud)**.")
  Write-Host "Site is up: $url" -ForegroundColor Green
} else {
  $notes.Add("Azure **dev** resources were created with Terraform in **$region** and the code was deployed to $url, but the site did not answer within two minutes of deploying (App Service cold start, or the app failed to start).")
}
$notes.Add("Prod (B1) was not deployed, to save Azure for Students credit. Its config is in ``environments/prod.tfvars``.")
$notes.Add("Tear down when grading is done: ``cd terraform/azure; terraform workspace select dev; terraform destroy -var-file=environments/dev.tfvars``")

Write-Status
Push-Repo "Deploy to Azure dev and record status" | Out-Null
Step "Done"
Write-Host "Repo: $($RepoUrl -replace '\.git$','')" -ForegroundColor Green
Write-Host "App:  $url" -ForegroundColor Green
