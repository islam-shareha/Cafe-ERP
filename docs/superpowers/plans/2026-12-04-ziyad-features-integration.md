# Ziyad POS Features Integration Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Integrate the 6 cafe-applicable operational, accounting, POS, reporting, and infrastructure packages reverse-engineered from `Ziyad` into `cafe`'s Express + PostgreSQL + Flutter stack without breaking any existing POS, QR menu, kitchen SSE, biometric attendance, or Electron workflows.

**Architecture:** Modular ES modules under `Backend/modules/` (cleanly separated from `Backend/server.js` startup/listen so services and routes are directly testable via `node --test`), idempotent `CREATE TABLE IF NOT EXISTS` / `ALTER TABLE` schema migrations in `Backend/db.js`, Flutter models/state/screens aligned cleanly with `CafeState`, `AuthState`, and `CafeShell`, and a bundled offline `Amiri-Regular.ttf` font for Arabic PDFs.

**Tech Stack:** Node.js (ESM), Express 5, PostgreSQL (`pg`), `exceljs`, `sharp`, `multer`, Flutter 3, `provider`, `go_router`, `pdf`, `printing`, `docx` (for final Word report).

**Spec:** `c:\Users\Islam\Desktop\Reverso\cafe\docs\superpowers\specs\2026-12-04-ziyad-features-design.md`

---

## Global Constraints

- Express 5 + PostgreSQL `pg` + `bcryptjs` + `sharp` + Flutter 3 Web/Desktop (`cafe` stack preserved; NO NestJS rewrite).
- Every DB table and query MUST strictly scope by `tenant_id` (derived from `req.tenantId` via `resolveTenantId(req)`).
- Keep all existing routes, JSON response fields, `sales_decisions.js`, QR menu `/menu`, kitchen SSE, biometric attendance, and `DesktopApp` compatibility intact.
- Preserve existing `canGiveDiscount: true` default on cashier accounts unless explicitly turned off by admin.
- Workspace has no `.git` repository (`has_git=False`); verify each task cleanly with automated tests and static checks rather than `git commit`.

## Review Focus

1. **Cumulative Over-Return & Discount Scaling (`order_returns`):** Locking the order `FOR UPDATE`, preventing total returned qty across multiple partial returns for the same `(order_id, product_code)` from exceeding sold qty, and scaling item refund when the invoice carried a discount.
2. **Monthly Payroll Double-Counting / Overpayment (`staff_transactions`):** Separating `bonuses` (adds to `netSalaryDue`) from cash outflows (`advances + salary`), and blocking `salary`/`advance` payments that exceed `remainingSalary` or hit an already-settled month cycle.
3. **Supplier Debt & Stock Atomicity (`suppliers`, `purchase_invoices`):** Blocking `amountPaid > totalAmount` or payment `> remainingAmount`, blocking supplier deletion when purchase invoices exist (`409`), and atomically updating `raw_materials.quantity` inside PostgreSQL transactions.
4. **Tenant Isolation on Drafts & Multi-Tab Checkout:** Rejecting cross-tenant `draft_id` access or draft checkout without an active shift before mutating `drafts` or `products.stock`.
5. **Local Upload Safety & Offline Arabic PDF Font:** Ignoring user-supplied `originalname` paths when saving `.webp` to `Backend/uploads/products/` via `crypto.randomUUID()`, and replacing `PdfGoogleFonts.cairo*()` with bundled `assets/fonts/Amiri-Regular.ttf`.

---

### Task 1: Database Schema Migrations & Dependencies Setup

**Files:**
- Modify: `c:\Users\Islam\Desktop\Reverso\cafe\Backend\package.json` (via `npm install exceljs`)
- Modify: `c:\Users\Islam\Desktop\Reverso\cafe\Backend\db.js`
- Copy Asset: `Ziyad/POS_Frontend/assets/fonts/Amiri-Regular.ttf` -> `cafe/Frontend/assets/fonts/Amiri-Regular.ttf`
- Modify: `c:\Users\Islam\Desktop\Reverso\cafe\Frontend\pubspec.yaml`
- Test: `c:\Users\Islam\Desktop\Reverso\cafe\Backend\tests\db_schema.test.js`

