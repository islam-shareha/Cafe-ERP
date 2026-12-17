# Customer Review Sales Decisions Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a local review-to-sales decision engine that analyzes customer reviews (`customer_reviews`) alongside product/order sales data (`products`, `orders`) and surfaces prioritized, actionable sales-boosting decisions for the cafe owner in the Feedback Analytics dashboard and a summary card in Reports.

**Architecture:** Build a pure Node.js decision engine module (`Backend/sales_decisions.js`) that normalizes Arabic text, aggregates product ratings + sales/margins + hourly traffic, and emits ranked decisions (`protect_bestseller`, `hidden_gem`, `bundle`, `pricing_offer`, `speed_ops`, `quality_fix`, `service_ops`, `quiet_hours`, `collect_reviews`). Wire it into `GET /api/reviews` and a dedicated `GET /api/reviews/sales-decisions` endpoint in `Backend/server.js`, model it in `Frontend/lib/models.dart` and `Frontend/lib/state/cafe_state.dart`, and render decision cards in `FeedbackDashboardScreen` and `ReportsView`.

**Tech Stack:** Node.js (ESM, `node:test`), Express 5, PostgreSQL (`pg`), Flutter / Dart (`provider`, `go_router`, `flutter_test`).

**Spec:** Approved inline design (Option 1: local server-side rule & keyword analysis combining `customer_reviews` + `orders` + `products`, stateless live calculation, displayed in `FeedbackDashboardScreen` + summary card in `ReportsView`).

## Global Constraints

- No external AI/LLM APIs or new npm/pub dependencies; analysis runs 100% locally inside `Backend/`.
- Multi-tenant isolation: every DB query MUST filter by `req.tenantId`.
- Stateless live computation: do not store decision dismissal/applied state in PostgreSQL.
- Preserve existing API response shapes (`GET /api/reviews` keeps all existing fields and adds `salesDecisions`).
- All user-facing UI copy and decision text must be clear, natural Arabic matching the existing app.

## Review Focus

1. Empty `reviews` or empty `orders` (new tenant or after `DELETE /api/reports/reset`): no `NaN`/division-by-zero; returns an onboarding `collect_reviews` decision or review-only decisions.
2. Positive comments containing words like `"خدمة سريعة"` or `"السعر ممتاز"`: complaint themes (`speed_ops`, `quality_fix`, `service_ops`, `pricing_offer`) must evaluate complaint keywords only on reviews with `rating <= 3` (or explicit negative pricing/complaint cues), never flagging 4–5★ praise as complaints.
3. General reviews with `product_code = null` / `product_name = ''` or orders with null/non-array `items`: safely skipped from per-product joins while still counted in overall comment sentiment analysis.
4. Arabic spelling variants (`أ/إ/آ` vs `ا`, `ة` vs `ه`, `ى` vs `ي`, diacritics): `normalizeArabic` normalizes before keyword matching so `"تأخير"` and `"تاخير"` match identically.
5. Missing `salesDecisions` key in JSON or non-admin access: `FeedbackAnalytics.fromJson` defaults safely when `salesDecisions` is absent, and `GET /api/reviews/sales-decisions` enforces `isAuthenticated, isAdmin`.

---

### Task 1: Pure Sales Decision Engine (`Backend/sales_decisions.js`)

**Files:**
- Create: `Backend/sales_decisions.js`
- Test: `Backend/tests/sales_decisions.test.js`

**Interfaces:**
- Produces:
  - `normalizeArabic(text: string): string`
  - `generateSalesDecisions({ reviews, products, orders, now }): { summary: { totalDecisions: number, highPriorityCount: number, opportunityCount: number, analyzedReviews: number, analyzedOrders: number }, decisions: Array<{ id: string, type: string, priority: 'high'|'medium'|'opportunity', priorityLabel: string, title: string, decision: string, reason: string, expectedImpact: string, relatedProduct: string|null, metrics: { avgRating: number|null, reviewCount: number, salesQty: number, revenue: number, profitMargin: number|null } }> }`

- [ ] **Step 1: Write the failing unit tests in `Backend/tests/sales_decisions.test.js`**

Test cases covering:
1. `empty reviews and orders` -> returns `collect_reviews` decision with `totalDecisions >= 1`, no `NaN`.
2. `protect_bestseller` -> high-selling product (`salesQty >= 5`) with `avgRating < 4.0` from `>= 2` reviews emits a `high` priority `protect_bestseller` decision naming that product.
3. `hidden_gem` -> high-rated product (`avgRating >= 4.5`) with low sales (`salesQty <= 1`) emits an `opportunity` `hidden_gem` decision.
4. `bundle` -> top-rated product in one category + top-selling/high-margin product in another category emits a `bundle` decision combining both names.
5. `arabic complaint themes vs praise` -> `"الطلب اتأخر جدا والقهوة باردة والسعر غالي"` at `rating: 2` emits `speed_ops` / `quality_fix` / `pricing_offer`, whereas `"خدمة سريعة والسعر ممتاز"` at `rating: 5` emits zero complaint decisions.
6. `quiet_hours` + `general reviews with null product` -> general review (`product_code: null, product_name: ''`) doesn't crash, and orders clustered at peak hour (e.g., 20:00) vs quiet afternoon hour (e.g., 14:00) with a `>= 4.5★` product emit `quiet_hours`.

