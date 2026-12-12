# Who Throws a Pick This Weekend? (QB Interception Odds)

**Final Project: Cloud Application and Multi-Cloud Terraform**
**Author:** Lauren Cornia, University of Arkansas
<!-- If you worked in a group, list everyone here: Name 1, Name 2, ... -->

A small Node.js web app that ranks every projected starting NFL quarterback in this weekend's games (Week 15, Dec 13-14, 2026) by his chance of throwing at least one interception. The repo deploys the app to Azure with Terraform, and includes Terraform for the same deployment on AWS and GCP.

| Item required by the assignment | Where it is |
|---|---|
| 1. App source code | [`app/`](app/) |
| 2. Terraform for Azure (deployed) | [`terraform/azure/`](terraform/azure/) |
| 3. Terraform for AWS (written, not deployed) | [`terraform/aws/`](terraform/aws/) |
| 4. Terraform for GCP (written, not deployed) | [`terraform/gcp/`](terraform/gcp/) |
| 5. README and commented code | This file. Every `.tf` and `.js` file has comments. |

---

## Repository layout

```
.
├── app/                      Node.js 22 app with no npm dependencies
│   ├── server.js             HTTP server: page, /api/picks, /api/info, /health
│   ├── package.json          "npm start" runs node server.js
│   ├── test.js               model checks ("npm test")
│   └── public/
│       ├── index.html        the ranking page
│       └── model.js          weekend data + interception model, shared by the page and the API
├── terraform/
│   ├── azure/                App Service (Linux, Node 22), App Insights, Log Analytics, Storage
│   ├── aws/                  Elastic Beanstalk (Node 22), S3, IAM, CloudWatch Logs
│   └── gcp/                  App Engine Standard (nodejs22), Cloud Storage, Cloud Logging
│       (each has providers.tf, variables.tf, main.tf, outputs.tf, environments/dev|prod.tfvars)
├── scripts/
│   ├── deploy-azure.sh       zips app/ and runs az webapp deploy (Bash / macOS)
│   ├── deploy-azure.ps1      the same for PowerShell (Windows)
│   └── finish.ps1            one-shot: push, validate all three clouds, deploy Azure dev, record status
└── .gitignore                keeps state, plans, .terraform/ and zips out of Git
```

## The app

| Route | What it returns |
|---|---|
| `/` | The ranking page. Sliders change the model, and you can filter by game. |
| `/api/picks?defenseWeight=0.5&priorAttempts=150` | The same ranking as JSON |
| `/api/info` | `{ environment, cloud }`, set by Terraform. The page footer shows it, which proves which cloud and environment served the page. |
| `/health` | `{ "status": "ok" }`, used by the cloud health checks |

**Design choice:** the server uses only Node's built-in `http` module, with no npm packages. The same zip therefore runs unchanged on all three clouds, with no build step and nothing that can break during `npm install`. Each platform passes the port in the `PORT` environment variable.

### The model (`app/public/model.js`)

1. **QB interception rate:** season INTs ÷ attempts, blended with the league rate (about 2.1%) using a prior of 150 attempts. A backup with one bad start doesn't jump to the top just because of a tiny sample.
2. **Opponent defense:** the opponent's season interceptions ÷ the league average (about 9 per team). That ratio is pulled halfway toward 1.0 (defense weight 0.5).
3. **Expected interceptions this game:** λ = attempts per game × rate × defense factor.
4. **Chance of at least one interception:** interceptions are rare, roughly independent events, so they're modeled as Poisson: P = 1 − e^(−λ).

**Data** (as of Thu Dec 10, 2026): QB season stats from CBS Sports, team defense interceptions from NFL.com, projected starters and injury tags from statz.ai depth charts, and the schedule from SportRadar. Seven QBs have only a few starts and no attempt totals in those sources (Dalton, Sanders, McCord, Richardson, Milton, Mendoza, Rudolph). Their attempts are estimated at 30 per start and flagged *est.* on the page. Spencer Rattler (starting for the injured Tyler Shough) has no 2026 attempts, so he gets the league rate.

Run it locally:

```bash
cd app
npm test        # model checks
npm start       # http://localhost:8080
```

To update it for a later week, edit the `QBS`, `GAMES` and `DEF_INT` objects at the top of `model.js` and redeploy.

---

## Deploying to Azure (Azure for Students)

**Shortcut:** `powershell -ExecutionPolicy Bypass -File .\scripts\finish.ps1` runs all of this, writes the result into the Deployment status section below, and pushes it.

