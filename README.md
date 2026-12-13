# 🚢 🍤 Galley Ops

Galley Ops is a fully bootstrapped platform to digitize a family-owned restaurant, spanning from the public landing page to order dispatch and fiscal compliance. It began as a simple ticket-printing PWA and evolved into a complete system for menu management, orders, settlements, NFC-e emission, and internal dashboards.


## Quick overview

- **Astro landing page** with SEO, schema.org, and PT/EN/ES language switcher.
- **A4 printable menu** with editorial typography and trim marks.
- **Internal app** (Next.js 16, Tailwind, MUI, Radix, PWA) for building orders with role-based logins.
- **Django 5 backend** (DRF, Channels, Celery) issuing NFC‑e via SEFAZ in production.
- **FastAPI + pywin32 driver** that prints tickets and bills on ESC/P printers.
- **Postman collections** covering the entire ecosystem.

```
.
├── landing/      # Astro landing page (public menu + SEO)
├── a4-menu/      # Printable A4 menu
├── app/          # Internal Next.js PWA
├── service/      # Django backend + Celery + Channels
├── driver/       # FastAPI printing bridge
└── docs/         # Postman collections and docs
```

## Cloud architecture (AWS)

Reusable infrastructure lives in [`infra/aws/`](infra/aws/). Each installation configures its region, domains, resource names, and state backend in local files ignored by Git. The diagram shows the reference architecture; see the [deployment guide](infra/aws/DEPLOY.md). The landing page and physical printing driver run outside this infrastructure.

```mermaid
flowchart TB
    client[Customers and internal app] --> cdn
    dns[service.example.com<br/>configurable domain] -. future .-> alb

    subgraph aws[AWS - configured region]
        subgraph vpc[VPC 10.20.0.0/16]
            subgraph public[Public subnets - 2 zones]
                alb[Application Load Balancer<br/>Test HTTP; HTTPS after ACM validation]
                nat[NAT Gateway]
            end
            subgraph private_app[Private application subnets - 2 zones]
                web[ECS Fargate: Django web<br/>REST API]
                asgi[ECS Fargate: Daphne<br/>WebSockets /ws/*]
                default[ECS Fargate: Celery default]
                notifications[ECS Fargate: Celery notifications]
                printing[ECS Fargate: Celery printing<br/>3 processes; queues kitchen, bar, printing]
            end
            subgraph private_data[Private data subnets - 2 zones]
                rds[(RDS PostgreSQL 17<br/>Single-AZ)]
                redis[(ElastiCache Redis<br/>broker and channels)]
            end
            private_app --> nat
        end
        ecr[ECR<br/>service image] --> private_app
        secrets[Secrets Manager<br/>Django, RDS, Telegram, Tailscale] --> private_app
        private_app --> logs[CloudWatch Logs]
        acm[ACM<br/>custom domain certificate<br/>at cutover only] -. future HTTPS .-> alb
        app_bucket[(Private S3<br/>static app export)]
        cdn[CloudFront<br/>staging frontend and API] -. private read access .-> app_bucket
        state[S3<br/>Terraform remote state]
    end

    cdn -->|API and WebSockets| alb
    alb -->|REST| web
    alb -->|/ws/*| asgi
    web --> rds
    asgi --> redis
    default --> redis
    notifications --> redis
    printing --> redis
    default --> rds
    notifications --> rds
    printing --> rds
    printing -. Tailscale .-> driver[Local printing driver<br/>outside AWS]
```

**Per-installation configuration:** copy `terraform.tfvars.example` and `backend.hcl.example` to the corresponding local files ignored by Git, keeping actual values out of the repository. Restaurant secrets and operational settings live in AWS Secrets Manager. Each environment controls whether its services are running. LangChain uses OpenAI to interpret orders and Amazon Transcribe for speech recognition.

## Module highlights

