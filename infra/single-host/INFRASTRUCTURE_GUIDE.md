# Single-host infrastructure guide

This guide explains the files used to operate Galley Ops on one EC2 host. It is a reference for the current repository configuration. AWS resources can differ from local files until a reviewed Terraform plan is applied and a release is deployed.

## 1. Architecture and request flow

The public CloudFront distribution provides HTTPS. It forwards requests to Nginx on the EC2 host over HTTP. Nginx serves the exported Next.js frontend and routes application requests to the appropriate container. The existing private RDS PostgreSQL database and Secrets Manager remain managed AWS services.

```mermaid
flowchart TB
    browser[Browser] -->|HTTPS / WSS| cf[CloudFront]
    telegram[Telegram] -->|HTTPS webhook| cf
    subgraph aws[AWS]
        subgraph vpc[VPC]
            subgraph host[EC2 - Docker Compose]
                nginx[Nginx / static frontend]
                web[Django / Gunicorn]
                asgi[Daphne]
                fast[Celery fast - concurrency 5]
                ai[Celery AI - concurrency 1]
                redis[(Redis)]
                vpn[Tailscale proxy]
                nginx -->|API and admin| web
                nginx -->|WebSockets| asgi
                web <--> redis
                asgi <--> redis
                fast <--> redis
                ai <--> redis
                fast --> vpn
            end
            db[(Private RDS PostgreSQL)]
            web --> db
            fast --> db
            ai --> db
        end
        secrets[Secrets Manager]
        ecr[ECR]
        s3[(S3 releases and backups)]
        transcribe[Amazon Transcribe]
    end
    cf -->|HTTP origin| nginx
    host -->|Read runtime settings| secrets
    ecr -->|Images| host
    host <--> s3
    vpn -->|Tailnet| printer[Restaurant printer driver]
    ai --> transcribe
    ai --> openai[OpenAI API]
    gh[GitHub Actions] -->|OIDC and image push| ecr
    gh -->|Release bundle| s3
    gh -->|Systems Manager| host
```

1. A browser opens the CloudFront HTTPS address. CloudFront connects to the EC2 origin.
2. Nginx serves static HTML, JavaScript and assets for the frontend. It proxies API and admin requests to Gunicorn and WebSocket connections to Daphne.
3. Django stores application data in RDS. Redis provides the Celery broker, result backend and Channels messaging.
4. The fast worker consumes notifications, kitchen, bar and printing queues. Five execution slots are shared across these queues. The AI worker consumes the default queue with one slot. Queue order does not guarantee notification priority.
5. Printing requests can pass through the Tailscale HTTP proxy to the restaurant driver. The physical driver runs outside AWS.

The EC2 host is a single point of failure. RDS and the retained EBS volume have separate lifecycles. CloudFront HTTPS protects the browser connection; the configured origin connection is HTTP. Review origin access and transport requirements before changing the public network configuration.

## 2. File map

| File | Responsibility |
| --- | --- |
| `compose.yaml` | Defines containers, environment, volumes, health checks and dependencies. |
| `compose.cloudfront.yaml` | Overrides Nginx configuration for CloudFront-origin traffic. |
| `compose.tls.yaml` | Optional direct TLS configuration for standalone hosts. |
| `frontend.Dockerfile` | Builds the static Next.js frontend and packages it with Nginx. |
| `nginx/*.conf` | Defines entry points, routing, proxy headers and login rate limits. |
| `scripts/deploy.sh` | Runs a release on EC2 using Docker Compose. |
| `scripts/render-runtime.py` | Resolves runtime secrets and writes private environment files. |
| `scripts/frontend-config.py` | Reads public branding settings and passes them into the frontend build. |
| `scripts/backup.sh` | Creates a PostgreSQL dump and optionally uploads it to S3. |
| `terraform/*.tf` | Provisions the host and supporting AWS resources. |
| `../../.github/workflows/single-host-deploy.yml` | Builds, publishes and deploys releases. |
| `tests/` | Tests runtime rendering and frontend configuration validation. |

## 3. Docker Compose

### `compose.yaml`

