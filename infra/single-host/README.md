# Single-host deployment

A low-cost alternative to the managed AWS deployment: one Linux EC2 instance with Docker Compose. The [Terraform module and CI/CD guide](terraform/README.md) provisions the host and deployment dependencies. The Compose files below also work on an existing Linux host. DNS, certificates, printer connectivity and Telegram webhook cutover require explicit setup. The managed deployment in `infra/aws` remains independent.

## Architecture

| Component | Purpose |
| --- | --- |
| Nginx (`gateway`) | Static Next.js export, HTTP/HTTPS entry point, login rate limit, API/admin proxy and WebSocket proxy |
| Gunicorn (`web`) | Django HTTP application, one process with two threads initially |
| Daphne (`asgi`) | WebSockets |
| Celery (`worker-fast`) | `notifications,kitchen,bar,printing`, concurrency 5 |
| Celery (`worker-ai`) | `default`, concurrency 1 |
| PostgreSQL 17 | Existing RDS in the AWS deployment; optional `local-db` Compose profile for standalone installations |
| Redis 7 | Broker, cache and Channels, with AOF persistence in a named volume |

Five fast task slots are shared, with a separate slot for default/AI work. Queue names match the existing application routing; listing notifications first does not reserve capacity or guarantee priority. Long printing tasks can delay notifications. Prefetch is 1; it reduces reservations but does not guarantee strict ordering or prevent duplicate deliveries. Test printer concurrency before operational use.

Only Nginx publishes host ports. No ALB, NAT Gateway, Kong, ElastiCache or Fargate is required. This AWS installation retains the existing RDS and original application secrets. The existing managed infrastructure will continue to incur its own charges until it is separately stopped or removed.

For a file-by-file explanation, see the [Infrastructure Guide](INFRASTRUCTURE_GUIDE.md).

## Architecture diagram

CloudFront terminates public HTTPS and forwards requests to Nginx on EC2. Nginx serves the static frontend and forwards requests to Django and Daphne.

```mermaid
flowchart TB
    browser[Browser] -->|HTTPS / WSS| cf[CloudFront]
    telegram[Telegram] -->|HTTPS webhook| cf
    cf -->|HTTP origin| nginx
    subgraph aws[AWS]
        subgraph vpc[VPC]
            subgraph ec2[EC2 - Docker Compose]
                nginx[Nginx gateway<br/>Static frontend and reverse proxy]
                web[Django / Gunicorn]
                asgi[Daphne / WebSockets]
                fast[Celery fast<br/>5 concurrent tasks]
                ai[Celery AI<br/>1 concurrent task]
                redis[(Redis<br/>Broker and cache)]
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
        secrets[Secrets Manager] -->|Runtime configuration| ec2
        ecr[ECR] -->|Container images| ec2
        s3[(S3 releases and backups)]
        ec2 <--> s3
        transcribe[Amazon Transcribe]
    end
    vpn -->|Tailnet| printer[Restaurant printer driver]
    ai --> transcribe
    ai --> openai[OpenAI API]
    github[GitHub Actions] -->|OIDC / publish| ecr
    github -->|Systems Manager deploy| ec2
```

## Host requirements

