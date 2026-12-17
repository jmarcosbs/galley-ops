# EC2 infrastructure and CI/CD

This module provisions one Ubuntu 24.04 x86_64 EC2 instance with an Elastic IP, encrypted root disk and a separate encrypted data disk, reusing the retained public subnet and VPC of the existing RDS. It also creates two ECR repositories, private S3 release/backup buckets, a Secrets Manager runtime secret container, an EC2 role and a GitHub Actions OIDC deployment role. It does not create an ALB, NAT Gateway, RDS instance or Redis cluster.

## State and installation

Keep this state separate from `infra/aws` during migration. Never initialize this module using the managed deployment's state key: doing so would propose deleting unrelated resources. All regional resources must use the project's selected Region.

```bash
cp backend.hcl.example backend.hcl
cp terraform.tfvars.example terraform.tfvars
# Edit the ignored copies for your AWS project, repository, Region and pinned Ubuntu AMI.
AWS_PROFILE=YOUR-PROFILE terraform init -backend-config=backend.hcl
terraform fmt -check
terraform validate
AWS_PROFILE=YOUR-PROFILE terraform plan -out=single-host.tfplan
AWS_PROFILE=YOUR-PROFILE terraform apply single-host.tfplan
```

`terraform.tfvars`, `backend.hcl`, plans and local state metadata are ignored. The dependency lock file must be versioned with the module. Terraform manages the runtime secret container, never its value. Configure the runtime JSON in Secrets Manager after apply, following `../runtime.example.json`. The actual installation uses `sources` references to the original secrets, including the managed RDS password.

Ubuntu bootstrap installs Docker/Compose and AWS CLI, mounts the retained data volume at `/srv/galley-data`, and places Docker data there. Wait for `/var/lib/galley/bootstrap-complete`; check `/var/log/galley-bootstrap.log` through Session Manager if it is missing. The bootstrap does not start applications or join Tailscale.

The data disk, runtime secret and S3 buckets have `prevent_destroy` safeguards. Removing them requires an explicit reviewed lifecycle change. Root-disk contents such as deployment scripts and cached runtime files are replaceable; database and Redis volumes live on the separate data disk. Do not mount that same volume on two writers. Backups remain necessary even with a retained disk.

T3/T3a uses Standard CPU credits to avoid surplus-credit charges; sustained CPU load may be throttled when credits are exhausted. Measure memory and CPU before relying on the initial 4 GiB sizing. Public IPv4 and EBS continue billing when EC2 is stopped.

## Runtime configuration

The new secret expects a JSON object with `compose` and `service` maps. Both contain string values; use actual newline characters in JSON strings for PEM content, not literal backslash-n strings. The renderer safely escapes quotes, backslashes, dollar signs and multiline values, and rejects unknown Compose control keys. `COMPOSE_PROJECT_NAME` must remain stable after the database is initialized, or Compose will create different volumes.

Use the existing Django secret key if preserving sessions is required. Copy emitter fields, fiscal credentials and integration values deliberately; do not enable a second copy of the same bot or printer workers while the old deployment is active. For RDS reuse, read its current managed password through a source reference; no database copy or restore is required. Standalone installations can still use the optional local database profile.

Secrets are fetched by the EC2 instance role during each deployment and rendered to root-only ignored `.env` and `service.env` files. They are not uploaded in release bundles or placed in Terraform state. Restarting an existing container does not fetch a new secret; run the deployment again after updating runtime settings. The PostgreSQL password still requires coordinated database rotation.

The renderer compares the frontend origins in the secret against the public build variables. A mismatch aborts before existing application containers are stopped. The retained RDS is reused without copying its data; the optional local PostgreSQL profile stays disabled. Origin changes produce a new image tag even when the source commit is unchanged.

## GitHub Actions setup

The workflow is `.github/workflows/single-host-deploy.yml`. It is manual (`workflow_dispatch`), runs only from `main`, and uses the GitHub Environment `single-host`.

Create that Environment and restrict deployment branches to `main`. Add these Environment variables from Terraform outputs:

| GitHub Environment variable | Terraform output / source |
| --- | --- |
| `AWS_REGION` | Selected Region |
| `DEPLOY_ROLE_ARN` | `github_deploy_role_arn` |
| `INSTANCE_ID` | `instance_id` |
| `SERVICE_REPOSITORY` | `service_repository` |
| `FRONTEND_REPOSITORY` | `frontend_repository` |
| `RELEASE_BUCKET` | `release_bucket` |
| `BACKUP_BUCKET` | `backup_bucket` |
| `RUNTIME_SECRET_ARN` | `runtime_secret_arn` |
| `NEXT_PUBLIC_API_BASE_URL` | Same public origin as the runtime secret |
| `NEXT_PUBLIC_WS_BASE_URL` | Same WebSocket origin as the runtime secret |