These steps follow the class guides (`terraform-azure-webapp-guide.md` and `azure-for-students-cli-deploy.md`).

### 1. Sign in and pick the subscription
```bash
az login                                    # or: az login --use-device-code
az account set --subscription "Azure for Students"
export ARM_SUBSCRIPTION_ID=$(az account show --query id --output tsv)
# PowerShell: $env:ARM_SUBSCRIPTION_ID = az account show --query id --output tsv
```

### 2. Set an allowed region
Azure for Students allows only a few regions, and the list is different for each student. Find yours in the portal under **Policy → Assignments → "Allowed resource deployment regions"**. Then put the short name (e.g. `eastus2`) in **both** `terraform/azure/environments/dev.tfvars` and `prod.tfvars`.

### 3. Deploy dev
```bash
cd terraform/azure
terraform init
terraform workspace select -or-create dev
terraform plan  -var-file="environments/dev.tfvars" -out="dev.tfplan"
terraform apply "dev.tfplan"
cd ../..
./scripts/deploy-azure.sh                    # PowerShell: .\scripts\deploy-azure.ps1
```
Open `web_app_url`. The footer should read **Environment: dev · Cloud: azure**.

### 4. Promote to prod (optional; B1 bills hourly)
```bash
cd terraform/azure
terraform workspace select -or-create prod
terraform plan  -var-file="environments/prod.tfvars" -out="prod.tfplan"
terraform apply "prod.tfplan"
cd ../.. && ./scripts/deploy-azure.sh
```

### 5. Tear down (to save credit)
```bash
cd terraform/azure
terraform workspace select prod && terraform destroy -var-file="environments/prod.tfvars"
terraform workspace select dev  && terraform destroy -var-file="environments/dev.tfvars"
# If state was lost: az group delete --name rg-qbint-dev --yes   (and rg-qbint-prod)
```

### What the Azure Terraform creates

| Resource | Name pattern | Why |
|---|---|---|
| Resource group | `rg-qbint-<env>` | Holds everything for one environment. A **precondition** fails the plan if the Terraform workspace doesn't match the tfvars environment. |
| Log Analytics workspace | `log-qbint-<env>-<suffix>` | Stores logs and telemetry (30-day retention) |
| Application Insights | `appi-qbint-<env>-<suffix>` | Request and error monitoring, wired to the app by connection string |
| App Service plan (Linux) | `asp-qbint-<env>` | **F1** (free) for dev, **B1** for prod. Always On is enabled only when not F1, because F1 doesn't allow it. |
| Linux Web App | `app-qbint-<env>-<suffix>` | Node 22 LTS, HTTPS only, TLS 1.2, FTPS disabled |
| Storage account | `stqbint<env><suffix>` | Standard LRS, TLS 1.2, no public blobs |

A random 5-character suffix keeps the globally unique names (web app, storage) from colliding with other students' resources.

---

## AWS and GCP (written, not deployed)

Both follow the same pattern as Azure: the same `app/` zip, the same `ENVIRONMENT`/`CLOUD_PROVIDER` settings, a dev/prod tfvars pair and the same workspace-mismatch precondition. AWS and GCP also zip `app/` themselves with the `archive` provider, so they need no separate build step.

```bash
# AWS (needs: aws configure)
cd terraform/aws && terraform init
terraform workspace select -or-create dev
terraform plan -var-file="environments/dev.tfvars"

# GCP (needs: gcloud auth application-default login, and real project IDs in the tfvars)
cd terraform/gcp && terraform init
terraform workspace select -or-create dev
terraform plan -var-file="environments/dev.tfvars"
```

### How the services map across the three clouds

| Concept | Azure (deployed) | AWS | GCP |
|---|---|---|---|
| Grouping per environment | Resource group | Tags (`default_tags`) + name prefix | Separate project per environment |
| Managed runtime for a Node zip | App Service plan + Linux Web App | Elastic Beanstalk application + environment | App Engine Standard service version |
| Runtime | `node_version = "22-lts"` | Amazon Linux 2023 "running Node.js 22" platform | `runtime = "nodejs22"` |
| Dev / prod size | F1 / B1 | t3.micro single instance / t3.small load balanced | F1 / F2 instance class |
| Code upload | `az webapp deploy` zip | S3 object → application version | Cloud Storage object → version `deployment.zip` |
| Logs and monitoring | Log Analytics + Application Insights | CloudWatch Logs + enhanced health | Cloud Logging + Monitoring (built in) |
| Object storage | Storage account | S3 bucket | Cloud Storage bucket |
| App identity | (managed by App Service) | IAM role + instance profile | App Engine default service account |
| Health check | `/health` available | `Application Healthcheck URL = /health` | automatic |
| HTTPS | `https_only = true` | HTTP on single instance (see gaps) | HTTPS on `*.appspot.com` by default |

