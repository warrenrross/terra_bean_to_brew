# AWS version (written, not deployed)

> **Status: NOT DEPLOYED.** This is the AWS translation of the Azure Terraform in the
> repo root. The course never provided AWS access, so it has only been checked with
> `terraform init -backend=false` and `terraform validate`. It has never been planned
> or applied, and may need small fixes on a first real run. The Azure version in the
> repo root is the one that was deployed and verified.

## What it builds

| Azure (repo root) | AWS (this folder) |
|---|---|
| Resource group `rg-beantobrew-<env>` | Tag-based Resource Group `rg-beantobrew-<env>` (AWS has no container, so everything is tagged `project` / `environment`) |
| Log Analytics + Application Insights | CloudWatch Logs via Beanstalk log streaming, plus enhanced health reporting |
| App Service plan + Linux web app (Node 22) | Elastic Beanstalk application + single-instance environment (Node.js 22 on Amazon Linux 2023) |
| Storage account | S3 bucket (private, encrypted); holds deploy zips |
| Azure SQL (optional) | RDS for SQL Server Express (optional, `enable_sql`) |
| PostgreSQL flexible server (optional) | RDS for PostgreSQL 16 (optional, `enable_postgres`) |
| F1 / B1 plan | `t3.micro` / `t3.small` instance |

Same conventions as Azure: `project` and `environment` variables, a random suffix for
globally unique names, a guard that fails when the workspace and `.tfvars` file disagree,
and optional databases that default to off. Beanstalk also needs two IAM roles and a
security group, which Azure handles invisibly; they are in `main.tf`.

## Deploy

```bash
cd aws
export AWS_PROFILE=<your-profile>          # or AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY

terraform init
terraform workspace new dev                # first time only; later: terraform workspace select dev
terraform plan  -var-file=environments/dev.tfvars
terraform apply -var-file=environments/dev.tfvars
```

Repeat with `prod` once dev is verified. The environment starts with Beanstalk's sample
page. To put Bean to Brew on it, build the zip the same way as for Azure, then:

```bash
bash ../skills/zip-deploy-static-site-azure/scripts/build_zip.sh <Bean_to_Brew-repo> site.zip

BUCKET=$(terraform output -raw storage_bucket_name)
APP=$(terraform output -raw beanstalk_application_name)
ENV=$(terraform output -raw web_app_name)

aws s3 cp site.zip s3://$BUCKET/site.zip
aws elasticbeanstalk create-application-version --application-name $APP \
  --version-label v1 --source-bundle S3Bucket=$BUCKET,S3Key=site.zip
aws elasticbeanstalk update-environment --environment-name $ENV --version-label v1
```

The zip contains `server.js` and `package.json`; Beanstalk runs `npm start` and routes
port 80 to the app on port 8080.

## Teardown

```bash
terraform destroy -var-file=environments/<env>.tfvars
```

## Known limits

- The URL is plain HTTP. A single-instance environment has no load balancer to hold a
  certificate, so this does not match Azure's `https_only`.
- Uses the account's default VPC. Accounts without one need a VPC added.
- Region defaults to `us-east-1`. The Beanstalk Node.js 22 platform must exist in the
  chosen region.
