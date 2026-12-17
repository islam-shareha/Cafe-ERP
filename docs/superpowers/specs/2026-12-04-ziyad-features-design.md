# Ziyad POS Feature Integration Design Spec for ASCS Cafe

**Date:** 2026-12-04
**Target Workspace:** `c:\Users\Islam\Desktop\Reverso\cafe`
**Reference Source:** `c:\Users\Islam\Desktop\Reverso\Ziyad` (`POS_Backend` + `POS_Frontend`)

---

## 1. Architectural Decision

Keep `cafe`'s existing production stack (**Express 5 + PostgreSQL `pg` + Flutter Web/Desktop + Electron `DesktopApp`**) and extract new backend capabilities into modular ES modules under `Backend/modules/`, rather than rewriting the server into NestJS + Prisma.

**Why:**
- Preserves existing working features with zero regression risk: multi-tenant QR menu (`/menu`), live kitchen SSE (`/api/events`), table management, biometric attendance devices, Electron `DesktopApp` LAN launcher, and device licensing.
- Separates new domain logic into small, pure/testable modules instead of growing `server.js` (currently 3,837 lines).
- Reuses `cafe`'s existing `pg` connection pool, multi-tenant `req.tenantId` scoping, and SQL injection guard.

---

## 2. Included Feature Packages (Adapted from `Ziyad`)

Wholesale-only modules in `Ziyad` (`Traders`, 3 wholesale price tiers, 13-digit manufacturer barcode generator, multi-warehouse transfers, resell-to-vendor returns) are intentionally excluded as non-applicable to a cafe. The following 6 cafe-applicable packages are included:

### Package 1: Persistent Sessions, Granular Permissions & Local Upload Fallback
- **PostgreSQL `user_sessions` table:** Stores `{ token, user_id, username, role, tenant_id, active_tenant_id, expires_at }`. Server restarts no longer drop active sessions; disabling/deleting a user invalidates DB + in-memory session cache immediately.
- **Granular Cashier Permissions (`users.permissions` JSONB):**
  - Keys: `canViewReports`, `canManageWarehouse`, `canProcessReturns`, `canGiveDiscount`, `canManageBudget`, `canManagePayroll`.
  - `admin` and `super_admin` always resolve to all `true`.
  - Default cashier permissions preserve `canGiveDiscount: true` and default `false` for administrative controls.
  - Endpoints: `PUT /api/users/:username/permissions`, included in `/api/login`, `/api/me`, `/api/users`, `/api/cashier/add`.
- **Local Image Storage Fallback (`POST /api/upload-image`):**
  - If Cloudinary env vars are missing or Cloudinary upload errors, save `sharp`-compressed WebP image to `Backend/uploads/products/<uuid>.webp` and serve `/uploads` statically.
  - Frontend resolves relative `/uploads/...` URLs using `AppConfig.baseUrl`.

### Package 2: Treasury / Budget & Cash-Flow Ledger
- **PostgreSQL `budget_entries` table:** Stores `'INITIAL'`, `'ADJUSTMENT_INCOME'`, `'ADJUSTMENT_EXPENSE'` entries per `tenant_id` with `amount`, `category`, `description`, `entry_date`, `created_by`.
- **Financial & Cash-Flow Engine (`Backend/modules/budget.js`):**
  - `currentCapital = initialCapital + cashInflows - cashOutflows` since the latest `INITIAL` entry (or `startDate` if filtering report periods).
  - Cash Inflows: cash-paid POS orders (`payment_type` = cash, keeping visa/wallet tracked separately as electronic receipts) + manual `ADJUSTMENT_INCOME`.
  - Cash Outflows: manual `ADJUSTMENT_EXPENSE` + supplier invoice payments (`purchase_invoices.amount_paid` + `supplier_payments.amount_paid`) + payroll cash disbursements (`staff_transactions` with `type IN ('salary', 'advance')`) + customer cash refunds (`order_returns.refund_amount`).
  - Chronological unified cash-flow ledger merging all inflows and outflows.
- **API:** `GET /api/budget/report`, `POST /api/budget/initial`, `GET/POST/DELETE /api/budget/entries`, `GET /api/budget/cash-flow`.

