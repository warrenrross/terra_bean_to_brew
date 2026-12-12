output "project_id" {
  description = "The GCP project (the Azure resource group equivalent)."
  value       = var.project_id
}

output "web_app_url" {
  value = "https://${google_app_engine_application.app.default_hostname}"
}

output "storage_bucket_name" {
  value = google_storage_bucket.st.name
}

# The settings App Engine needs at deploy time. Save it next to the site's
# server.js and package.json:  terraform output -raw app_yaml > app.yaml
# Marked sensitive because it contains database passwords when a database is on.
output "app_yaml" {
  description = "Generated app.yaml for `gcloud app deploy`."
  sensitive   = true
  value = yamlencode({
    runtime        = "nodejs22"
    instance_class = var.app_instance_class
    env_variables = merge(
      { ENVIRONMENT = var.environment },
      var.enable_sql ? {
        SQL_CONNECTION_NAME = google_sql_database_instance.sql[0].connection_name
        SQL_DATABASE        = google_sql_database.sqldb[0].name
        SQL_USER            = google_sql_user.sql[0].name
        SQL_PASSWORD        = random_password.sql[0].result
      } : {},
      var.enable_postgres ? {
        POSTGRES_CONNECTION_NAME = google_sql_database_instance.psql[0].connection_name
        POSTGRES_DATABASE        = google_sql_database.psqldb[0].name
        POSTGRES_USER            = google_sql_user.psql[0].name
        POSTGRES_PASSWORD        = random_password.psql[0].result
      } : {},
    )
  })
}

output "sql_connection_name" {
  value = var.enable_sql ? google_sql_database_instance.sql[0].connection_name : null
}

output "postgres_connection_name" {
  value = var.enable_postgres ? google_sql_database_instance.psql[0].connection_name : null
}
