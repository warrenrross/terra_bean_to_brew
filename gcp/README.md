# GCP version (written, not deployed)

> **Status: NOT DEPLOYED.** This is the Google Cloud translation of the Azure Terraform
> in the repo root. The course never provided GCP access, so it has only been checked
> with `terraform init -backend=false` and `terraform validate`. It has never been
> planned or applied, and may need small fixes on a first real run. The Azure version in
> the repo root is the one that was deployed and verified.

## What it builds

| Azure (repo root) | Google Cloud (this folder) |
|---|---|
| Resource group `rg-beantobrew-<env>` | The GCP **project** itself, one per environment (you supply `project_id`) |
| Log Analytics workspace | Cloud Logging log bucket + a sink that routes App Engine logs to it |
| Application Insights | Nothing to create: App Engine feeds Cloud Logging, Monitoring and Error Reporting automatically |
| App Service plan + Linux web app (Node 22) | App Engine standard application (Node.js 22); the size is an instance class in a generated `app.yaml` |
| Storage account | Cloud Storage bucket (private) |
| Azure SQL (optional) | Cloud SQL for SQL Server (optional, `enable_sql`) |
| PostgreSQL flexible server (optional) | Cloud SQL for PostgreSQL 16 (optional, `enable_postgres`) |
| F1 / B1 plan | App Engine instance class `F1` / `F2` |

Same conventions as Azure: `project` and `environment` variables, a random suffix for
globally unique names, a guard that fails when the workspace and `.tfvars` file disagree,
and optional databases that default to off.

## Before you start

1. Create two GCP projects with billing enabled (one for dev, one for prod). Put their IDs
   in `environments/dev.tfvars` and `environments/prod.tfvars`, replacing `CHANGE-ME-...`.
   Separate projects are used because App Engine allows only one app per project.
2. `gcloud auth application-default login`

## Deploy

```bash
cd gcp
terraform init
terraform workspace new dev                # first time only; later: terraform workspace select dev
terraform plan  -var-file=environments/dev.tfvars
terraform apply -var-file=environments/dev.tfvars
```

Terraform creates the App Engine application, but the app code is deployed separately, the
same way the Azure zip is. Build the site folder (it needs `server.js` and `package.json`),
then:

```bash
terraform output -raw app_yaml > <site-folder>/app.yaml
cd <site-folder>
gcloud app deploy --project <project_id>
```

## Teardown

```bash
terraform destroy -var-file=environments/<env>.tfvars
```

App Engine apps cannot be deleted, so this leaves the empty application behind. To remove
everything, delete the project: `gcloud projects delete <project_id>`.

## Known limits

- `sql_tier` for SQL Server Express is a guess. Check the tiers Cloud SQL allows for that
  edition before setting `enable_sql = true`.
- The App Engine location (`us-central`) is permanent once the app is created.
- `app_yaml` is a sensitive output because it carries database passwords when a database
  is enabled.
