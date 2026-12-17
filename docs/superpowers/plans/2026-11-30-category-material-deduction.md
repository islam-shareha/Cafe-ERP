# Category-Based Auto Warehouse Deduction Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Automatically deduct configured raw materials from `raw_materials` by product category when orders are placed via POS or QR menu, and restore them on order cancellation.

**Architecture:** Add a `category_material_rules` table linking each menu category to raw materials with `quantity_per_unit` (`NUMERIC(12, 3)`), store exact per-order deductions in `orders.material_deductions`, and execute atomic row-locked deductions/restorations in PostgreSQL transactions across `/api/checkout`, `/api/menu/order`, and `DELETE /api/orders/:orderId`. Expose rule management and auto-refreshed warehouse quantities in `WarehouseView`.

**Tech Stack:** Node.js + Express + PostgreSQL (`pg`), Flutter Web (`Provider`).

## Global Constraints
- Support 3 decimal places (`NUMERIC(12, 3)`) on `raw_materials.quantity`, `raw_materials.min_alert`, and `category_material_rules.quantity_per_unit` for gram/ml precision.
- Never block cashier/menu orders when a raw material reaches 0 (`GREATEST(0, ...)`).
- Tenant-isolated (`tenant_id` enforced on all rule queries, deductions, and restorations).

## Review Focus
- Concurrent orders updating the same `raw_materials` row (lock in `id ASC` order with `FOR UPDATE`).
- Cancelling an order after rules were changed/deleted (restore exact `orders.material_deductions`, not current rules).
- QR menu synthetic note items (`id: 9999`) must not cause deduction errors.
- Deleting a `raw_material` cascades to `category_material_rules` and refreshes UI rules list.
- Zero/negative `quantity_per_unit` or cross-tenant `material_id` rejected with `400`.

---

### Task 1: Database Schema & Seeded Cup Rules
- [ ] Upgrade `raw_materials.quantity` and `raw_materials.min_alert` to `NUMERIC(12, 3)` in `Backend/db.js`.
- [ ] Create `category_material_rules` table with unique `(tenant_id, category, material_id)` and `ON DELETE CASCADE`.
- [ ] Add `orders.material_deductions JSONB NOT NULL DEFAULT '[]'`.
- [ ] Seed default cup rules (`hot_drinks` -> paper cup `1`, `cold_drinks` & `juices` -> plastic cup `1`) when `category_material_rules` is empty for default tenant.

### Task 2: Backend Deduction Helpers & Rules CRUD API
- [ ] Add `GET /api/material-rules`, `POST /api/material-rules`, `DELETE /api/material-rules/:id` in `Backend/server.js`.
- [ ] Implement `deductRawMaterialsForOrder(client, tenantId, orderItems)` and `restoreRawMaterialsForOrder(client, tenantId, deductions)`.
- [ ] Wire deduction into `POST /api/checkout` and `POST /api/menu/order`, and restoration into `DELETE /api/orders/:orderId`.

### Task 3: Frontend Models, State, & Warehouse Rules UI
- [ ] Add `CategoryMaterialRule` in `Frontend/lib/models.dart`.
- [ ] Add rule CRUD methods and refresh `loadMaterials()` on checkout/order deletion in `Frontend/lib/state/cafe_state.dart`.
- [ ] Add "قواعد الخصم التلقائي حسب القسم" management panel in `Frontend/lib/screens/warehouse_view.dart`.

### Task 4: Build & End-to-End Verification
- [ ] Run `flutter analyze` and `flutter build web --release`, deploy to `Backend/flutter_web`, restart server.
- [ ] Test rule creation, decimal weight deduction (`0.25` kg fries) and cup deduction (`1` cup) via `/api/checkout` and `/api/menu/order`, and verify restoration via `DELETE /api/orders/:orderId` (cleaning up test order & restoring DB state).
