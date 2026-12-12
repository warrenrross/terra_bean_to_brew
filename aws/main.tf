# =============================================================================
# AWS VERSION: WRITTEN, NOT DEPLOYED (validated only, never planned or applied)
#
# Translation of the Azure Terraform in the repo root. Resource mapping:
#
#   Azure                              AWS (this file)
#   ---------------------------------  ----------------------------------------
#   Resource group (rg)                Resource Groups tag group (aws_resourcegroups_group)
#   Log Analytics + App Insights       CloudWatch Logs via Beanstalk log streaming + enhanced health
#   App Service plan + Linux web app   Elastic Beanstalk application + environment (Node.js 22)
#   Storage account (st)               S3 bucket (also holds deploy zips)
#   Azure SQL                          RDS for SQL Server (optional)
#   PostgreSQL flexible server         RDS for PostgreSQL (optional)
# =============================================================================

# ---------------------------------------------------------------------------
# Naming
# ---------------------------------------------------------------------------

# Random suffix keeps globally unique names (S3 bucket, Beanstalk URL, IAM
# roles) from colliding with other people. Each workspace has its own state, so
# dev and prod get different suffixes.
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
# "Resource group": AWS has no resource group container. This tag-based group
# gives the same one-click view of everything in this environment. Teardown is
# done by `terraform destroy`, not by deleting the group.
# ---------------------------------------------------------------------------

resource "aws_resourcegroups_group" "rg" {
  name = "rg-${local.name}"

  resource_query {
    query = jsonencode({
      ResourceTypeFilters = ["AWS::AllSupported"]
      TagFilters = [
        { Key = "project", Values = [var.project] },
        { Key = "environment", Values = [var.environment] },
      ]
    })
  }

  depends_on = [terraform_data.workspace_check]
}

# ---------------------------------------------------------------------------
# Storage (S3 bucket). Also used to hold deploy zips.
# ---------------------------------------------------------------------------

# Bucket names: 3-63 characters, lowercase letters, numbers and hyphens,
# globally unique.
resource "aws_s3_bucket" "st" {
  bucket        = "st-${local.name}-${local.suffix}"
  force_destroy = true # lets `terraform destroy` remove leftover deploy zips
}