I chose Elastic Beanstalk and App Engine Standard because they are the closest equivalents to App Service. All three take a plain zip of Node code and run it on a managed platform. AWS App Runner, Cloud Run or a container service would each need a Dockerfile and an image registry first.

---

## Known gaps and things that might not work

The assignment asks us to explain where we think the code could fail, so here is my list:

1. **Terraform was not validated by machine for AWS and GCP.** I couldn't run `terraform validate` on them because they weren't deployed. Running `terraform init && terraform validate` in each folder is the first thing to do before applying them.
2. **Azure for Students region and quota.** If `apply` fails with `RequestDisallowedByAzure`, the region isn't on my allowed list. If it fails with "additional quota", there's no F1/B1 capacity in that region. Either way, the fix is to change `location` in both tfvars files.
3. **AWS HTTPS.** Azure enforces HTTPS, but a single-instance Beanstalk environment only serves HTTP on its `elasticbeanstalk.com` URL. Matching Azure would need the LoadBalanced type plus an ACM certificate on a custom domain.
4. **AWS Beanstalk platform name.** The `name_regex` for the Node.js 22 platform depends on AWS's current platform naming. If AWS renames it, the data source finds no match and the plan fails. The fix is to list the names with `aws elasticbeanstalk list-available-solution-stacks` and update the regex.
5. **GCP App Engine is permanent.** A project can only ever have one App Engine app, its region can't change, and `terraform destroy` won't delete it (only disable it). That's why dev and prod use separate projects. The project IDs in the tfvars are placeholders.
6. **GCP Cloud Build permissions.** App Engine builds Node apps with Cloud Build. On newer projects the build may run as the Compute Engine default service account, which might need extra roles (e.g. `roles/cloudbuild.builds.builder`) before the first deploy succeeds.
7. **Local state.** State is stored on my machine (`terraform.tfstate.d/`). If that folder is lost, Terraform loses track of the resources, and the fallback is `az group delete`. A team setup would use a remote backend (an Azure storage account, S3 + DynamoDB, or a GCS bucket).
8. **The model is simple on purpose.** It ignores weather, game script (teams that fall behind throw more), injuries to receivers or the offensive line, and how good each defense is at pressuring the QB. The data is a snapshot from Thursday night, so late injury news won't be reflected. It's for fun, not betting advice.

---

## Deployment status

<!-- STATUS-START -->
**Last updated:** 2026-12-11

- **Node app:** `npm test` passed in `app/`; all model tests passed and the test runner reported the top pick as Josh Allen at 71%.
- **Azure Terraform:** `terraform init -backend=false` and `terraform validate` passed successfully.
- **AWS Terraform:** `terraform init -backend=false` and `terraform validate` passed successfully. AWS was written but was **not deployed**.
- **GCP Terraform:** `terraform init -backend=false` and `terraform validate` passed successfully. GCP was written but was **not deployed**.
- **Azure region:** No region was selected or changed because Azure deployment could not begin.
- **Azure live URL:** No live Azure URL was created.
- **Azure deployment:** Not deployed. Azure CLI was installed, but device-code sign-in could not authenticate the `lcornia@uark.edu` account. Azure CLI later reported that no accounts were available; `az account list` returned “Please run `az login` to access your accounts.” The browser/device flow reported that the account did not have access, so Azure subscription and allowed-region checks could not proceed.
- **Production:** Intentionally **not deployed**. Only Azure dev would be eligible for deployment, and no Azure resources were created.
<!-- STATUS-END -->

---

## How I used AI on this project

I built this project with Claude (Anthropic) as an assistant. Claude:

- built the app I asked for (QB interception odds for this weekend): it looked up the schedule, QB stats, defensive stats and depth charts, designed the probability model, and wrote the Node app and its tests
- wrote the Azure Terraform to match the structure in the class guide (providers/variables/main/outputs, dev/prod tfvars, workspace precondition, F1/B1 SKUs)
- translated the Azure design into AWS and GCP, choosing the closest managed service on each, and explained the trade-offs in the comments and the mapping table above

<!-- Add your own reflection here, a few sentences in your own words: what worked,
     what you had to fix or question, what you learned about how the clouds differ,
     and anything the AI got wrong when you deployed. -->
