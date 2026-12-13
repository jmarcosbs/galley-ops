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

## Arquitetura em nuvem (AWS)

A infraestrutura reutilizavel esta em [`infra/aws/`](infra/aws/). A regiao, os dominios, os nomes dos recursos e o backend de estado sao configurados por instalacao em arquivos locais ignorados. O diagrama mostra a arquitetura de referencia; consulte o [guia de deploy](infra/aws/DEPLOY.md). A landing page e o driver fisico permanecem fora dessa infraestrutura.

```mermaid
flowchart TB
    client[Clientes e app interno] --> cdn
    dns[service.example.com<br/>dominio configuravel] -. futuro .-> alb

    subgraph aws[AWS - regiao configurada]
        subgraph vpc[VPC 10.20.0.0/16]
            subgraph public[Sub-redes publicas - 2 zonas]
                alb[Application Load Balancer<br/>HTTP de teste; HTTPS apos ACM]
                nat[NAT Gateway]
            end
            subgraph private_app[Sub-redes privadas da aplicacao - 2 zonas]
                web[ECS Fargate: Django web<br/>API REST]
                asgi[ECS Fargate: Daphne<br/>WebSockets /ws/*]
                default[ECS Fargate: Celery default]
                notifications[ECS Fargate: Celery notifications]
                printing[ECS Fargate: Celery impressao<br/>3 processos; filas kitchen, bar, printing]
            end
            subgraph private_data[Sub-redes privadas de dados - 2 zonas]
                rds[(RDS PostgreSQL 17<br/>Single-AZ)]
                redis[(ElastiCache Redis<br/>broker e canais)]
            end
            private_app --> nat
        end
        ecr[ECR<br/>imagem do service] --> private_app
        secrets[Secrets Manager<br/>Django, RDS, Telegram, Tailscale] --> private_app
        private_app --> logs[CloudWatch Logs]
        acm[ACM<br/>certificado do dominio proprio<br/>somente no corte] -. HTTPS futuro .-> alb
        app_bucket[(S3 privado<br/>export estatico do app)]
        cdn[CloudFront<br/>front e API de homologacao] -. leitura privada .-> app_bucket
        state[S3<br/>estado remoto do Terraform]
    end

    cdn -->|API e WebSockets| alb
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
    printing -. Tailscale .-> driver[Driver local de impressao<br/>fora da AWS]
```

**Configuracao por instalacao:** copie os exemplos `terraform.tfvars.example` e `backend.hcl.example` para os arquivos locais ignorados, mantendo os valores reais fora do repositorio. Os segredos e dados operacionais do restaurante ficam no AWS Secrets Manager. O estado ligado/desligado dos servicos depende da configuracao de cada ambiente. LangChain usa OpenAI para interpretar pedidos e Amazon Transcribe para voz.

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

## Clonando o repositório

O projeto possui submódulos git essenciais para o backend e utilitários. Ao clonar, execute o comando abaixo para baixar tudo em um só passo:

```bash
git clone --recurse-submodules https://github.com/jmarcosbs/galley-ops
```

Se alguém já tiver feito `git clone` simples, basta rodar dentro da pasta clonada:

```bash
git submodule update --init --recursive
```

## How to run

> Each directory ships its own README/Makefile; below is the condensed version.

### App, service e driver juntos

Requer Docker Compose v2. Em um clone limpo, crie os arquivos locais a partir dos exemplos:

```bash
cp -n .env.example .env
cp -n app/.env.local.example app/.env.local
cp -n driver/.env.example driver/.env
cp -n service/.env.example service/.env
```

O Compose também sobe PostgreSQL 16 e persiste os dados no volume `postgres_data`. O `.env` da raiz define `POSTGRES_DB`, `POSTGRES_USER`, `POSTGRES_PASSWORD` e a porta publicada; os valores de exemplo são fictícios e servem apenas para desenvolvimento local. Em ECS, o Transcribe usa a task role e a OpenAI usa uma chave injetada pelo Secrets Manager; para desenvolvimento local, configure acesso AWS de forma apropriada ao seu ambiente. Depois, na raiz:

```bash
docker compose up -d --build
```

O Compose raiz declara o app, o driver, Django, ASGI, os três workers Celery, Celery Beat, Redis e PostgreSQL. O arquivo `service/docker-compose.yml` continua disponível para subir apenas o backend; nesse modo, configure `POSTGRES_HOST` em `service/.env` para apontar para um banco externo.

- App: `http://localhost:3000`
- API do service: `http://localhost:8002`
- WebSocket do service: `ws://localhost:8006`
- Driver: `http://localhost:8000` (`/health` para verificar disponibilidade)

