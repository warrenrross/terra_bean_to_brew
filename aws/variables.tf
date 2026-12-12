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

variable "region" {
  description = "AWS region. (Azure equivalent: location.)"
  type        = string
  default     = "us-east-1"
}

variable "instance_type" {
  description = "EC2 size for the web app. t3.micro is free-tier eligible. (Azure equivalent: app_service_sku, F1/B1.)"
  type        = string
  default     = "t3.micro"
}

variable "log_retention_days" {
  description = "How long CloudWatch Logs keeps the app's logs. Must be a value CloudWatch accepts (1, 3, 5, 7, 14, 30, 60, 90, ...)."
  type        = number
  default     = 30
}

variable "enable_sql" {
  description = "Create an RDS for SQL Server instance. (Azure equivalent: Azure SQL.)"
  type        = bool
  default     = false
}

variable "enable_postgres" {
  description = "Create an RDS for PostgreSQL instance. (Azure equivalent: PostgreSQL flexible server.)"
  type        = bool
  default     = false
}
