# =============================================================================
# GCP VERSION: WRITTEN, NOT DEPLOYED (validated only, never planned or applied)
#
# Translation of the Azure Terraform in the repo root. Resource mapping:
#
#   Azure                              Google Cloud (this file)
#   ---------------------------------  ----------------------------------------
#   Resource group (rg)                The GCP project itself (one per environment)
#   Log Analytics (law)                Cloud Logging log bucket + sink
#   Application Insights (appi)        Cloud Logging / Monitoring / Error Reporting (automatic on App Engine)
#   App Service plan + Linux web app   App Engine standard application (Node.js 22)
#   Storage account (st)               Cloud Storage bucket (also holds deploy files)
#   Azure SQL                          Cloud SQL for SQL Server (optional)
#   PostgreSQL flexible server         Cloud SQL for PostgreSQL (optional)
# =============================================================================

# ---------------------------------------------------------------------------
# Naming
# ---------------------------------------------------------------------------

# Random suffix keeps globally unique names (bucket, Cloud SQL instances,
# which cannot be reused for a week after deletion) from colliding. Each
# workspace has its own state, so dev and prod get different suffixes.
resource "random_string" "suffix" {
  length  = 5
  upper   = false
  special = false

  # Everything uses the suffix, so this check runs before anything is created.
  depends_on = [terraform_data.workspace_check]
}

locals {
  name   = "${var.project}-${var.environment}"
  suffix = random_string.suffix.result

  # GCP calls tags "labels": lowercase letters, numbers, hyphens, underscores.
  labels = {
    project     = var.project
    environment = var.environment
    managed_by  = "terraform"
  }

  any_db = var.enable_sql || var.enable_postgres
}

# Same guard as the Azure version: refuse to run if the workspace and the
# .tfvars file disagree.
resource "terraform_data" "workspace_check" {
  lifecycle {
    precondition {
      condition     = terraform.workspace == var.environment
      error_message = "Workspace and environment do not match. Run 'terraform workspace select ${var.environment}' or use the matching .tfvars file."
    }
  }
}

# ---------------------------------------------------------------------------
# "Resource group": the GCP project (var.project_id) plays this role. It must
# already exist. Teardown that removes everything, including the App Engine
# app, is deleting the project (see gcp/README.md).
#
# APIs must be switched on once per project before their resources work.
# ---------------------------------------------------------------------------

resource "google_project_service" "api" {
  for_each = toset(concat(
    [
      "appengine.googleapis.com",
      "cloudbuild.googleapis.com",
      "cloudresourcemanager.googleapis.com",
      "logging.googleapis.com",
      "monitoring.googleapis.com",
      "storage.googleapis.com",
    ],
    local.any_db ? ["sqladmin.googleapis.com"] : [],
  ))

  service            = each.value
  disable_on_destroy = false

  depends_on = [terraform_data.workspace_check]
}

# ---------------------------------------------------------------------------
# Monitoring: Cloud Logging bucket (law) + sink (feeds it)
#
# Application Insights has no separate GCP resource to create: App Engine
# already sends request logs, metrics and errors to Cloud Logging, Cloud
# Monitoring and Error Reporting.
# ---------------------------------------------------------------------------

resource "google_logging_project_bucket_config" "law" {
  project        = var.project_id
  location       = "global"
  bucket_id      = "law-${local.name}"
  retention_days = var.log_retention_days

  depends_on = [google_project_service.api]
}

resource "google_logging_project_sink" "appi" {
  name                   = "appi-${local.name}"
  destination            = "logging.googleapis.com/${google_logging_project_bucket_config.law.id}"
  filter                 = "resource.type=\"gae_app\""
  unique_writer_identity = true
}

# ---------------------------------------------------------------------------
# Web app: App Engine standard application
#
# GCP has no separate "plan": the size (instance class) is set per version in
# app.yaml, which this config generates as an output. The app itself is
# deployed with `gcloud app deploy`, the same way the Azure zip is deployed
# outside Terraform (see gcp/README.md).
#
# NOTE: an App Engine app cannot be deleted or have its location changed once
# created. `terraform destroy` only forgets it; delete the project to remove it.
# ---------------------------------------------------------------------------

