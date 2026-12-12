output "resource_group_name" {
  value = aws_resourcegroups_group.rg.name
}

output "web_app_name" {
  description = "Elastic Beanstalk environment name (use with the AWS CLI when deploying)."
  value       = aws_elastic_beanstalk_environment.app.name
}

output "beanstalk_application_name" {
  value = aws_elastic_beanstalk_application.app.name
}

output "web_app_url" {
  value = "http://${aws_elastic_beanstalk_environment.app.cname}"
}

output "storage_bucket_name" {
  value = aws_s3_bucket.st.id
}

output "sql_server_address" {
  value = var.enable_sql ? aws_db_instance.sql[0].address : null
}

output "postgres_server_address" {
  value = var.enable_postgres ? aws_db_instance.psql[0].address : null
}