- **Project name** — `COMPOSE_PROJECT_NAME` controls container and named-volume names. Changing it can create new empty volumes, so preserve it on an existing host.
- **Logging anchor** — `x-logging` configures Docker's local log driver with 10 MB files and three files per container. YAML anchors reuse this configuration.
- **Backend anchor** — `x-backend` shares the backend image, build context, environment file, database settings, Redis settings, RDS CA mount and restart policy. The `service.env` file supplies integration settings. Explicit `environment` entries override matching values from the file.
- **Gateway** — `gateway` runs Nginx with the frontend image. It publishes the host HTTP port and mounts the Nginx configuration. It waits for healthy web and ASGI containers.
- **Web** — `web` starts Gunicorn with a configurable process count, two threads and a 120-second timeout. The health check requests the internal health endpoint.
- **ASGI** — `asgi` starts Daphne for WebSockets. It shares the backend image and runtime configuration.
- **Fast worker** — `worker-fast` consumes the four operational queues with configurable concurrency and prefetch 1. Its HTTP proxy supports printer access over Tailscale.
- **AI worker** — `worker-ai` consumes the default queue with separate concurrency. It shares Redis with the fast worker.
- **PostgreSQL** — `postgres` belongs to the optional `local-db` profile. AWS uses the retained RDS database. Do not enable the local profile accidentally on the AWS host.
- **Tailscale** — `tailscale` belongs to the `printing-vpn` profile. It runs in userspace mode and exposes an internal HTTP proxy. Its state persists in a named volume.
- **Database tools** — `db-tools` belongs to the `tools` profile. It provides PostgreSQL client tools for backup and restore.
- **Redis** — `redis` stores broker and cache data locally. AOF persistence writes to a named volume. The health check runs `redis-cli ping`.
- **Volumes** — `redis_data`, `tailscale_data` and `postgres_data` persist container data. On AWS, Docker data resides on the separate EBS data disk.

Only Nginx publishes application ports to the host. Do not publish Redis or PostgreSQL to the internet. A health check reports container health; Docker's restart policy alone does not restart a merely unhealthy process.

### Overrides

`compose.cloudfront.yaml` replaces the gateway's default Nginx configuration with `cloudfront.conf`. Use it with `-f compose.yaml -f compose.cloudfront.yaml` for the AWS deployment.

`compose.tls.yaml` adds port 443 and mounts a certificate directory for a standalone direct HTTPS installation. It requires a trusted certificate and private key with matching hostname. Certificate issuance and renewal are outside this configuration.

## 4. Nginx

- `nginx/cloudfront.conf` listens on port 80. It sets the upstream scheme to HTTPS because CloudFront terminates viewer TLS. It configures WebSocket upgrade handling and the login rate-limit zone. The viewer address header is used for rate limiting; this relies on restricting origin access to trusted CloudFront traffic.
- `nginx/http.conf` is the standalone HTTP entry point. It uses the direct client address and actual connection scheme.
- `nginx/https.conf` redirects HTTP to HTTPS and loads the certificate and key from the mounted directory.
- `nginx/routes.conf` contains shared routes. `root` and `try_files` locate exported frontend files. Docker DNS resolves the web and ASGI service names. API, admin, static Django files and health requests go to Gunicorn. WebSocket requests go to Daphne with upgrade headers. Login and token refresh share a rate-limit zone. The 404 handler serves the exported error page.

CloudFront should forward the headers needed by the application. Direct access to the origin can allow forged forwarding headers if the security group permits it. Review `ingress_cidrs` and actual security-group rules before applying changes.

## 5. Frontend build and branding

`frontend.Dockerfile` uses Node 22 to install dependencies with `npm ci`, copies selected project files and runs the Next.js static build. The final stage copies `out/` into an Nginx image. Local environment files are deliberately excluded from the image.

The API and WebSocket origins and supported `NEXT_PUBLIC_BRAND_*` and `NEXT_PUBLIC_PWA_*` values are build arguments. The workflow reads the JSON secret named `galley-ops-front-envs` through `frontend-config.py`. That script rejects unknown keys and non-string values, then passes approved settings to Docker. Missing settings use defaults in `app/src/config/brand.ts`.

These values become public browser content. Never put passwords or tokens in `NEXT_PUBLIC_*` settings. Changing branding requires a new frontend image and deployment. The workflow includes the branding configuration in the release hash so changing the secret can produce a new immutable image tag.