No Compose raiz, o driver fica em modo de log: os endpoints recebem os payloads e os escrevem nos logs sem acessar uma impressora. Para acompanhar:

```bash
docker compose logs -f driver
```

Encerre com `docker compose down`.

#### Seed de desenvolvimento

Com o Compose no ar e as migrations aplicadas, crie dados fictícios para navegar pela aplicação:

```bash
docker compose exec service python manage.py seed_dev
```

O comando cria um usuário superadmin local (`devadmin` / `devadmin123`), um cardápio demonstrativo com 15 pratos e bebidas, acompanhamentos e um ticket encerrado com cinco itens. A liquidação é simulada (R$ 377,00) e não contém XML nem dados de emissão de NFC-e; nenhum trabalho é enviado ao driver de impressão. O seed não apaga dados e pode ser executado novamente. Para trocar as credenciais, informe `--username` e `--password`. O comando só funciona com `DEBUG=True`.

### Rodar os componentes separadamente

1. **Backend** – configure `service/.env` e execute `docker compose up` em `service/`. API em `http://localhost:8002`, WebSocket em `http://localhost:8006`. Se o driver estiver rodando diretamente no host, defina `PRINTER_SERVER_URL=http://host.docker.internal:8000` em `service/.env`.
2. **Internal app** – dentro de `app/`, crie `.env.local` com `NEXT_PUBLIC_API_BASE_URL` + `NEXT_PUBLIC_WS_BASE_URL`, depois execute `npm install && npm run dev`.
3. **Landing** – execute `npm install && npm run dev` em `landing/` (porta 4321). O Makefile ajuda no deploy.
4. **Driver** – em Windows, configure `driver/.env` com os nomes das impressoras, instale `requirements.txt` e execute `uvicorn main:app`.
5. **A4 menu** – abra `a4-menu/index.html` no navegador ou salve/imprima como PDF.

## Branding customization

- **Landing (Astro)** – all public information (name, slogan, address, social links, SEO, PT/EN/ES copy) is read from the `PUBLIC_BRAND_*` variables defined in `landing/.env`. The `landing/src/data/brand.ts` module centralizes the parsing and can be extended to other fields.
- **Internal app (Next.js)** – create `app/.env.local` from `app/.env.local.example` and set `NEXT_PUBLIC_BRAND_*` / `NEXT_PUBLIC_PWA_*` to update headers, login, and PWA metadata without touching the code.
- **Printed material and menu import** – the menus in `a4-menu/` and the cardápio loader in `service/menu/management/commands/` use sample names (e.g., “Camarão da Casa”). Adjust the texts freely or replicate your menu.
- **Collections + driver** – `docs/*.postman_collection.json` and `driver/README.md` now describe the API generically. Update the sample fields (`company_name`, `company_address`, etc.) for each client.
  

## Status & next steps

- Live in production, fully replacing the old paper-and-pen workflow.
- Tangible gains in service speed and bill settlement.
- Roadmap: automated tests, monitoring, new operational reports.
- The project remains active and keeps evolving.

## Preview 

<div align="center">
  <img src="https://github.com/user-attachments/assets/10f04383-28e0-4f73-89e9-b15dab5cba23" alt="Tela 1" width="220" style="margin:0 10px 10px 0;" />
  <img src="https://github.com/user-attachments/assets/421f51b5-0a7e-44a9-a127-a4ad8d2e5de5" alt="Tela 2" width="220" style="margin:0 10px 10px 0;" />
  <img src="https://github.com/user-attachments/assets/7d55acda-74c5-4636-bf1f-adc53622673e" alt="Tela 7" width="220" style="margin:0 10px 10px 0;" />
  <img src="https://github.com/user-attachments/assets/62ff2b3c-808c-4f5a-b68b-14d5bfb346f8" alt="Tela 3" width="220" style="margin:0 10px 10px 0;" />
  <img src="https://github.com/user-attachments/assets/157d4edc-26e3-4fdb-913b-198e1c224ad6" alt="Tela 4" width="220" style="margin:0 10px 10px 0;" />
  <img src="https://github.com/user-attachments/assets/7b195907-9cb4-4e36-8a11-27bc7f0fe5b3" alt="Tela 5" width="220" style="margin:0 10px 10px 0;" />
  <img src="https://github.com/user-attachments/assets/00b29dab-56b7-488c-a7bc-d4aba30ff790" alt="Tela 6" width="220" style="margin:0 10px 10px 0;" />
</div>