resource "google_app_engine_application" "app" {
  project     = var.project_id
  location_id = var.app_engine_location

  depends_on = [google_project_service.api]
}

# ---------------------------------------------------------------------------
# Storage bucket (st)
# ---------------------------------------------------------------------------

# Bucket names: 3-63 characters, lowercase letters, numbers, hyphens,
# globally unique.
resource "google_storage_bucket" "st" {
  name                        = "st-${local.name}-${local.suffix}"
  project                     = var.project_id
  location                    = var.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = true # lets `terraform destroy` remove leftover files
  labels                      = local.labels

  depends_on = [google_project_service.api]
}

# ---------------------------------------------------------------------------
# Databases need the App Engine service account to be allowed to connect.
# (Azure uses the "allow Azure services" firewall rule instead.)
# ---------------------------------------------------------------------------

resource "google_project_iam_member" "app_cloudsql_client" {
  count   = local.any_db ? 1 : 0
  project = var.project_id
  role    = "roles/cloudsql.client"
  member  = "serviceAccount:${var.project_id}@appspot.gserviceaccount.com"

  depends_on = [google_app_engine_application.app]
}

# ---------------------------------------------------------------------------
# OPTIONAL: Cloud SQL for SQL Server (sql + sqldb). Turn on with enable_sql = true.
# ---------------------------------------------------------------------------

resource "random_password" "sql" {
  count   = var.enable_sql ? 1 : 0
  length  = 24
  special = true
}

resource "google_sql_database_instance" "sql" {
  count               = var.enable_sql ? 1 : 0
  name                = "sql-${local.name}-${local.suffix}"
  project             = var.project_id
  region              = var.region
  database_version    = "SQLSERVER_2022_EXPRESS"
  root_password       = random_password.sql[0].result
  deletion_protection = false # coursework: allow `terraform destroy`

  settings {
    tier        = var.sql_tier
    user_labels = local.labels

    # Public IP, but no authorized networks: only Cloud SQL connector clients
    # with the cloudsql.client role (the App Engine account above) can connect.
    ip_configuration {
      ipv4_enabled = true
    }
  }

  depends_on = [google_project_service.api]
}

resource "google_sql_database" "sqldb" {
  count    = var.enable_sql ? 1 : 0
  name     = "appdb"
  project  = var.project_id
  instance = google_sql_database_instance.sql[0].name
}

resource "google_sql_user" "sql" {
  count    = var.enable_sql ? 1 : 0
  name     = "sqladmin${var.environment}"
  project  = var.project_id
  instance = google_sql_database_instance.sql[0].name
  password = random_password.sql[0].result
}

# ---------------------------------------------------------------------------
# OPTIONAL: Cloud SQL for PostgreSQL (psql + psqldb). enable_postgres = true.
# ---------------------------------------------------------------------------

resource "random_password" "psql" {
  count   = var.enable_postgres ? 1 : 0
  length  = 24
  special = false
}

resource "google_sql_database_instance" "psql" {
  count               = var.enable_postgres ? 1 : 0
  name                = "psql-${local.name}-${local.suffix}"
  project             = var.project_id
  region              = var.region
  database_version    = "POSTGRES_16"
  deletion_protection = false # coursework: allow `terraform destroy`

  settings {
    tier        = "db-f1-micro" # smallest shared-core size
    edition     = "ENTERPRISE"
    user_labels = local.labels

    ip_configuration {
      ipv4_enabled = true
    }
  }

  depends_on = [google_project_service.api]
}

resource "google_sql_database" "psqldb" {
  count    = var.enable_postgres ? 1 : 0
  name     = "appdb"
  project  = var.project_id
  instance = google_sql_database_instance.psql[0].name
}

resource "google_sql_user" "psql" {
  count    = var.enable_postgres ? 1 : 0
  name     = "psqladmin"
  project  = var.project_id
  instance = google_sql_database_instance.psql[0].name
  password = random_password.psql[0].result
}