## 6. Terraform

Run Terraform from `infra/single-host/terraform`. Terraform compares configuration, state and AWS resources. Always review a plan before applying it.

### `terraform.tf`

The `terraform` block selects the Terraform and AWS provider versions and configures the S3 backend with encryption and state locking. The provider uses the selected Region and restricts the allowed AWS project ID. Default tags identify resources managed by Terraform. The partition data source builds compatible ARN prefixes.

### `variables.tf`

Variables define the Region, project ID, resource prefix, availability zone, AMI, instance size and disk size. Other inputs identify the retained VPC, public subnet, database security group and application secret ARNs. GitHub settings identify the repository, environment and existing OIDC provider. `frontend_secret_name` selects the branding secret. Defaults are used only when no override is supplied.

### `host.tf`

- `aws_ebs_volume.data` creates an encrypted gp3 disk with destruction protection.
- `aws_instance.host` creates Ubuntu EC2 with the selected AMI, security group, IAM profile and encrypted root disk. Standard CPU credits avoid surplus-credit charges. IMDSv2 is required; the hop limit supports container access to instance credentials.
- `user_data` renders the bootstrap template with the data-volume ID and Region. Changes can replace the instance because `user_data_replace_on_change` is enabled.
- `aws_volume_attachment.data` attaches the retained disk. The instance must be stopped before detaching it.
- `aws_eip.host` associates a stable public IPv4 address with EC2. Public IPv4 and EBS can incur charges even when the instance is stopped.

### `network.tf`

The host security group controls network traffic. HTTP and HTTPS rules are generated from `ingress_cidrs`. The optional CloudFront rule references AWS's origin-facing managed prefix list. The `cloudfront_only` flag controls that rule; it does not remove CIDR rules. Restrict `ingress_cidrs` appropriately for CloudFront-only access. The outbound rule permits connections to external services. The database ingress rule allows PostgreSQL port 5432 from the host security group.

### `iam.tf`

The EC2 role and instance profile give the host permissions without storing access keys. The SSM attachment enables Systems Manager administration. The host policy permits ECR image downloads, Transcribe streaming, reads of configured secrets, release downloads and backup uploads.

The GitHub OIDC provider allows GitHub Actions to obtain temporary credentials. An existing provider can be reused. The deploy role trusts the exact repository and GitHub environment. Its policy permits ECR publishing, reading the frontend branding secret, uploading release bundles and issuing SSM commands to the host. Restrict GitHub environment deployment branches to main.

### `storage.tf`

ECR repositories hold backend and frontend images with immutable tags. Lifecycle rules retain recent images. Private S3 buckets hold release bundles and backups, block public access and use server-side encryption. Lifecycle rules expire releases after 14 days and backups after 30 days. The runtime Secrets Manager resource creates the secret container; its value is populated outside Terraform.

### `outputs.tf`

Outputs expose resource identifiers, including the instance ID, public IP, origin hostname, ECR URLs, bucket names, runtime secret ARN and GitHub deploy role ARN. Use `terraform output` to view them. Outputs do not contain secret values.

### Bootstrap and local files

`bootstrap.sh.tftpl` installs operating-system packages, Docker, Compose and AWS CLI. It locates the EBS disk, formats it only when no filesystem or signature is detected, mounts it by UUID and configures Docker's data directory. A systemd dependency requires the mount before Docker starts. It downloads the RDS CA bundle and writes a completion marker. Inspect `/var/log/galley-bootstrap.log` through SSM if bootstrap fails.

`backend.hcl.example` shows the remote state bucket, key and Region. Copy it to the ignored `backend.hcl`. `terraform.tfvars.example` provides placeholder installation values for the ignored `terraform.tfvars`. The lock file records provider versions and checksums and should be versioned. State, plans, local variables and backend configuration are ignored by Git.

```bash
cd ~/github/galley-ops/infra/single-host/terraform
AWS_PROFILE=galley-ops terraform init -backend-config=backend.hcl
terraform fmt -check
terraform validate
AWS_PROFILE=galley-ops terraform plan
```