- [ ] **Step 2: Run tests to verify they fail**

Run: `node --test Backend/tests/sales_decisions.test.js`
Expected: FAIL (`Cannot find module '../sales_decisions.js'`).

- [ ] **Step 3: Implement `Backend/sales_decisions.js`**

Implement `normalizeArabic(text)` and `generateSalesDecisions({ reviews = [], products = [], orders = [], now = new Date() })`:
- Normalize product lookup by `product_code` (if positive int) and normalized `product_name`.
- Aggregate `salesQty`, `revenue`, `cost`, `profitMargin` per product across `orders` (guarding `!Array.isArray(ord.items)`), plus hourly order counts across `0..23`.
- Aggregate `reviewCount`, `ratingSum`, `negativeCount` (`rating <= 2`), `neutralCount` (`rating === 3`) per product across `reviews`.
- Generate ranked rules (`protect_bestseller`, `quality_fix`, `speed_ops`, `pricing_offer`, `service_ops`, `hidden_gem`, `bundle`, `quiet_hours`, and `collect_reviews` when `reviews.length === 0`), sort by priority weight (`high` > `medium` > `opportunity`) then impact score, deduplicate by `id`, and slice top `6` decisions.
- Compute `summary` counts (`totalDecisions`, `highPriorityCount`, `opportunityCount`, `analyzedReviews`, `analyzedOrders`).

- [ ] **Step 4: Run tests to verify they pass**

Run: `node --test Backend/tests/sales_decisions.test.js`
Expected: PASS (all 6 tests passing).

---

### Task 2: Backend API Integration (`Backend/server.js`)

**Files:**
- Modify: `Backend/server.js:1-20` (import `generateSalesDecisions`)
- Modify: `Backend/server.js:1928-2026` (`GET /api/reviews` and add `GET /api/reviews/sales-decisions`)
- Test: `Backend/tests/sales_decisions_route.test.js` (or extend `Backend/tests/sales_decisions.test.js` with helper/syntax check)

**Interfaces:**
- Consumes: `generateSalesDecisions` from `./sales_decisions.js`
- Produces:
  - `GET /api/reviews` response adds `salesDecisions: { summary, decisions }`
  - `GET /api/reviews/sales-decisions` (`isAuthenticated, isAdmin`) returns `{ success: true, ...salesDecisions }`

- [ ] **Step 1: Add helper `buildTenantSalesDecisions(tenantId)` and wire into `Backend/server.js`**
  - Query for `tenantId`:
    1. `SELECT product_code, product_name, rating, comment, created_at FROM customer_reviews WHERE tenant_id = $1 ORDER BY created_at DESC LIMIT 500`
    2. `SELECT product_code, name, price::float, COALESCE(cost_price, 0)::float as cost_price, category, stock FROM products WHERE tenant_id = $1`
    3. `SELECT total::float, items, date_full FROM orders WHERE tenant_id = $1 AND date_full >= NOW() - INTERVAL '90 days' ORDER BY date_full DESC LIMIT 2000`
  - Pass `{ reviews, products, orders }` to `generateSalesDecisions`.
  - Include `salesDecisions` in `GET /api/reviews` JSON response (running `buildTenantSalesDecisions(req.tenantId)` in `Promise.all` with existing queries).
  - Add `app.get('/api/reviews/sales-decisions', isAuthenticated, isAdmin, ...)` returning `{ success: true, ...salesDecisions }`.

- [ ] **Step 2: Verify Backend syntax and unit tests**

Run: `node --check Backend/server.js && node --test Backend/tests/sales_decisions.test.js`
Expected: Exit code 0, all tests PASS.

---

### Task 3: Frontend Models & State (`Frontend/lib/models.dart`, `Frontend/lib/state/cafe_state.dart`)

**Files:**
- Modify: `Frontend/lib/models.dart:563-622`
- Modify: `Frontend/lib/state/cafe_state.dart:15-52, 389-408`
- Test: `Frontend/test/sales_decisions_model_test.dart`

**Interfaces:**
- Consumes: JSON `salesDecisions` payload from Task 2.
- Produces:
  - `SalesDecision` class (`id`, `type`, `priority`, `priorityLabel`, `title`, `decision`, `reason`, `expectedImpact`, `relatedProduct`, `avgRating`, `reviewCount`, `salesQty`, `revenue`, `profitMargin`) with `SalesDecision.fromJson`
  - `SalesDecisionsBundle` class (`totalDecisions`, `highPriorityCount`, `opportunityCount`, `analyzedReviews`, `analyzedOrders`, `decisions`) with `SalesDecisionsBundle.fromJson`
  - `FeedbackAnalytics.salesDecisions` (`SalesDecisionsBundle?`)
  - `CafeState.salesDecisions` (`SalesDecisionsBundle?`), `CafeState.loadSalesDecisions()` (invoked inside `loadReports()`, cleared in `reset()`).