These are identifiers/public settings, not secret values. OIDC removes the need to store permanent AWS credentials in GitHub. Reuse an existing GitHub OIDC provider by setting `existing_github_oidc_arn`; an AWS project cannot create a duplicate for the same provider URL. The role trusts only the exact root repository and Environment. It can publish to the two ECR repositories, upload release bundles and send commands only to the new EC2 instance; it cannot modify Terraform infrastructure or read application secrets.

Commit/push the reviewed workflow and referenced submodule revisions before running it. The root repository pins submodule commits; a push inside a submodule alone does not update the root deployment. Nothing in this module commits, pushes or changes GitHub settings automatically.

## Release flow

1. Check runtime renderer tests and build inputs.
2. Build backend and frontend on the GitHub-hosted runner; run Django system checks and the Next.js build.
3. Publish immutable ECR image tags derived from source revision and frontend origins. Retain the latest ten images per repository. This does not replace a full application test suite.
4. Upload a secret-free release bundle to private S3; retain releases for 14 days.
5. Send a Systems Manager command; no inbound SSH port is needed.
6. Resolve runtime references, pull images and stop local application writers. Check the existing schema; only when migrations are pending, back up PostgreSQL before applying them once. Start the applications.
7. Verify container health, Nginx configuration and `/health/`, then update `/opt/galley/current`.

Deployments are serialized both in GitHub and with a host lock. Expect downtime during deployments on one host. A migration or health-check failure fails the pipeline; it does not automatically reverse a database migration or guarantee a safe rollback. Inspect SSM command status and local container logs before recovery. Do not paste runtime configuration into SSM commands or logs.

Backups are taken before pending migrations; daily scheduling is not installed by this module. Configure a host timer and failure alerts before operational use. S3 expires backups after 30 days and release bundles after 14 days. Failed uploads stop deployment. Do not delete the old database until a new-host backup has been restored and checked independently.

CloudFront provides public HTTPS and forwards HTTP to Nginx on EC2. Keep cloudfront_only enabled and restrict ingress_cidrs to trusted addresses or an empty set when using only CloudFront. The distribution is managed in infra/aws. The deploy defaults to ENTRYPOINT_MODE=cloudfront. Keep the runtime and GitHub build origins aligned with the CloudFront HTTPS and WSS addresses. The `printing-vpn` profile runs a userspace Tailscale proxy with the original auth key; the fast worker uses it only for outbound HTTP printer calls. Manual standalone installations can use the direct HTTP/TLS configurations instead. Direct Nginx TLS is optional and requires ENTRYPOINT_MODE=nginx and a matching certificate. Certificate issuance/renewal is not automated here. HTTP-only public access must not carry real credentials or bot traffic.

## Replacing the managed deployment

Replacing infrastructure is a migration, not an in-place rewrite of a state file:

1. Create and validate the new host while the old database remains protected.
2. Configure HTTPS/private test access, runtime secrets and printer routing. Test with isolated integration credentials.
3. Stop old writers/workers, retain a backup, connect the EC2 to the same private RDS and validate connectivity and pending Django migrations. Archive or transfer pending Redis tasks only with explicit operator approval.
4. Switch traffic and Telegram webhook to the new deployment; start its workers only after the old consumers are stopped.
5. Verify a recoverable external backup and fiscal/printing behavior in homologation.
6. Review a separate Terraform decommission plan for managed compute, NAT, ALB, cache and unused resources. Preserve required secrets/state/backups and take a final RDS snapshot. The RDS instance currently has deletion protection.

Do not run `terraform destroy` against `infra/aws` as a shortcut. During this transition both infrastructures can generate charges; retirement is a separate final step after data validation.


## Frontend branding

The deployment reads the JSON secret `galley-ops-front-envs` in the selected Region before building the static frontend. Terraform grants the GitHub deployment role read access to that secret. Set `frontend_secret_name` if the name differs, then review and apply the Terraform plan. A customer-managed KMS key may also require decrypt permission for the deployment role.

Supported keys are `NEXT_PUBLIC_BRAND_NAME`, `NEXT_PUBLIC_BRAND_SHORT_NAME`, `NEXT_PUBLIC_BRAND_DESCRIPTOR`, `NEXT_PUBLIC_BRAND_BADGE_LABEL`, `NEXT_PUBLIC_BRAND_CATEGORY_LABEL`, `NEXT_PUBLIC_BRAND_TAGLINE`, `NEXT_PUBLIC_PWA_NAME`, `NEXT_PUBLIC_PWA_SHORT_NAME` and `NEXT_PUBLIC_PWA_DESCRIPTION`. Values must be JSON strings. Unknown keys are rejected. These values are visible in the browser. Run the deployment workflow again after changing the secret to build a new immutable image.