### Landing (`landing/`)
- Built with **Astro 5** (static SSR), sitemap, and SEO-ready metadata.
- PT‑BR / EN / ES copy persisted via localStorage for returning visitors.
- `/menu` consumes `PUBLIC_MENU_API`, mirroring the same menu used internally.
- Makefile targets (`build`, `deploy`, nginx helpers) streamline deployments.

### Printable menu (`a4-menu/`)
- Pure HTML/CSS with tuned `@page`, margins, and Playfair + Manrope typography.
- Book-style layout (responsive columns) used to generate PDFs for the tables.

### Internal app (`app/`)
- **Next.js 16** exported as a static PWA (using `@ducanh2912/next-pwa`).
- Tailwind + Radix + shadcn components themed for the restaurant identity.
- Hooks (`useMenu`, `useTables`, `useAuth`) handle authenticated fetches, WebSockets, and QR scanning.
- `OrderContext` persists order data locally and emits idempotent payloads.
- Dashboard prints the 10% service report and shows tables in real time.

### Backend (`service/`)
- **Django 5 + DRF** REST API, Channels for WebSockets, Celery queues (`default`, `notifications`, `kitchen`, `bar`, `printing`).
- Core apps: `menu`, `orders`, `nfce` (PyNFe + certificate A1 for SEFAZ).
- Issues official NFC‑e invoices in production.
- Role-based logins (waiter, cashier, admin) with tailored permissions.
- Celery tasks send Telegram alerts, trigger printers, and refresh open tables.
- `docker-compose.yml` runs web, ASGI, three Celery workers, and Redis locally.

### Printing driver (`driver/`)
- **FastAPI** service that receives payloads and hands them to pywin32 scripts.
- Dedicated scripts for bar, kitchen, bill, and daily dashboard printing.
- Printer selection via environment variables with standardized error handling.

### Docs (`docs/`)
- Postman collections (`service.postman_collection.json`, `printer.postman_collection.json`) covering auth, menu, orders, settlements, dashboard, and printer endpoints.
- README explains the required environment variables and import instructions.

## Cloning the repository

The project uses Git submodules for the backend and supporting components. Clone everything in one step:

```bash
git clone --recurse-submodules https://github.com/jmarcosbs/galley-ops
```

If you already cloned without submodules, run this inside the cloned directory:

```bash
git submodule update --init --recursive
```

## How to run

> Each directory ships its own README/Makefile; below is the condensed version.

### Running the app, service, and driver together

Docker Compose v2 is required. In a fresh clone, create local configuration files from the examples:

```bash
cp -n .env.example .env
cp -n app/.env.local.example app/.env.local
cp -n driver/.env.example driver/.env
cp -n service/.env.example service/.env
```

Compose also starts PostgreSQL 16 and persists data in the `postgres_data` volume. The root `.env` defines `POSTGRES_DB`, `POSTGRES_USER`, `POSTGRES_PASSWORD`, and the published port; example values are fictitious and intended only for local development. On ECS, Transcribe uses the task role and OpenAI uses a key injected from Secrets Manager. For local development, configure AWS access for your environment. Then, from the repository root:

```bash
docker compose up -d --build
```

The root Compose file defines the app, driver, Django, ASGI, three Celery workers, Celery Beat, Redis, and PostgreSQL. Use `service/docker-compose.yml` to start only the backend; in that mode, set `POSTGRES_HOST` in `service/.env` to an external database.

- App: `http://localhost:3000`
- Service API: `http://localhost:8002`
- Service WebSocket: `ws://localhost:8006`
- Driver: `http://localhost:8000` (`/health` to check availability)

In the root Compose setup, the driver runs in logging mode: endpoints accept payloads and write them to the logs without accessing a printer. Follow the logs with:

```bash
docker compose logs -f driver
```

Stop the stack with `docker compose down`.

#### Development seed data

With Compose running and migrations applied, create sample data to explore the application:

```bash
docker compose exec service python manage.py seed_dev
```