Use the existing backend configuration for this module. Never point it at the state key of `infra/aws`. Applying a plan changes real resources and may incur costs.

## 7. Secrets and runtime configuration

`runtime.example.json` illustrates the runtime secret structure. `compose` contains deployment settings and `service` contains Django integration settings. Values must be strings. The optional `sources` list references other Secrets Manager entries so the host can read current values at deployment time.

A source has a `section`, `id` and either a destination `key`, an optional `json_key`, or `all: true` to merge a JSON object. `uppercase` can uppercase keys when merging. The EC2 role must be allowed to read every referenced secret.

`render-runtime.py` reads the runtime JSON from standard input, resolves source references and checks allowed Compose keys. It verifies that frontend origins match the build origins. It escapes values for Compose and writes `.env` and `service.env` with mode 0600. It avoids printing secret values.

`.env.example` and `service.env.example` are templates for manual standalone use. Real env files, certificates, backups and build origins are ignored. On AWS, the deployment generates env files from Secrets Manager.

Changing a backend setting such as `PRINTER_SERVER_URL` in its source secret requires a new runtime render and recreation of the affected containers. A plain container restart keeps its original environment. No backend image rebuild is needed for an environment-only change.

## 8. Deployment pipeline

`.github/workflows/single-host-deploy.yml` is manually triggered from GitHub Actions on main, using the `single-host` GitHub environment.

1. Checkout retrieves the repository and submodules.
2. Variable validation checks the required AWS identifiers and public origins.
3. OIDC obtains temporary AWS credentials.
4. Tests validate runtime handling. The workflow reads the frontend branding secret and calculates an immutable release tag from the source revision, origins and branding.
5. Docker builds and checks the backend, builds the frontend and pushes missing tags to ECR.
6. A bundle containing Compose files, Nginx configuration, scripts and build origins is uploaded to the release bucket.
7. Systems Manager runs the deployment on EC2 and the workflow polls its status.

`deploy.sh` checks the bootstrap marker and takes a deployment lock. It downloads and extracts the release, renders secrets, authenticates to ECR and selects the CloudFront Compose override by default. It checks the Compose project name to protect existing volumes, pulls images and stops application writers. If Django migrations are pending, it backs up PostgreSQL before applying them. It starts containers, checks Nginx and the health endpoint, then updates the active release symlink.

A database migration is not automatically rolled back. If a deployment fails, inspect the SSM command output and container logs before retrying. GitHub workflow changes must be committed and present on main before GitHub can execute them.

## 9. Operations

Connect through Systems Manager and work in `/opt/galley/current` on the host. Use the same Compose files and project name as the deployed release.

```bash
cd /opt/galley/current
docker compose -f compose.yaml -f compose.cloudfront.yaml ps
docker compose -f compose.yaml -f compose.cloudfront.yaml logs --tail=100 web
docker compose -f compose.yaml -f compose.cloudfront.yaml logs --tail=100 worker-fast
docker compose -f compose.yaml -f compose.cloudfront.yaml logs --tail=100 worker-ai
docker compose -f compose.yaml -f compose.cloudfront.yaml exec -T gateway nginx -t
```

Avoid printing `.env`, `service.env` or full Compose config in logs because they contain credentials. Use `docker stats` and disk monitoring to track host capacity.

`backup.sh` runs `pg_dump` in the database-tools container, writes a private temporary file and renames it after completion. Set `BACKUP_S3_URI` to upload the dump to S3. The deployment uses it before pending migrations. Regular backup scheduling and restore testing require separate setup. RDS automated backups remain independent.

The Python tests can be run locally with `python3 -m unittest discover -s infra/single-host/tests -v`. They cover secret rendering, validation and frontend settings. They do not replace an end-to-end deployment test.

## 10. Configuration reference

### Compose environment

