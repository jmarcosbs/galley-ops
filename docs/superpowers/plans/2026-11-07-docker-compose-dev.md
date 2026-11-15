# Docker Compose local Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Start the Next.js app, FastAPI driver, and existing Django service stack through one root Docker Compose command, with print endpoints logging payloads instead of accessing a physical printer.

**Architecture:** Add a root Compose file that declares the app, driver, Django API, ASGI, Celery workers, Redis, and PostgreSQL in one `services` section. Add a driver log mode that avoids importing Windows-only modules, while retaining the current physical mode. Document startup, required environment files, ports, and the Compose version requirement.

**Tech Stack:** Docker Compose v2.24+, Node 22, Python 3.11, Next.js, FastAPI, existing Django/Channels/Celery/Redis stack.

**Spec:** `docs/superpowers/specs/2026-11-07-docker-compose-dev-design.md`

## Global Constraints

- Treat this configuration as local development.
- Run PostgreSQL 16 in Compose with a named persistent volume.
- In test mode, print endpoints write the payload to stdout and do not access printers.
- The app uses localhost API and WebSocket URLs because browser requests originate on the developer's machine.
- The service reaches the driver by its Compose service name.
- Declare the backend containers directly in the root Compose file.
- Keep `service/docker-compose.yml` available for running the backend separately.

## Review Focus

- `DRIVER_PRINT_MODE=log`: driver module imports must not load `pywin32`-dependent printer modules; owned by Task 1.
- `DRIVER_PRINT_MODE` unset or set to physical mode: existing print handlers still dispatch to their existing modules; owned by Task 1.
- Missing `service/.env`: startup instructions must make the required environment setup clear; owned by Task 3.
- Host and container URLs differ: browser-facing app URLs use localhost while service-to-driver uses `driver`; owned by Task 2.
- App package installation must persist across container restarts: use a named volume for `node_modules`; owned by Task 2.

---

### Task 1: Make the driver runnable in log-only mode

**Files:**
- Create: `driver/Dockerfile`
- Modify: `driver/main.py`
- Modify: `driver/requirements.txt`

**Interfaces:**
- Consumes: `DRIVER_PRINT_MODE` environment variable; supported values are `log` and `windows`, with `windows` as the default.
- Produces: each print endpoint either writes its validated payload as UTF-8 JSON to stdout in `log` mode or calls the existing printer function in `windows` mode.

- [ ] Add a Python 3.11 driver image that installs `requirements.txt` and starts Uvicorn on `0.0.0.0:8000`.
- [ ] Mark `pywin32` as a Windows-only requirement so Linux images install the rest of the driver dependencies.
- [ ] Move printer-module imports behind dispatch so log mode never imports modules that require `pywin32`.
- [ ] Route all four print endpoints through one dispatch helper; in log mode it prints `model_dump()` as JSON with `ensure_ascii=False` and flushes stdout.
- [ ] Preserve the current printer function mapping for bar, kitchen, bill, and dashboard when mode is `windows`.

### Task 2: Add the root Compose stack

**Files:**
- Create: `docker-compose.yml`
- Modify: `.env.example`
- Modify: `service/docker-compose.yml`
- Modify: `service/.env.example`
- Modify: `service/requirements.txt`

**Interfaces:**
- Consumes: the existing service Compose file and the driver log mode from Task 1.
- Produces: app at port 3000, driver at port 8000, service REST API at port 8002, and service WebSocket at port 8006.

- [ ] Declare Django API, ASGI, three Celery worker, and Redis services in the root Compose file using shared `service` build and environment configuration.
- [ ] Define the app with Node 22, `npm ci`, `npm run dev -- --hostname 0.0.0.0`, source bind mount, and named `/app/node_modules` volume.
- [ ] Set browser-facing app URLs to `http://localhost:8002` and `ws://localhost:8006`.
- [ ] Define the driver using `driver/Dockerfile`, set `DRIVER_PRINT_MODE=log`, and publish port 8000.
- [ ] Pass `PRINTER_SERVER_URL=http://driver:8000` to the backend containers so service requests reach the driver over the Compose network.
- [ ] Add PostgreSQL 16 with a healthcheck and named persistent storage; point backend containers at `postgres` and wait for PostgreSQL/Redis health.

### Task 3: Document the root workflow

**Files:**
- Modify: `README.md`

**Interfaces:**
- Consumes: the root Compose services and their ports from Task 2.
- Produces: copy-pastable local setup and startup instructions.

- [ ] Add the supported Docker Compose version, environment-file setup for `service/.env`, and the root startup command.
- [ ] Document the app, driver, API, and WebSocket URLs.
- [ ] Document that driver print requests log payloads in the root Compose workflow and that PostgreSQL data persists in a named volume.

## Verification Policy

No automated tests are added or run for this infrastructure request. The live Compose stack is restarted after the fixes to inspect the affected service and worker logs.