**Interfaces:**
- Produces: PostgreSQL tables `user_sessions`, `budget_entries`, `suppliers`, `purchase_invoices`, `purchase_invoice_items`, `supplier_payments`, `drafts`, `order_returns`; altered columns on `users.permissions`, `orders.{discount_amount, discount_value, discount_type, tax_rate, returned_amount}`, `staff_transactions.{cycle_year, cycle_month}`.

- [ ] **Step 1: Install `exceljs` in `cafe/Backend`, copy `Amiri-Regular.ttf` into `cafe/Frontend/assets/fonts/`, register font in `pubspec.yaml`, and run `flutter pub get --offline`**
- [ ] **Step 2: Write failing schema inspection test in `Backend/tests/db_schema.test.js` verifying `initDb()` defines all new tables and columns**
- [ ] **Step 3: Run `node --test Backend/tests/db_schema.test.js` and confirm failure on missing schema definitions**
- [ ] **Step 4: Add idempotent `CREATE TABLE IF NOT EXISTS` / `ALTER TABLE ... ADD COLUMN IF NOT EXISTS` / indexes in `cafe/Backend/db.js`**
- [ ] **Step 5: Run `node --check Backend/db.js && node --test Backend/tests/db_schema.test.js` and verify PASS**

---

### Task 2: Persistent Sessions, Granular Permissions & Local Upload Fallback (`Backend`)

**Files:**
- Create: `c:\Users\Islam\Desktop\Reverso\cafe\Backend\modules\auth_permissions.js`
- Create: `c:\Users\Islam\Desktop\Reverso\cafe\Backend\modules\local_uploads.js`
- Modify: `c:\Users\Islam\Desktop\Reverso\cafe\Backend\server.js` (wire persistent sessions, `hasPermission` middleware, `/api/users/:username/permissions`, `/uploads` static serving + Cloudinary->local fallback in `/api/upload-image`, `bulk-price`)
- Test: `c:\Users\Islam\Desktop\Reverso\cafe\Backend\tests\auth_permissions.test.js`

**Interfaces:**
- `DEFAULT_CASHIER_PERMISSIONS`: `{ canViewReports: false, canManageWarehouse: false, canProcessReturns: false, canGiveDiscount: true, canManageBudget: false, canManagePayroll: false }`
- `normalizePermissions(raw, role) -> PermissionsObject`
- `hasPermission(poolOrAuth, permKey)` Express middleware
- `persistSession(pool, cacheMap, token, sessionData)`, `loadSession(pool, cacheMap, token)`, `revokeUserSessions(pool, cacheMap, username)`
- `saveLocalProductImage(sharpCompressFn, inputBuffer, uploadsDir) -> { url, filename }`

- [ ] **Step 1: Write failing unit tests in `Backend/tests/auth_permissions.test.js` for permission normalization, admin override, middleware 403/next, local upload UUID storage**
- [ ] **Step 2: Run `node --test Backend/tests/auth_permissions.test.js` -> FAIL**
- [ ] **Step 3: Implement `Backend/modules/auth_permissions.js` and `Backend/modules/local_uploads.js`, then wire into `Backend/server.js`**
- [ ] **Step 4: Run `node --check Backend/server.js && node --test Backend/tests/*.test.js` -> PASS**

---

### Task 3: Backend Core Calculation & Validation Modules (`budget.js`, `payroll.js`, `suppliers.js`, `drafts.js`, `returns.js`, `reports_export.js`)

**Files:**
- Create: `c:\Users\Islam\Desktop\Reverso\cafe\Backend\modules\payroll.js`
- Create: `c:\Users\Islam\Desktop\Reverso\cafe\Backend\modules\budget.js`
- Create: `c:\Users\Islam\Desktop\Reverso\cafe\Backend\modules\suppliers.js`
- Create: `c:\Users\Islam\Desktop\Reverso\cafe\Backend\modules\drafts.js`
- Create: `c:\Users\Islam\Desktop\Reverso\cafe\Backend\modules\returns.js`
- Create: `c:\Users\Islam\Desktop\Reverso\cafe\Backend\modules\reports_export.js`
- Test: `c:\Users\Islam\Desktop\Reverso\cafe\Backend\tests\ziyad_modules.test.js`

