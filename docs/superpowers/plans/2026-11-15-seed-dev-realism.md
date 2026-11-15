# Seed Dev Realism Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make `seed_dev` produce a modest but realistic seafood restaurant catalog and a richer closed demo sale.

**Architecture:** Keep the existing command and stable `DEV - ...` identifiers. Expand its deterministic catalog data and update the existing ticket by adding catalog-backed lines and settlement items; retain legacy demo rows by renaming/updating them in place. Never clear data or invoke NFC-e/printing.

**Tech Stack:** Django management commands and ORM, PostgreSQL.

**Spec:** `docs/superpowers/specs/2026-11-15-seed-dev-realism-design.md`

## Global Constraints

- Only run with Django `DEBUG=True`.
- Reruns must preserve one demo catalog, one closed ticket, and consistent fully settled quantities.
- Use NCM records already loaded by migrations: `21069090` for prepared food, `20091200` for orange juice, `22021000` for guaraná, and `22030000` for beer.
- Keep all NFC-e fields blank and do not call the driver.
- Do not add or run automated tests in this task.

## Review Focus

- The first upgrade from the old seed must rename its category, dish, side dishes, and custom dish in place so the existing closed ticket keeps its foreign keys.
- A rerun must not restore quantities already consumed by settlement items.
- The settlement total must equal the sum of the five settled lines: R$ 377,00.
- Beverage rows use the bar department; prepared food uses the kitchen department.
- Existing records outside the stable `DEV - ...` identifiers remain untouched.

---

### Task 1: Expand the seed catalog and completed demo sale

**Files:**
- Modify: `service/common/management/commands/seed_dev.py`
- Modify: `README.md`

**Interfaces:**
- Preserve `python manage.py seed_dev`, `--username`, `--password`, and the `DEBUG=True` guard.
- Maintain one seeded order on ticket 9901, settled in full with all five order-line quantities at zero.

- [x] **Step 1: Upgrade existing seed catalog rows in place**

Rename the current demo category/dish/side dishes/custom dish to `DEV - Entradas`, `DEV - Camarão ao Alho e Óleo`, `DEV - Arroz branco`, `DEV - Salada da casa`, and `DEV - Porção personalizada de Camarão`. Update their existing translations and attributes; do not delete/recreate them.

- [x] **Step 2: Create the remaining catalog data idempotently**

Create the other 14 `Dish` rows with fixed prices and English translations:

| Category | Items |
| --- | --- |
| `DEV - Entradas` | Lula à Milanesa; Batata Frita |
| `DEV - Camarões` | Camarão Catupiry; Camarão à Grega |
| `DEV - Moquecas` | Moqueca de Peixes; Moqueca de Peixes com Camarão |
| `DEV - Peixes` | Anchova Grelhada; Linguado ao Molho de Alcaparras; Peixe à Moda |
| `DEV - Carnes e aves` | Filé ao Molho Madeira; Frango à Parmegiana |
| `DEV - Bebidas` | Suco de Laranja; Guaraná; Cerveja Heineken Longneck |

Use prices: Camarão ao Alho e Óleo 84.00; Lula 68.00; Batata 32.00; Catupiry 145.00; Grega 139.00; Moqueca de Peixes 128.00; Moqueca com Camarão 159.00; Anchova 118.00; Linguado 124.00; Peixe à Moda 99.00; Filé 92.00; Frango 78.00; Suco 14.00; Guaraná 9.00; Heineken 18.00. All foods use `21069090`, juice `20091200`, soda `22021000`, and beer `22030000`. Attach the appropriate existing/seeded category, department and side options.

- [x] **Step 3: Add a realistic selection of sides and plate options**

Keep the renamed rice and salad, add fries, pirão and sautéed vegetables, and create three stable options (seafood plate, moqueca, grilled fish), each with at most three sides. Attach them to dishes that take accompaniments and add the matching side selections to the relevant order lines.

- [x] **Step 4: Expand and fully settle the existing sale**

Preserve the current shrimp and custom-dish lines; add moqueca with shrimp, fillet with Madeira sauce, and orange juice. Set the five line prices to 84.00, 28.00, 159.00, 92.00 and 14.00; derive `full_value` and `final_value` as R$ 377.00. Create/update matching settlement items, reconcile each line against non-canceled settlement quantities, and finish with ticket 9901 closed. Keep NFC-e fields empty.

- [x] **Step 5: Update README and verify a repeat run**

Document that the command provides a curated 15-item catalog and a closed five-line sale. Run `seed_dev` twice and confirm the catalog counts remain 15 dishes/6 categories, exactly one demo ticket/order/settlement exists, five order lines are settled with quantity zero, the ticket is closed, and the settlement total is R$ 377.00. Run Django's system check; do not run automated test suites.