| Setting | Effect |
| --- | --- |
| `COMPOSE_PROJECT_NAME` | Stable namespace for containers, networks and volumes. |
| `SERVICE_IMAGE` / `FRONTEND_IMAGE` | Exact image references rendered for a release. |
| `POSTGRES_HOST`, `POSTGRES_DB`, `POSTGRES_USER`, `POSTGRES_PASSWORD` | Database connection used by Django and database tools. |
| `POSTGRES_SSLMODE` | PostgreSQL TLS verification mode. AWS uses `verify-full` with the mounted CA bundle. |
| `DJANGO_SECRET_KEY` | Django signing key. Keep it stable and private. |
| `SITE_HOST` | Hostname accepted by Django and used in application domain settings. |
| `PUBLIC_ORIGIN` | Browser origin used for CSRF and CORS configuration. |
| `NEXT_PUBLIC_API_BASE_URL` / `NEXT_PUBLIC_WS_BASE_URL` | Frontend build origins. Runtime values must match the built image. |
| `WEB_CONCURRENCY` | Number of Gunicorn processes. Each has two threads in the supplied configuration. |
| `FAST_CONCURRENCY` / `AI_CONCURRENCY` | Maximum simultaneous Celery executions for each worker. |
| `TS_AUTHKEY` | Tailscale enrollment key. Keep it private. |
| `PRINTER_HTTP_PROXY` | HTTP proxy used by the fast worker to reach the printer network. |
| `PRINTER_SERVER_URL` | Printer destination in the backend integration settings. |

The `service` section supplies integration values such as Telegram tokens, chat IDs, AI settings and NFC-e credentials. A printer URL and the proxy URL serve different purposes. Check which source secret supplies each value before editing it. Source values override matching entries in the runtime JSON during rendering.

### Terraform inputs

| Input | Effect |
| --- | --- |
| `aws_region`, `aws_account_id` | Select the Region and guard against applying to the wrong AWS project. |
| `resource_prefix` | Prefix for newly managed resource names. Changing it can replace resources. |
| `availability_zone` | Zone for the retained EBS data disk; it must match the host's subnet zone. |
| `ami_id`, `instance_type` | Select the operating-system image and EC2 size. Changes can replace the instance. |
| `data_disk_gib` | Size of the separate data disk. Shrinking an EBS volume is not supported. |
| `vpc_id`, `public_subnet_id` | Existing network used by EC2. |
| `database_security_group_id` | Existing RDS security group receiving the host's PostgreSQL ingress rule. |
| `ingress_cidrs` | Additional public web access rules. Review actual values; the default permits all IPv4 addresses. |
| `cloudfront_only` | Adds the CloudFront prefix-list ingress rule when true. It does not disable the CIDR rules. |
| `application_secret_arns` | Additional secrets the EC2 role can read. |
| `github_repository`, `github_environment` | Restrict which GitHub workflow identity can assume the deploy role. |
| `existing_github_oidc_arn` | Reuse an existing GitHub OIDC provider. |
| `frontend_secret_name` | Name of the JSON branding secret read by the build role. |

## 11. Deploy and troubleshooting

A new secret value is read when the relevant build or runtime rendering step runs. A container restart alone does not replace its environment. For a backend-only setting, rebuild is unnecessary. Recreate the affected containers with the refreshed environment. The full workflow also builds images and may run pending database migrations.

For a branding change, run **Deploy single host** from GitHub Actions on main after the workflow and code have been published. Frontend branding is embedded at build time. The deployment role needs access to the branding secret. A customer-managed KMS key may require additional decrypt permission.

If the workflow fails before building, check the GitHub environment variables, OIDC trust and secret permissions. If it fails during SSM deployment, inspect the command invocation and the relevant container logs. A health response confirms the HTTP health route only. Test login, WebSockets and integrations separately.

Never paste secret values into issue reports or terminal logs. Avoid `docker compose config` without `--quiet` on a host containing real environment files. Do not run `docker compose down --volumes` on the active deployment because it can delete Redis and Tailscale state.

## 12. Supporting files

- `.gitignore` excludes local env files, certificates, backups and generated runtime files.
- `terraform/.gitignore` excludes local state, plans, variables and backend configuration.
- `terraform/.terraform.lock.hcl` pins provider selections and checksums for reproducible initialization.
- `tests/test_runtime.py` checks secret resolution, required settings, origin consistency and safe env serialization.
- `tests/test_frontend_config.py` checks the public branding allowlist and rejects unexpected or invalid values.
- `terraform/README.md` contains installation and CI/CD setup instructions.
- The single-host README covers local Compose usage and links to this guide.