**Interfaces:**
- `computePayrollSummary(baseSalary, transactions)` -> `{ baseSalary, totalAdvances, totalBonuses, totalDeductions, totalSalaryPayments, netSalaryDue, totalPaid, remainingSalary, isSettled }`
- `validatePayrollPayment(summary, type, amount)` -> `{ ok, error }`
- `computeCapitalAndSummary({ initialCapital, cashSales, electronicSales, manualIncomes, manualExpenses, supplierPayments, payrollOutflows, customerRefunds, productGrossProfit, totalDiscounts })`
- `computeReturnItemAmounts({ orderedQty, previouslyReturnedQty, returnQty, unitPrice, unitCost, orderSubtotal, orderDiscountAmount })`
- `buildReportsExcelBuffer({ reports, orders, returns, cashFlow, tenantName }) -> Promise<Buffer>`
- `buildOrdersExcelBuffer({ orders, tenantName }) -> Promise<Buffer>`
- Express Router factories: `createBudgetRouter(...)`, `createPayrollHelpers(...)`, `createSuppliersRouter(...)`, `createDraftsRouter(...)`, `createReturnsRouter(...)`.

- [ ] **Step 1: Write comprehensive failing TDD unit tests in `Backend/tests/ziyad_modules.test.js` covering payroll settlement/bonus math, budget cashflow/capital math, scaled discount returns + over-return prevention, supplier debt validation, and `ExcelJS` buffer generation**
- [ ] **Step 2: Run `node --test Backend/tests/ziyad_modules.test.js` -> FAIL**
- [ ] **Step 3: Implement the 6 clean modules in `Backend/modules/*.js`**
- [ ] **Step 4: Run `node --test Backend/tests/*.test.js` -> ALL PASS**

---

### Task 4: Wire All New Routes & Enhanced `/api/checkout`, `/api/orders`, `/api/reports`, `/api/staff` into `Backend/server.js`

**Files:**
- Modify: `c:\Users\Islam\Desktop\Reverso\cafe\Backend\server.js`

**Interfaces:**
- Preserves existing request/response shapes while adding:
  - `POST /api/checkout`: accepts/persists `discountAmount`, `discountValue`, `discountType`, `taxRate`; emits low-stock SSE when material drops `<= min_alert`.
  - `GET /api/orders`: supports optional `?startDate=&endDate=`, includes `discountAmount`, `discountValue`, `discountType`, `taxRate`, `returnedAmount`.
  - `GET /api/orders/export/excel`, `GET /api/reports/export/excel`
  - `GET /api/reports?startDate=&endDate=`: adds `period*` breakdown, `periodReturns`, `periodExpenses`, `periodPayroll`, `periodNetProfit`, `lowStockProducts`, `lowStockMaterials`.
  - `POST /api/products/bulk-price` (`{ percentage, category? }`)
  - Permission checks (`hasPermission(...)`) on reports, budget, suppliers/purchases, warehouse mutations, returns, payroll.
  - Mounted routers: `/api/budget/*`, `/api/suppliers/*`, `/api/purchases/*`, `/api/drafts/*`, `/api/returns/*`, `GET /api/staff/:id/payroll`, updated `GET /api/staff` & `POST /api/staff/:id/transactions`.

- [ ] **Step 1: Wire `createBudgetRouter`, `createSuppliersRouter`, `createDraftsRouter`, `createReturnsRouter`, `payroll`, `reports_export`, `bulk-price`, and `checkout`/`orders`/`reports`/`staff` enhancements into `Backend/server.js`**
- [ ] **Step 2: Run `node --check Backend/server.js && node --test Backend/tests/*.test.js` -> PASS**
- [ ] **Step 3: Verify live route wiring with mocked or real DB integration test / HTTP check**

---