### Package 3: Monthly Payroll Cycles & Settlement Guard
- **Schema update (`staff_transactions`):** Add `cycle_year` & `cycle_month` (backfilled from `date`), preserving existing `salary`, `advance`, `bonus`, `deduction` transaction types.
- **Monthly Calculation (`Backend/modules/payroll.js`):**
  - `netSalaryDue = baseSalary + totalBonuses - totalDeductions`
  - `totalPaid = totalAdvances + totalSalaryPayments`
  - `remainingSalary = netSalaryDue - totalPaid`
  - `isSettled = remainingSalary <= 0.01`
  - Enforce overpayment and already-settled validation on `salary` / `advance` transactions.
- **API & UI:** `GET /api/staff/:id/payroll?month=&year=`, monthly cycle picker & "صرف المتبقي" button inside `StaffScreen`.

### Package 4: Raw-Material Suppliers & Purchase Invoices
- **PostgreSQL tables (`tenant_id`-scoped):** `suppliers`, `purchase_invoices`, `purchase_invoice_items`, `supplier_payments`.
- **Transactional Stock & Cost Sync:**
  - Creating a purchase invoice atomically increments `raw_materials.quantity += item.quantity`, updates `price_per_kg` when `unit_cost > 0`, validates `amountPaid <= totalAmount`, and records payable debt (`remaining_amount`).
  - Recording a supplier payment validates `!is_paid` and `amount <= remaining_amount`.
  - Deleting a supplier is blocked with `409 Conflict` if purchase invoices exist.
- **API & UI:** CRUD `/api/suppliers`, `/api/purchases`, `/api/purchases/:id/payments`, surfaced cleanly in the Finance/Warehouse UI.

### Package 5: Multi-Tab POS, Suspended Drafts, Order Discounts Persistence & Customer Returns
- **Order Discount Persistence (`orders` columns):** Persist `discount_amount`, `discount_value`, `discount_type`, `tax_rate`, `returned_amount` on `POST /api/checkout`.
- **Multi-Tab POS + DB Drafts (`drafts` table):**
  - Backend CRUD `/api/drafts` + `POST /api/drafts/:id/checkout`.
  - Frontend `CafeState` manages multiple active POS tabs (`posTabs`) so cashiers can switch between customers seamlessly, plus save/restore suspended DB drafts.
- **Partial/Full Order Returns (`order_returns` table):**
  - Transactional validation in `POST /api/returns`: checks cumulative returned quantity `<=` sold quantity per item, computes proportional refund accounting for invoice discount, optionally restores `products.stock` only when `restoreStock === true` (e.g. bottled items), records reason (`تحضير غير مناسب` / `تالف أو مسكوب` / `طلب خاطئ` / `تغيير رأي العميل` / `أخرى`), and updates `orders.returned_amount`.
- **Bulk Price Adjustment:** `POST /api/products/bulk-price` (`percentage` + optional `category`) in `ProductsView`.

### Package 6: Date-Range Reporting, Excel Export (`.xlsx`), Low-Stock Alerts & Offline Arabic PDF
- **Reports Enhancement (`GET /api/reports?startDate=&endDate=`):** Preserves existing dashboard fields while adding date-range filtering, `periodReturns`, `periodExpenses`, `periodPayroll`, `periodNetProfit`, `lowStockProducts`, and `lowStockMaterials`.
- **Excel Export (`ExcelJS`):** `GET /api/reports/export/excel` & `GET /api/orders/export/excel` returning multi-sheet RTL `.xlsx` files.
- **Offline Arabic PDF:** Bundle `assets/fonts/Amiri-Regular.ttf` in `Frontend/pubspec.yaml` and replace `PdfGoogleFonts.cairo*()` in `receipt_printer.dart` with bundled `Amiri-Regular.ttf`, plus add `report_pdf_generator.dart` and selectable `showErrorDialog` helper in `ui.dart`.

---

## 3. Verification & Final Deliverables

1. Node test suite (`node --test Backend/tests/*.test.js`) covering all pure calculation & validation logic + HTTP route checks.
2. Live backend API smoke verification against PostgreSQL on `http://localhost:3000`.
3. `dart analyze lib test` (`No issues found!`) and `flutter test` passing with new widget/unit tests.
4. Production web build (`flutter build web --release`) copied to `cafe/Frontend/flutter_web`.
5. Comprehensive Arabic/technical Word summary report (`.docx`) delivered in `cafe/`.
