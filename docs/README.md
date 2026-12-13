# The `docs` directory

This directory contains Postman collections for testing Galley Ops services (backend and printing driver) without the app or dashboard. Import the preconfigured requests and replace environment-specific values such as URLs, tokens, and UUIDs.

## Importing into Postman

1. Open Postman and click **Import**.
2. Choose **File** and select the desired JSON file in `docs/`.
3. Set the variables listed below under **Variables** after importing.
4. Run requests as needed.

> Use Postman environments such as `Local` and `Staging` to switch base URLs and credentials between environments.

## `service.postman_collection.json` (backend API)

The main collection targets the Django backend in `service/`. The default `baseUrl` is `http://localhost:8002`, matching the local `docker-compose.yml` configuration.

### Supported variables

- `baseUrl`: API base URL (for example, `http://localhost:8002`).
- `accessToken` and `refreshToken`: JWT tokens issued by the authentication endpoints.
- `dishUuid`, `sideDishUuid`, `dishOrderUuid`, `settlementUuid`: actual UUIDs returned by the API. Replace these with values from list responses to avoid 404 errors.

### Included endpoints

- `POST /api/users/token/`: authenticates a user through SimpleJWT and returns `access` and `refresh` tokens.
- `POST /api/users/token/refresh/`: renews the access token without resending credentials.
- `GET /api/menu/`: returns the complete menu, including categories, dishes, and side dishes.
- `POST /api/order/`: opens or reuses a ticket and records new items.
- `GET /api/open-tables/`: lists tables with open or partially paid orders (requires JWT).
- `POST /api/ticket-settlement/`: processes full or partial settlement. The status becomes `closed` when no items remain, or `partially_paid` otherwise. **Requirement:** the backend expects `additions_percentage = 10` (fixed service charge) and accepts an optional `discounts_percentage`.
- `POST /api/tickets/update/`: updates the table number or location while a ticket is open.
- `POST /api/ticket-settlement/{{settlementUuid}}/reprint/`: requests another bill print through the integrated driver.

Sample payloads show the format accepted by the backend. Adjust `ticket`, `dishes`, quantities, and notes to match the actual workflow captured by the dashboard or waiter app.

## `printer.postman_collection.json` (driver API)

This collection targets the printing driver in `driver/`. It defaults to `base_url = http://localhost:8000`, the port used by `uvicorn main:app --host 0.0.0.0 --port 8000`.

### Included endpoints

- `GET /health`: checks whether the driver is online.
- `POST /print-bar`: prints only `bar` department items on the printer configured through `BAR_PRINTER`.
- `POST /print-kitchen`: prints `kitchen` department items on the printer configured through `KITCHEN_PRINTER`.
- `POST /print-bill`: prints the final bill (items, service fee, totals, and fiscal information) using the configured bill printer and logo.

For Windows installations, saved printer selections take precedence over environment variables. The JSON payloads follow the examples in `driver/README.md`. Update dynamic fields such as table, items, taxes, and NFC-e access keys to match the actual order before calling an endpoint.

When adding collections or updating endpoints, include both the `.postman_collection.json` file and any corresponding README instructions in your changes.