### Task 5: Frontend Core (`models.dart`, `AuthState`, `CafeState`, `ui.dart`, `receipt_printer.dart`, `report_pdf_generator.dart`)

**Files:**
- Modify: `c:\Users\Islam\Desktop\Reverso\cafe\Frontend\lib\models.dart`
- Modify: `c:\Users\Islam\Desktop\Reverso\cafe\Frontend\lib\state\auth_state.dart`
- Modify: `c:\Users\Islam\Desktop\Reverso\cafe\Frontend\lib\state\cafe_state.dart`
- Modify: `c:\Users\Islam\Desktop\Reverso\cafe\Frontend\lib\ui.dart` (add selectable `showErrorDialog` modeled on `Ziyad/error_dialog.dart`)
- Modify: `c:\Users\Islam\Desktop\Reverso\cafe\Frontend\lib\services\receipt_printer.dart` (offline bundled `Amiri-Regular.ttf`, show discount line)
- Create: `c:\Users\Islam\Desktop\Reverso\cafe\Frontend\lib\services\report_pdf_generator.dart` (offline Arabic financial PDF generator)
- Modify: `c:\Users\Islam\Desktop\Reverso\cafe\Frontend\lib\config.dart` (URL helper `mediaUrl(String raw)`)

**Interfaces:**
- Models: `UserPermissions`, `PosTabSession`, `OrderDraft`, `OrderReturn`, `Supplier`, `PurchaseInvoice`, `PurchaseInvoiceItem`, `BudgetReport`, `BudgetEntry`, `CashFlowItem`, `PayrollCycleSummary`; updated `Order` (`discountAmount`, `discountValue`, `discountType`, `taxRate`, `returnedAmount`) and `AppUser` (`permissions`).
- `AuthState.hasPermission(String key) -> bool`
- `CafeState`: multi-tab `posTabs`, `activeTabIndex`, `addPosTab()`, `switchPosTab()`, `closePosTab()`, `drafts`, `loadDrafts()`, `saveCurrentTabAsDraft()`, `resumeDraft()`, `deleteDraft()`, `returns`, `loadReturns()`, `createOrderReturn()`, `budgetReport`, `cashFlow`, `budgetEntries`, `suppliers`, `purchases`, etc.
- `printReceipt(Order o, ...)` uses `rootBundle.load('assets/fonts/Amiri-Regular.ttf')` offline.

- [ ] **Step 1: Add unit tests in `Frontend/test/ziyad_models_test.dart` for `UserPermissions`, `Order` discount parsing, `PayrollCycleSummary`, and multi-tab `CafeState`**
- [ ] **Step 2: Run `flutter test test/ziyad_models_test.dart` -> FAIL**
- [ ] **Step 3: Implement model updates, `AuthState.hasPermission`, `CafeState` multi-tab/drafts/finance/suppliers/returns methods, `mediaUrl`, `showErrorDialog`, offline `receipt_printer.dart`, and `report_pdf_generator.dart`**
- [ ] **Step 4: Run `dart analyze lib test` & `flutter test --no-pub` -> PASS**

---

### Task 6: Frontend Screens & Navigation (`PosView`, `HistoryView`, `ReportsView`, `StaffScreen`, `UsersScreen`, `WarehouseView`, `ProductsView`, `FinanceView`, `SuppliersView`, `CafeShell`)