The command creates a local superadmin (`devadmin` / `devadmin123`), a sample menu with 15 dishes and drinks, side dishes, and a closed ticket with five items. The settlement is simulated (BRL 377.00), contains no XML or NFC-e issuance data, and sends no jobs to the printing driver. Seeding does not delete data and can be repeated. Override credentials with `--username` and `--password`. The command requires `DEBUG=True`.

### Running components separately

1. **Backend** – configure `service/.env` and run `docker compose up` in `service/`. The API is available at `http://localhost:8002` and WebSocket at `http://localhost:8006`. If the driver runs directly on the host, set `PRINTER_SERVER_URL=http://host.docker.internal:8000` in `service/.env`.
2. **Internal app** – in `app/`, create `.env.local` with `NEXT_PUBLIC_API_BASE_URL` and `NEXT_PUBLIC_WS_BASE_URL`, then run `npm install && npm run dev`.
3. **Landing** – run `npm install && npm run dev` in `landing/` (port 4321). The Makefile provides deployment helpers.
4. **Driver** – on Windows, configure printer names in `driver/.env`, install `requirements.txt`, and run `uvicorn main:app`. The desktop configuration app also provides a live viewer for installed service logs.
5. **A4 menu** – open `a4-menu/index.html` in a browser or save/print it as a PDF.

## Branding customization

- **Landing (Astro)** – all public information (name, slogan, address, social links, SEO, PT/EN/ES copy) is read from the `PUBLIC_BRAND_*` variables defined in `landing/.env`. The `landing/src/data/brand.ts` module centralizes the parsing and can be extended to other fields.
- **Internal app (Next.js)** – create `app/.env.local` from `app/.env.local.example` and set `NEXT_PUBLIC_BRAND_*` / `NEXT_PUBLIC_PWA_*` to update headers, login, and PWA metadata without touching the code.
- **Printed material and menu import** – the menus in `a4-menu/` and the menu loader in `service/menu/management/commands/` use sample names (e.g., “House Shrimp”). Adjust the texts freely or replicate your menu.
- **Collections + driver** – `docs/*.postman_collection.json` and `driver/README.md` now describe the API generically. Update the sample fields (`company_name`, `company_address`, etc.) for each client.
  

## Status & next steps

- Live in production, fully replacing the old paper-and-pen workflow.
- Tangible gains in service speed and bill settlement.
- Roadmap: automated tests, monitoring, new operational reports.
- The project remains active and keeps evolving.

## Preview 

<div align="center">
  <img src="https://github.com/user-attachments/assets/10f04383-28e0-4f73-89e9-b15dab5cba23" alt="Screen 1" width="220" style="margin:0 10px 10px 0;" />
  <img src="https://github.com/user-attachments/assets/421f51b5-0a7e-44a9-a127-a4ad8d2e5de5" alt="Screen 2" width="220" style="margin:0 10px 10px 0;" />
  <img src="https://github.com/user-attachments/assets/7d55acda-74c5-4636-bf1f-adc53622673e" alt="Screen 7" width="220" style="margin:0 10px 10px 0;" />
  <img src="https://github.com/user-attachments/assets/62ff2b3c-808c-4f5a-b68b-14d5bfb346f8" alt="Screen 3" width="220" style="margin:0 10px 10px 0;" />
  <img src="https://github.com/user-attachments/assets/157d4edc-26e3-4fdb-913b-198e1c224ad6" alt="Screen 4" width="220" style="margin:0 10px 10px 0;" />
  <img src="https://github.com/user-attachments/assets/7b195907-9cb4-4e36-8a11-27bc7f0fe5b3" alt="Screen 5" width="220" style="margin:0 10px 10px 0;" />
  <img src="https://github.com/user-attachments/assets/00b29dab-56b7-488c-a7bc-d4aba30ff790" alt="Screen 6" width="220" style="margin:0 10px 10px 0;" />
</div>




