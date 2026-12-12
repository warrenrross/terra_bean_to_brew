# terra_bean_to_brew

Terraform that deploys the [Bean to Brew](https://github.com/warrenrross/Bean_to_Brew) web app to Azure, with separate **dev** and **prod** environments built from the same code. It follows the convention in the
[Terraform on Azure guide](https://github.com/shellywaltersit/platform/blob/main/docs/terraform-azure-webapp-guide.md).

## Three clouds

| Cloud | Folder | Status |
|---|---|---|
| **Azure** | repo root (this README) | **Deployed and verified** (dev and prod, since torn down) |
| **AWS** | [`aws/`](aws/README.md) | Written, **not deployed** (no course access); `terraform validate` only |
| **GCP** | [`gcp/`](gcp/README.md) | Written, **not deployed** (no course access); `terraform validate` only |

The AWS and GCP folders are translations of the Azure code with the same variables,
naming, `dev`/`prod` environments and optional databases. Each folder has its own README
with the resource mapping and deploy steps. The app's source code is in a separate repo:
[Bean_to_Brew](https://github.com/warrenrross/Bean_to_Brew).

The rest of this README covers the Azure version.

Resources are named `<abbreviation>-beantobrew-<environment>` (for example `rg-beantobrew-dev`, `app-beantobrew-dev-k3x9p`).

## Layout

```text
├── providers.tf            azurerm + random providers
├── variables.tf            inputs (project defaults to "beantobrew")
├── main.tf                 resource group, Log Analytics, App Insights, App Service plan + web app, storage, optional SQL/Postgres
├── outputs.tf              web app name/URL, storage account, DB hostnames
├── environments/
│   ├── dev.tfvars          F1 (free) plan
│   └── prod.tfvars         B1 plan
├── aws/                    AWS translation (not deployed)
├── gcp/                    GCP translation (not deployed)
└── skills/                 Claude Code skill for zip-deploying the site
```

## Check locally (no Azure sign-in needed)

```bash
terraform init
terraform fmt
terraform validate
```

## Deploy

Workspace and `.tfvars` file must match (the plan fails otherwise).

```bash
export ARM_SUBSCRIPTION_ID=<your-subscription-id>

terraform workspace new dev          # first time only; later: terraform workspace select dev
terraform plan  -var-file=environments/dev.tfvars
terraform apply -var-file=environments/dev.tfvars

terraform workspace new prod         # promote once dev is verified
terraform plan  -var-file=environments/prod.tfvars
terraform apply -var-file=environments/prod.tfvars
```

Update `location` in the `.tfvars` files to a region your subscription allows. See the
companion guide "Azure for Students: Deploying with the CLI" for sign-in and region lookup.

## Deploying the app code

Bean to Brew is a static HTML/CSS/JS site. The web app created here is a Linux App Service running a Node 22 stack (per the guide's template), so deploy the site's files and serve them with a small Node static server, or change the stack in `main.tf` if you prefer another approach. Packaged code (`app.zip`) is git-ignored.

## Teardown

```bash
terraform destroy -var-file=environments/<env>.tfvars
```

## Deploying the site: Claude Code skill

`skills/zip-deploy-static-site-azure/` is a reusable Claude Code skill that packages a static site (like Bean to Brew), zip-deploys it to the Azure Node web app this Terraform creates, and checks every link over HTTP. Copy the folder to `~/.claude/skills/` to use it. Its scripts also run on their own:

```bash
bash skills/zip-deploy-static-site-azure/scripts/build_zip.sh <site-repo> site.zip
az webapp deploy -g <resource-group> -n <web-app-name> --src-path site.zip --type zip --clean true
python3 skills/zip-deploy-static-site-azure/scripts/check_links.py <site-repo> --base-url https://<web-app-name>.azurewebsites.net
```
