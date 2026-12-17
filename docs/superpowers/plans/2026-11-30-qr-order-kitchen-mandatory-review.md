# QR Menu Two-Part Name, Table Picker, Kitchen Sync & Mandatory Review Plan

**Goal:** Require two-part customer name and order type (Takeaway or selected Table 1-50) on QR menu checkout, sync QR & POS orders with KitchenView via PostgreSQL, and trigger a live ready notification + mandatory review lock on the customer's menu page when the kitchen marks the order ready.

**Architecture:** Add `kitchen_status`, `kitchen_ready_at`, and `customer_reviewed` columns to `orders` (backfilling existing rows to `ready`). Add `/api/kitchen/orders`, `/api/kitchen/orders/:orderId/ready`, and public `/api/menu/order/:orderId/status`. Poll kitchen orders in `CafeState`, and poll active order status in `qr_menu.html` with a non-dismissible review modal on `ready`.

---

### Task 1: Database Schema (`Backend/db.js`)
- Add `kitchen_status VARCHAR(30) NOT NULL DEFAULT 'ready'` (then alter default to `'pending'` for new rows, so existing historical orders aren't pushed into kitchen!).
- Add `kitchen_ready_at TIMESTAMP WITH TIME ZONE` and `customer_reviewed BOOLEAN NOT NULL DEFAULT FALSE`.
- Add partial/composite index `idx_orders_tenant_kitchen ON orders(tenant_id, kitchen_status, date_full)` for fast kitchen queries.

### Task 2: Backend Endpoints (`Backend/server.js`)
- `POST /api/menu/order`: require two-part `customer_name` (`split(/\s+/).filter(Boolean).length >= 2`), validate `table` when not takeaway, insert with `kitchen_status = 'pending'`.
- `POST /api/checkout`: insert with `kitchen_status = 'pending'`.
- `GET /api/kitchen/orders` (`isAuthenticated`): return pending orders for `req.tenantId`.
- `POST /api/kitchen/orders/:orderId/ready` (`isAuthenticated`): update `kitchen_status = 'ready', kitchen_ready_at = NOW()`.
- `GET /api/menu/order/:orderId/status`: public status endpoint returning `{ success: true, orderId, status, readyAt, reviewed, table, items }`.
- `POST /api/reviews`: accept optional `order_id`; when provided, set `customer_reviewed = TRUE` on that order.

### Task 3: Flutter Kitchen Sync (`Frontend/lib/state/cafe_state.dart`, `Frontend/lib/screens/kitchen_view.dart`)
- Add `loadKitchenOrders()` fetching `/api/kitchen/orders`, called in `bootstrap()`, `checkout()`, `deleteOrder()`, and on a periodic 5-second timer in `KitchenView` (disposed on unmount, converted to `StatefulWidget`).
- Update `finishKitchenOrder` to call `POST /api/kitchen/orders/${o.id}/ready` and reload kitchen orders.

### Task 4: QR Menu UI (`Backend/public/qr_menu.html`)
- Require two-part name in `#orderCustName` and validate before submit.
- Keep `dine_in` / `takeaway` tabs; for `dine_in`, replace free-text input with a clean `<select>` table picker (`طاولة 1`..`طاولة 50` with `-- اختر رقم الطاولة --`, preselected if `?table=` is in URL).
- Save active order in `localStorage`, show live status banner (`جاري التحضير ⏳` -> `طلبك جاهز 🎉`), poll `/api/menu/order/:orderId/status` every 4 seconds, and open mandatory review modal (`data-mandatory="true"`, no close/Escape/backdrop dismiss) until review is submitted.