- A Linux EC2 instance in the selected Region, with outbound internet access through a public subnet and Internet Gateway. Start by evaluating 2 vCPUs / 4 GiB RAM; this is a sizing hypothesis, not a capacity guarantee. Six Celery child processes plus the applications and database require memory monitoring.
- Docker Engine and the Compose plugin, installed using the [official instructions](https://docs.docker.com/engine/install/).
- An encrypted EBS volume with enough space for PostgreSQL, Redis, images and logs. Named volumes normally live on the Docker data directory on this volume. Verify the EC2 delete-on-termination setting and take independent backups before replacing the host.
- An instance role for Session Manager and, if voice transcription is used, `transcribe:StartStreamTranscription`. Set IMDSv2 required and the response hop limit to 2 so container SDKs can use the instance role. Do not copy AWS access keys into env files.
- Public ingress restricted to HTTP/HTTPS as required. Never open PostgreSQL, Redis or the application container ports to the internet.
- For a Tailscale printer, join the EC2 host to the tailnet and verify that Docker bridge traffic can reach the driver. The printer driver stays at the restaurant. Configure its actual URL; no personal IP is included here.

A single host is a single point of failure. A restart affects every component, and an EBS loss requires restoration from an external backup. A volume alone is not a backup.

## Configuration

For Secrets Manager injection and ECR deployments through GitHub Actions, use the [CI/CD guide](terraform/README.md). The steps below describe manual Compose operation.

For manual standalone use, run from the repository root with submodules checked out. After configuring the files, export `COMPOSE_PROFILES=local-db` in that shell to include the local PostgreSQL service. The AWS pipeline instead enables `printing-vpn` and uses RDS:

```bash
cd infra/single-host
umask 077
cp .env.example .env
cp service.env.example service.env
```

Edit these files locally; both are ignored by Git. Set a unique `COMPOSE_PROJECT_NAME` if another deployment exists on the same host, so containers and volumes do not overlap. Use strong, independent values for `DJANGO_SECRET_KEY` and `POSTGRES_PASSWORD`. Quote values containing dollar signs with single quotes in env files.

- `.env` controls Compose, image names, database credentials, concurrency and public origins.
- `service.env` holds integration values. Fill only the integrations you intend to enable; copy the required NFC-e issuer fields from `service/.env.example`, and use homologation credentials for homologation. PEM values may be single-quoted multiline strings. Keep actual keys and tokens outside Git.
- Existing Secrets Manager values are not automatically injected into Docker Compose. They must be retrieved securely on the host or entered into these ignored files. Updating a file requires recreating the affected containers. Restrict file permissions and protect host access.
- PostgreSQL initializes the user/password only when the volume is empty. Changing `.env` later does not rotate an existing database password; coordinate a database password change and container recreation.

For an isolated local HTTP smoke test, the defaults use `http://localhost` and `ws://localhost`. For a remote test, set `SITE_HOST` to the EC2 IP/hostname, set `PUBLIC_ORIGIN` and `NEXT_PUBLIC_API_BASE_URL` to its HTTP origin, and set `NEXT_PUBLIC_WS_BASE_URL` to the corresponding WebSocket origin. HTTP is for isolated testing; do not send production credentials over it. Browser features such as PWA installation and some camera APIs require HTTPS.

The frontend origins are embedded at build time. Changing them requires rebuilding the gateway image. Changing backend integration values does not require rebuilding its image, but does require recreating the containers.

## Build and initialize

Build on a development machine or CI runner when possible, then publish the two images and pull them on the EC2 host. Building Next.js and Python dependencies on the small production host competes with the database for resources. Pin release tags or digests for repeatable deployments.

```bash
docker compose config --quiet
docker compose build web gateway
```

To use previously published images, set `SERVICE_IMAGE` and `FRONTEND_IMAGE` and run `docker compose pull` instead. Authenticate to the image registry when necessary. The backend image must contain the matching service revision and collected static files.

For a NEW, EMPTY database only, start dependencies, apply migrations and create an administrator:

```bash
docker compose --profile local-db up -d --wait postgres redis
docker compose run --rm web python manage.py migrate
docker compose run --rm web python manage.py createsuperuser
docker compose up -d --no-build
docker compose ps
curl --fail http://localhost/health/
```

No migration runs automatically at container startup. To import an existing database, restore its PostgreSQL custom-format dump before applying any pending migrations. Use a separate test database and keep the current production deployment serving traffic until the replacement has been verified. Do not point both deployments at the same Telegram bot/webhook or printer queues during testing.

Frontend: `/`. Django admin: `/admin/`. API and Telegram webhook routes remain under `/api/`; WebSockets remain under `/ws/`. WhiteNoise serves Django admin static files directly from the backend image.

## RDS and original secrets

The AWS deployment sets `POSTGRES_HOST` to the existing private RDS endpoint and `POSTGRES_SSLMODE=verify-full`. Bootstrap downloads the public RDS CA bundle to `/etc/galley/rds-ca.pem`; deployments mount it read-only into the applications and database tools. PostgreSQL is not started locally unless the `local-db` profile is explicitly selected. Before a manual local test, download the public [RDS CA bundle](https://truststore.pki.rds.amazonaws.com/global/global-bundle.pem) to `rds-ca.pem`, or use the AWS bootstrap copy.

The runtime secret supports a `sources` list of original secret ARNs. Each deployment resolves those references on the host, including the latest RDS password, rather than keeping duplicated credentials. Only the installation-specific ARN mapping is stored in Secrets Manager. The EC2 role is scoped to those sources.

## HTTPS

For public use, obtain a trusted certificate matching your chosen hostname and install the complete certificate chain and private key in the ignored directory:

```text
certs/fullchain.pem
certs/privkey.pem
```

The override mounts that directory into Nginx; certificate issuance and automatic renewal are not configured by this folder. The AWS deployment uses CloudFront for public HTTPS and compose.cloudfront.yaml for the Nginx origin. Direct HTTPS is optional for standalone installations. Protect the key, arrange renewal, and reload Nginx after renewal. For the supplied redirect, keep the standard public ports 80 and 443.

Set the origins in `.env` to `https://YOUR-HOSTNAME` and `wss://YOUR-HOSTNAME` and build the gateway again. Then use BOTH files for subsequent deployment commands:

```bash
docker compose -f compose.yaml -f compose.tls.yaml config --quiet
docker compose -f compose.yaml -f compose.tls.yaml up -d --no-build
docker compose -f compose.yaml -f compose.tls.yaml exec gateway nginx -t
```

The HTTP configuration is for direct access to EC2. If a CDN or other proxy is added later, review client-IP and forwarded-protocol handling before relying on IP limits or secure-request detection. Telegram webhook registration needs a publicly accessible HTTPS endpoint.

## Rate limiting

Nginx limits `/api/users/token/` and `/api/users/token/refresh/` together to an average of 10 requests per minute per source IP, with a burst of 10 and HTTP 429 on excess. Tune this for shared restaurant IPs. This is an initial login protection, not a per-user AI budget. No new Django throttle or Kong dependency is introduced.

## Operations

```bash
docker compose logs --tail=100 -f web worker-fast worker-ai
docker stats
docker compose exec gateway nginx -t
```

Docker logs rotate at 10 MB, retaining up to three files per container. Monitor disk space, memory and burstable EC2 CPU credits. Container restart policies recover exited processes; they do not automatically restart a process just because a health check is unhealthy.

To apply backend env changes, recreate `web`, `asgi`, `worker-fast` and `worker-ai`. During upgrades, take a backup, stop workers before incompatible migrations, run migrations once, and recreate the applications with the new image. Use the TLS override in these commands when HTTPS is enabled.

```bash
docker compose up -d --no-build --force-recreate web asgi worker-fast worker-ai
```

## Database backups and recovery

Run a backup on the host:

```bash
bash scripts/backup.sh
```

The script creates a private custom-format PostgreSQL dump in the ignored `backups/` directory, removes partial files on failure, and optionally uploads the completed dump to S3:

```bash
BACKUP_S3_URI=s3://YOUR-BACKUP-BUCKET/postgres bash scripts/backup.sh
```

S3 upload requires AWS CLI and an instance role allowed to write to the chosen prefix. Configure bucket encryption, access restrictions and lifecycle retention. This script is not scheduled automatically: arrange a host timer/cron job, failure alerts and retention before real use. Select backup frequency according to acceptable data loss; daily backups can lose up to one day of orders. Local copies share the host's failure risk. Test restoration using an empty isolated database:

```bash
docker compose run --rm --no-deps -T db-tools pg_restore --no-owner --no-acl --single-transaction \
  < backups/YOUR-BACKUP.dump
```

Stop application writers and workers for a real restoration. Do not use `--clean` against an operational database. PostgreSQL dumps do not back up Redis queues, fiscal files or host configuration. Restoring old queue state can repeat printing/notifications; reconcile jobs before resuming workers.

`docker compose stop` stops containers but keeps volumes. `docker compose down` also keeps named volumes unless `--volumes` is supplied. **Never use `down --volumes` on a deployment whose data must be retained.** Stopping containers does not stop EC2, EBS or public IPv4 charges.