- [ ] **Step 1: Write failing Dart model test in `Frontend/test/sales_decisions_model_test.dart`**

Test `SalesDecisionsBundle.fromJson` and `FeedbackAnalytics.fromJson`:
1. Parses full payload with `summary` and `decisions` list accurately.
2. Defaults safely (`salesDecisions == null` or empty bundle) when `salesDecisions` is missing/null, and handles null `metrics` fields without throwing.

- [ ] **Step 2: Run Flutter test to verify it fails**

Run: `cd Frontend && flutter test test/sales_decisions_model_test.dart`
Expected: FAIL (`SalesDecisionsBundle` / `SalesDecision` not defined).

- [ ] **Step 3: Implement `SalesDecision`, `SalesDecisionsBundle`, `FeedbackAnalytics.salesDecisions` in `Frontend/lib/models.dart` and `loadSalesDecisions()` in `Frontend/lib/state/cafe_state.dart`**

- [ ] **Step 4: Run Flutter test to verify it passes**

Run: `cd Frontend && flutter test test/sales_decisions_model_test.dart`
Expected: PASS.

---

### Task 4: Frontend UI in Feedback Dashboard & Reports (`Frontend/lib/screens/feedback_dashboard_screen.dart`, `Frontend/lib/screens/reports_view.dart`)

**Files:**
- Modify: `Frontend/lib/screens/feedback_dashboard_screen.dart:33-55, 355-396` (add `_decisionFilter` state and `_buildSalesDecisionsSection(d)`)
- Modify: `Frontend/lib/screens/reports_view.dart:1-15, 35-115` (import `go_router`, render `_buildSalesDecisionsSummaryCard(s.salesDecisions)`)
- Test: `Frontend/test/sales_decisions_widget_test.dart`

**Interfaces:**
- Consumes: `SalesDecision`, `SalesDecisionsBundle`, `FeedbackAnalytics.salesDecisions`, `CafeState.salesDecisions`.

- [ ] **Step 1: Write failing widget test in `Frontend/test/sales_decisions_widget_test.dart`**

Create a lightweight widget test exercising a reusable/extracted or rendered decision section/card (or `ReportsView` wrapped with `ChangeNotifierProvider<CafeState>` and `AuthState`) verifying:
- Priority badge (`أولوية عالية` / `فرصة نمو`), `title`, `decision`, `reason`, and `expectedImpact` text render properly in Arabic.

- [ ] **Step 2: Run widget test to verify it fails**

Run: `cd Frontend && flutter test test/sales_decisions_widget_test.dart`
Expected: FAIL.

- [ ] **Step 3: Add `_buildSalesDecisionsSection(FeedbackAnalytics d)` in `Frontend/lib/screens/feedback_dashboard_screen.dart`**
  - Placed right below `_buildKpiGrid` in `_buildBody`.
  - Includes header ("قرارات مقترحة لزيادة المبيعات", subtitle showing `analyzedReviews` & `analyzedOrders`), filter chips (`الكل`, `أولوية عالية`, `فرص نمو`), and responsive grid/list of decision cards styled with the dashboard's existing palette (`_cSurface`, `_cBorder`, `_cViolet`, `_cGreenBg`, `_cAmberBg`, `_cRoseBg`).
  - Each card displays: priority pill, related product badge (if present), title, clear "القرار:" box, "السبب:" data citation, and "الأثر المتوقع:" footer.

- [ ] **Step 4: Add `_buildSalesDecisionsSummaryCard(SalesDecisionsBundle? bundle)` in `Frontend/lib/screens/reports_view.dart`**
  - Placed after `_buildKpiGrid` in `ReportsView`.
  - Shows up to top 2-3 decisions from `s.salesDecisions` (or a clean empty state) plus an action button `"تفاصيل الآراء والقرارات"` calling `context.push('/feedback')`.

- [ ] **Step 5: Run all Flutter tests and `flutter analyze`**

Run: `cd Frontend && flutter analyze && flutter test`
Expected: No analyzer errors, all tests PASS.

---

### Task 5: End-to-End Verification & Cleanup

- [ ] **Step 1: Run Backend syntax & unit tests**

Run: `node --check Backend/server.js && node --check Backend/sales_decisions.js && node --test Backend/tests/sales_decisions.test.js`
Expected: All PASS.

- [ ] **Step 2: Run Frontend analyzer and tests**

Run: `cd Frontend && flutter analyze && flutter test`
Expected: All PASS.
