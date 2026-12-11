# Google Cloud version of the same deployment. WRITTEN, NOT DEPLOYED.
#
# How each Azure piece maps to GCP:
#   Resource group               -> GCP project (one per environment)
#   App Service plan + Web App   -> App Engine Standard app + service version (nodejs22)
#   Zip deploy                   -> zip in Cloud Storage, referenced by the app version
#   Log Analytics + App Insights -> Cloud Logging + Cloud Monitoring (on by default for App Engine)
#   Storage account              -> Cloud Storage bucket
#   F1 / B1 plan SKUs            -> App Engine instance classes F1 / F2
#
# Why App Engine Standard: like App Service and Beanstalk, it runs a plain Node
# zip with no Dockerfile. (Cloud Run would need a container image.)
#
# Why one project per environment: a project can only ever have ONE App Engine
# application, its region can never change, and it cannot be deleted (only
# disabled). Putting dev and prod in separate projects keeps them isolated,
# the same way Azure uses rg-qbint-dev and rg-qbint-prod.

locals {
  name = "${var.project}-${var.environment}"
}

resource "random_string" "suffix" {
  length  = 5
  upper   = false
  special = false
}

# ---------- Turn on the APIs this deployment needs ----------
# Azure registers resource providers automatically; GCP needs them enabled.
resource "google_project_service" "apis" {
  for_each = toset([
    "appengine.googleapis.com",  # App Engine
    "cloudbuild.googleapis.com", # App Engine builds the Node runtime with Cloud Build
    "storage.googleapis.com",    # Cloud Storage
    "logging.googleapis.com",    # Cloud Logging
  ])
  service            = each.value
  disable_on_destroy = false
}

# ---------- Package the app ----------

data "archive_file" "app" {
  type        = "zip"
  source_dir  = "${path.module}/../../app"
  output_path = "${path.module}/build/app-${var.environment}.zip"
  excludes    = ["test.js", "node_modules"]
}

# ---------- Storage (Azure storage account equivalent) ----------

resource "google_storage_bucket" "app" {
  name                        = "${local.name}-app-${random_string.suffix.result}"
  location                    = upper(var.region)
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = true # class project only

  depends_on = [google_project_service.apis]

  lifecycle {
    # Same workspace safety check as the Azure resource group.
    precondition {
      condition     = terraform.workspace == var.environment
      error_message = "Workspace and environment do not match. Run: terraform workspace select ${var.environment}"
    }
  }
}

resource "google_storage_bucket_object" "app_zip" {
  # Hash in the name so each code change uploads a new object.
  name   = "releases/app-${data.archive_file.app.output_md5}.zip"
  bucket = google_storage_bucket.app.name
  source = data.archive_file.app.output_path
}

# ---------- App Engine (App Service equivalent) ----------

# One per project, permanent. Terraform "destroy" will NOT remove it.
resource "google_app_engine_application" "app" {
  project     = var.project_id
  location_id = var.app_engine_location

  depends_on = [google_project_service.apis]
}

# App Engine runs as this default service account; it needs to read the zip.
resource "google_storage_bucket_iam_member" "appengine_reader" {
  bucket = google_storage_bucket.app.name
  role   = "roles/storage.objectViewer"
  member = "serviceAccount:${var.project_id}@appspot.gserviceaccount.com"

  depends_on = [google_app_engine_application.app]
}

resource "google_app_engine_standard_app_version" "current" {
  # Every code change gets a new version id, and all traffic moves to it.
  version_id = "v-${substr(data.archive_file.app.output_md5, 0, 12)}"
  service    = "default" # the first service in an App Engine app must be "default"
  runtime    = "nodejs22"

  entrypoint {
    shell = "node server.js"
  }

  deployment {
    zip {
      source_url = "https://storage.googleapis.com/${google_storage_bucket.app.name}/${google_storage_bucket_object.app_zip.name}"
    }
  }

  # Same app settings as Azure. App Engine sets PORT itself.
  env_variables = {
    ENVIRONMENT    = var.environment
    CLOUD_PROVIDER = "gcp"
  }

  instance_class = var.instance_class

  automatic_scaling {
    standard_scheduler_settings {
      min_instances = 0 # scale to zero when idle (no cost)
      max_instances = var.max_instances
    }
  }

  # The "default" service cannot be deleted, so on destroy just stop managing it.
  noop_on_destroy           = true
  delete_service_on_destroy = false

  depends_on = [google_storage_bucket_iam_member.appengine_reader]
}

# Route 100% of traffic to the version just deployed.
resource "google_app_engine_service_split_traffic" "default" {
  service         = google_app_engine_standard_app_version.current.service
  migrate_traffic = false

  split {
    shard_by = "IP"
    allocations = {
      (google_app_engine_standard_app_version.current.version_id) = 1
    }
  }
}