resource "aws_s3_bucket_public_access_block" "st" {
  bucket                  = aws_s3_bucket.st.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "st" {
  bucket = aws_s3_bucket.st.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# ---------------------------------------------------------------------------
# IAM roles Elastic Beanstalk needs (Azure handles this behind the scenes)
# ---------------------------------------------------------------------------

# Role the EC2 instances run as.
resource "aws_iam_role" "eb_instance" {
  name = "role-${local.name}-ec2-${local.suffix}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "eb_instance_web" {
  role       = aws_iam_role.eb_instance.name
  policy_arn = "arn:aws:iam::aws:policy/AWSElasticBeanstalkWebTier"
}

resource "aws_iam_instance_profile" "eb_instance" {
  name = "profile-${local.name}-${local.suffix}"
  role = aws_iam_role.eb_instance.name
}

# Role Elastic Beanstalk itself uses to manage the environment.
resource "aws_iam_role" "eb_service" {
  name = "role-${local.name}-eb-${local.suffix}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "elasticbeanstalk.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "eb_service_health" {
  role       = aws_iam_role.eb_service.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSElasticBeanstalkEnhancedHealth"
}

resource "aws_iam_role_policy_attachment" "eb_service_updates" {
  role       = aws_iam_role.eb_service.name
  policy_arn = "arn:aws:iam::aws:policy/AWSElasticBeanstalkManagedUpdatesCustomerRolePolicy"
}

# ---------------------------------------------------------------------------
# Network: uses the account's default VPC to keep this simple. (Azure App
# Service needs no VPC for a basic app.)
# ---------------------------------------------------------------------------

data "aws_vpc" "default" {
  default = true
}

data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
}

# Firewall for the web app instance. Port 80 is open to the internet because
# the instance sits behind Beanstalk's own nginx proxy. Beanstalk forwards to
# the Node server on port 8080, same as Azure forwards to its PORT.
resource "aws_security_group" "app" {
  name        = "sg-${local.name}-app-${local.suffix}"
  description = "Web app instances for ${local.name}"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description = "HTTP from anywhere"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# ---------------------------------------------------------------------------
# Web app: Elastic Beanstalk application + environment (Node.js 22)
#
# The environment starts with Beanstalk's sample app. Deploy the Bean to Brew
# zip afterwards (see aws/README.md), the same way the Azure zip is deployed
# outside Terraform.
# ---------------------------------------------------------------------------

data "aws_elastic_beanstalk_solution_stack" "node" {
  most_recent = true
  name_regex  = "^64bit Amazon Linux 2023 (.*) running Node.js 22(.*)$"
}

resource "aws_elastic_beanstalk_application" "app" {
  name        = "app-${local.name}-${local.suffix}"
  description = "Bean to Brew (${var.environment})"
}

locals {
  # Beanstalk configuration is a flat list of namespace/name/value settings.
  eb_settings = [
    { namespace = "aws:autoscaling:launchconfiguration", name = "IamInstanceProfile", value = aws_iam_instance_profile.eb_instance.name },
    { namespace = "aws:autoscaling:launchconfiguration", name = "InstanceType", value = var.instance_type },
    { namespace = "aws:autoscaling:launchconfiguration", name = "SecurityGroups", value = aws_security_group.app.id },
    { namespace = "aws:elasticbeanstalk:environment", name = "ServiceRole", value = aws_iam_role.eb_service.name },
    # One instance, no load balancer: cheapest, and enough for a static site.
    # (A load balancer would be needed for HTTPS on a custom certificate.)
    { namespace = "aws:elasticbeanstalk:environment", name = "EnvironmentType", value = "SingleInstance" },
    { namespace = "aws:elasticbeanstalk:healthreporting:system", name = "SystemType", value = "enhanced" },
    # Logs go to CloudWatch Logs (Azure equivalent: Log Analytics + App Insights).
    { namespace = "aws:elasticbeanstalk:cloudwatch:logs", name = "StreamLogs", value = "true" },
    { namespace = "aws:elasticbeanstalk:cloudwatch:logs", name = "DeleteOnTerminate", value = "true" },
    { namespace = "aws:elasticbeanstalk:cloudwatch:logs", name = "RetentionInDays", value = tostring(var.log_retention_days) },
    # App settings (Azure equivalent: app_settings).
    { namespace = "aws:elasticbeanstalk:application:environment", name = "ENVIRONMENT", value = var.environment },
  ]
}

resource "aws_elastic_beanstalk_environment" "app" {
  name                = "${local.name}-${local.suffix}"
  application         = aws_elastic_beanstalk_application.app.name
  solution_stack_name = data.aws_elastic_beanstalk_solution_stack.node.name
  cname_prefix        = "${local.name}-${local.suffix}"

  dynamic "setting" {
    for_each = local.eb_settings
    content {
      namespace = setting.value.namespace
      name      = setting.value.name
      value     = setting.value.value
    }
  }

  # Only added when the matching database is enabled. (Azure equivalent: the
  # connection_string blocks.)
  dynamic "setting" {
    for_each = var.enable_sql ? [1] : []
    content {
      namespace = "aws:elasticbeanstalk:application:environment"
      name      = "SQL_CONNECTION_STRING"
      value     = "Server=tcp:${aws_db_instance.sql[0].address},1433;User ID=${aws_db_instance.sql[0].username};Password=${random_password.sql[0].result};Encrypt=true;"
    }
  }

  dynamic "setting" {
    for_each = var.enable_postgres ? [1] : []
    content {
      namespace = "aws:elasticbeanstalk:application:environment"
      name      = "POSTGRES_CONNECTION_STRING"
      value     = "Host=${aws_db_instance.psql[0].address};Database=${aws_db_instance.psql[0].db_name};Username=${aws_db_instance.psql[0].username};Password=${random_password.psql[0].result};SslMode=Require"
    }
  }
}

# ---------------------------------------------------------------------------
# OPTIONAL: RDS for SQL Server (sql). Turn on with enable_sql = true.
# ---------------------------------------------------------------------------

# Databases live in the default VPC's subnets and only accept traffic from the
# web app's security group (Azure uses the "allow Azure services" firewall rule).
resource "aws_db_subnet_group" "db" {
  count      = var.enable_sql || var.enable_postgres ? 1 : 0
  name       = "dbsubnet-${local.name}-${local.suffix}"
  subnet_ids = data.aws_subnets.default.ids
}

resource "aws_security_group" "db" {
  count       = var.enable_sql || var.enable_postgres ? 1 : 0
  name        = "sg-${local.name}-db-${local.suffix}"
  description = "Databases for ${local.name}, reachable from the web app only"
  vpc_id      = data.aws_vpc.default.id

  dynamic "ingress" {
    for_each = var.enable_sql ? [1] : []
    content {
      description     = "SQL Server from web app"
      from_port       = 1433
      to_port         = 1433
      protocol        = "tcp"
      security_groups = [aws_security_group.app.id]
    }
  }

  dynamic "ingress" {
    for_each = var.enable_postgres ? [1] : []
    content {
      description     = "PostgreSQL from web app"
      from_port       = 5432
      to_port         = 5432
      protocol        = "tcp"
      security_groups = [aws_security_group.app.id]
    }
  }
}

resource "random_password" "sql" {
  count   = var.enable_sql ? 1 : 0
  length  = 24
  special = true
  # RDS rejects '/', '@', '"' and spaces in master passwords.
  override_special = "!#$%^&*()-_=+"
}

resource "aws_db_instance" "sql" {
  count                  = var.enable_sql ? 1 : 0
  identifier             = "sql-${local.name}-${local.suffix}"
  engine                 = "sqlserver-ex" # Express edition: free license, small
  engine_version         = "16.00"
  license_model          = "license-included"
  instance_class         = "db.t3.micro"
  allocated_storage      = 20
  username               = "sqladmin${var.environment}"
  password               = random_password.sql[0].result
  db_subnet_group_name   = aws_db_subnet_group.db[0].name
  vpc_security_group_ids = [aws_security_group.db[0].id]
  publicly_accessible    = false
  skip_final_snapshot    = true # coursework: no final backup on destroy
}

# ---------------------------------------------------------------------------
# OPTIONAL: RDS for PostgreSQL (psql). Turn on with enable_postgres = true.
# ---------------------------------------------------------------------------

resource "random_password" "psql" {
  count   = var.enable_postgres ? 1 : 0
  length  = 24
  special = false
}

resource "aws_db_instance" "psql" {
  count                  = var.enable_postgres ? 1 : 0
  identifier             = "psql-${local.name}-${local.suffix}"
  engine                 = "postgres"
  engine_version         = "16"
  instance_class         = "db.t4g.micro"
  allocated_storage      = 20
  db_name                = "appdb"
  username               = "psqladmin"
  password               = random_password.psql[0].result
  db_subnet_group_name   = aws_db_subnet_group.db[0].name
  vpc_security_group_ids = [aws_security_group.db[0].id]
  publicly_accessible    = false
  skip_final_snapshot    = true # coursework: no final backup on destroy
}