**Files:**
- Modify: `c:\Users\Islam\Desktop\Reverso\cafe\Frontend\lib\screens\cafe_shell.dart` (add Finance/الخزينة & Suppliers/الموردين والمشتريات tabs + permission-aware side menu)
- Modify: `c:\Users\Islam\Desktop\Reverso\cafe\Frontend\lib\screens\pos_view.dart` (Multi-tab bar + "+ طلب جديد" + "حفظ كمسودة" + "المسودات المعلّقة" drawer/dialog + permission check on discount)
- Modify: `c:\Users\Islam\Desktop\Reverso\cafe\Frontend\lib\screens\receipt_dialog.dart` (discount/offline print integration)
- Modify: `c:\Users\Islam\Desktop\Reverso\cafe\Frontend\lib\screens\history_view.dart` (date filter, discount & returned badge, "عمل مرتجع" partial/full return dialog with reason & stock restore toggle, Excel export button)
- Modify: `c:\Users\Islam\Desktop\Reverso\cafe\Frontend\lib\screens\reports_view.dart` (date-range filter, net profit after expenses/payroll/returns KPIs, low-stock alerts card, "تصدير Excel" & "طباعة تقرير PDF" offline buttons)
- Modify: `c:\Users\Islam\Desktop\Reverso\cafe\Frontend\lib\screens\staff_screen.dart` (Monthly Payroll Cycle selector, net salary / advances / bonuses / deductions / remaining summary, "صرف المتبقي" settlement action)
- Modify: `c:\Users\Islam\Desktop\Reverso\cafe\Frontend\lib\screens\users_screen.dart` (Cashier granular permissions switches)
- Modify: `c:\Users\Islam\Desktop\Reverso\cafe\Frontend\lib\screens\products_view.dart` ("تعديل جماعي للأسعار %" dialog + resolve `/uploads/...` images)
- Modify: `c:\Users\Islam\Desktop\Reverso\cafe\Frontend\lib\screens\warehouse_view.dart` (Low-stock alerts filter/banner + permission gate)
- Create: `c:\Users\Islam\Desktop\Reverso\cafe\Frontend\lib\screens\finance_view.dart` (Treasury capital, manual income/expense entries, cash-flow chronological ledger, date filters)
- Create: `c:\Users\Islam\Desktop\Reverso\cafe\Frontend\lib\screens\suppliers_view.dart` (Suppliers list, add/edit/delete, new raw-material purchase invoice, payable debt payments)
- Test: `c:\Users\Islam\Desktop\Reverso\cafe\Frontend\test\ziyad_widgets_test.dart`

- [ ] **Step 1: Add widget tests in `Frontend/test/ziyad_widgets_test.dart` verifying multi-tab POS bar, Finance & Suppliers rendering cleanly on desktop/mobile widths without overflow**
- [ ] **Step 2: Implement `finance_view.dart`, `suppliers_view.dart`, and all upgrades to existing screens + `CafeShell`**
- [ ] **Step 3: Run `dart analyze lib test` & `flutter test --no-pub` -> PASS (0 analyzer issues, all tests passing)**

---

### Task 7: Rebuild `Frontend/flutter_web`, Live Server E2E Smoke Test, Full Verification & Word Summary Report (`.docx`)

**Files:**
- Output Build: `c:\Users\Islam\Desktop\Reverso\cafe\Frontend\flutter_web`
- Output Word Doc: `c:\Users\Islam\Desktop\Reverso\cafe\تقرير_التطوير_الشامل_ASCS_Cafe.docx`

- [ ] **Step 1: Restart `cafe/Backend/server.js` cleanly on port 3000 so `initDb()` migrates PostgreSQL tables and new APIs are live**
- [ ] **Step 2: Run automated live HTTP E2E verification against `http://localhost:3000` (login session persistence check, permissions check, local upload fallback check, budget/capital/cashflow cycle, payroll cycle & overpayment rejection, supplier purchase + raw-material stock increment + debt payment, draft save + multi-tab checkout with discount, partial order return + refund calculation, reports date filter + Excel `.xlsx` response verification)**
- [ ] **Step 3: Run `flutter build web --release` in `cafe/Frontend` and sync build artifacts into `cafe/Frontend/flutter_web` (preserving `.symbols`-free clean runtime)**
- [ ] **Step 4: Re-run full Backend (`node --check`, `node --test Backend/tests/*.test.js`) and Frontend (`dart analyze lib test`, `flutter test --no-pub`) suites after final edits**
- [ ] **Step 5: Generate comprehensive Arabic Word document (`تقرير_التطوير_الشامل_ASCS_Cafe.docx`) using `docx` detailing Step 1 cleanup + Reverse Engineering findings + all 6 implemented packages, DB schema, API endpoints, UI screens, and exact verification results**
