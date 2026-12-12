variable "project" {
  description = "Short project name used in every resource name. Lowercase letters and numbers only."
  type        = string
  default     = "beantobrew"

  validation {
    condition     = can(regex("^[a-z0-9]{3,10}$", var.project))
    error_message = "project must be 3-10 lowercase letters or numbers."
  }
}

variable "environment" {
  description = "Environment name. Must match the current workspace (dev or prod)."
  type        = string

  validation {
    condition     = contains(["dev", "prod"], var.environment)
    error_message = "environment must be \"dev\" or \"prod\"."
  }
}

variable "project_id" {
  description = "ID of an EXISTING Google Cloud project for this environment (billing enabled). Use a separate project per environment: it is the GCP equivalent of the Azure resource group, and App Engine allows only one app per project."
  type        = string
}

variable "region" {
  description = "Region for the storage bucket and databases. (Azure equivalent: location.)"
  type        = string
  default     = "us-central1"
}

variable "app_engine_location" {
  description = "App Engine location. Permanent once set. Note App Engine names differ from regions (us-central = us-central1, europe-west = europe-west1)."
  type        = string
  default     = "us-central"
}

variable "app_instance_class" {
  description = "App Engine instance class, written into the generated app.yaml. F1 is the smallest and has a free daily quota. (Azure equivalent: app_service_sku, F1/B1.)"
  type        = string
  default     = "F1"

  validation {
    condition     = contains(["F1", "F2", "F4"], var.app_instance_class)
    error_message = "app_instance_class must be F1, F2 or F4."
  }
}

variable "log_retention_days" {
  description = "How long Cloud Logging keeps the app's logs."
  type        = number
  default     = 30
}

variable "enable_sql" {
  description = "Create a Cloud SQL for SQL Server instance. (Azure equivalent: Azure SQL.)"
  type        = bool
  default     = false
}

variable "enable_postgres" {
  description = "Create a Cloud SQL for PostgreSQL instance. (Azure equivalent: PostgreSQL flexible server.)"
  type        = bool
  default     = false
}

variable "sql_tier" {
  description = "Machine tier for Cloud SQL for SQL Server. Check which tiers Cloud SQL allows for your SQL Server edition before enabling."
  type        = string
  default     = "db-custom-2-8192"
}
