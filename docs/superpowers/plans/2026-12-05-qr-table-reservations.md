# QR Table Reservations Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add QR-menu table reservations with a guest status page and an in-system manager notification and approval inbox.

**Architecture:** Keep the existing public HTML menu, Express/PostgreSQL backend, and Flutter management app. Add a tenant-scoped reservations table and API router; extend the QR menu for guest requests and status lookup; extend `CafeState` and `CafeShell` to notify managers and provide a reservations inbox.

**Tech Stack:** Express 5, PostgreSQL (`pg`), Node.js test runner, vanilla JavaScript/HTML, Flutter/Dart, Provider.

**Spec:** `docs/superpowers/specs/2026-12-05-qr-table-reservations-design.md`

**Workspace note:** This workspace is not a Git repository, so this plan does not include commit steps.

## Global Constraints

- Preserve the current stack: public HTML/JavaScript QR menu, Express 5 API, PostgreSQL, and Flutter management app.
- All reservation data and manager notifications are branch/tenant-scoped.
- A request is pending until manager approval; approval/rejection is manager-only.
- Prevent more than one approved reservation for the same lounge and exact selected date/time; different lounges may accept reservations at that time.
- Do not impose booking duration, guest-capacity limits, or operating-hour restrictions unless an existing cafe setting provides one.
- Guest status lookup must not grant guest permission to approve or alter requests.

## Review Focus

- A concurrent approval race for the same lounge/time must result in only one approved request — test simultaneous approval attempts and expect one success and one conflict.
- A guest must not read another tenant's reservation or manager-only details — test tenant isolation and public response field allowlists.
- Invalid, past, malformed, or missing date/time and guest data must be rejected clearly — test server-side validation.
- A request notification must not disappear when an alert is missed — test that pending requests remain in the manager inbox after reload.
- A stale or invalid status token must not reveal reservation details — test public status lookup with unknown tokens.

---

### Task 1: Reservation persistence and API

**Files:**
- Modify: `Backend/db.js`
- Create: `Backend/modules/reservations.js`
- Modify: `Backend/server.js`
- Modify: `Backend/tests/db_schema.test.js`
- Create: `Backend/tests/reservations.test.js`

**Interfaces:**
- `createReservationsRouter({ pool, isAuthenticated, isAdmin, broadcastTenantEvent, parsePositiveInt })` returns an Express router mounted by `server.js`.
- `POST /api/reservations` accepts `{ tenant_id, customer_name, customer_phone, reservation_at, guest_count, lounge_type }`; responds with `{ success, reservationId, statusToken, status }`.
- `GET /api/reservations/status/:statusToken?tenant_id=...` returns only public status and request summary.
- `GET /api/reservations` is authenticated/admin-only and returns pending and recent requests for `req.tenantId`.
- `PATCH /api/reservations/:id/status` is authenticated/admin-only and accepts `approved` or `rejected`.
- A reservation row has `tenant_id`, guest name/phone, `reservation_at TIMESTAMPTZ`, positive `guest_count`, `lounge_type` (`vip`, `indoor`, `outdoor`), `status` (`pending`, `approved`, `rejected`), an unguessable status token, and timestamps.

- [ ] **Step 1: Add failing schema and domain tests**
  - Extend `db_schema.test.js` to assert idempotent creation of `reservations` and a partial unique index scoped to `(tenant_id, lounge_type, reservation_at)` for `status = 'approved'`.
  - Add tests in `reservations.test.js` for valid input, missing/invalid required fields, invalid lounge/status values, and past reservation times.
  - Test tenant-scoped listing, public status field allowlisting, unknown status tokens, and that concurrent attempts to approve the same slot yield one approved row and one conflict.
- [ ] **Step 2: Run the targeted tests and verify they fail**

  Run: `node --test Backend/tests/db_schema.test.js Backend/tests/reservations.test.js`
  
  Expected: FAIL because the schema and reservation module/API do not yet exist.
- [ ] **Step 3: Implement tenant-scoped schema and router**
  - Add the idempotent table/index in `initDb`.
  - Implement validation and the four endpoints in `Backend/modules/reservations.js`.
  - Use a transaction for manager status changes; rely on the partial unique index as the final concurrency guard and return `409` for an occupied approved slot.
  - On creation, broadcast `new_reservation` with safe summary data to the existing tenant event stream.
  - Mount the router in `server.js` with the existing authentication/admin middleware and event broadcaster.
- [ ] **Step 4: Run targeted backend tests**

  Run: `node --test Backend/tests/db_schema.test.js Backend/tests/reservations.test.js`
  
  Expected: PASS, including a single winner in the concurrent-approval case.
### Task 2: QR welcome, booking, and guest status flow

**Files:**
- Modify: `Frontend/public/qr_menu.html`
- Test: `Backend/tests/reservations.test.js` (public endpoint behavior from Task 1)

**Interfaces:**
- Use existing `tenantParam` and the existing public `/api/menu` data, including `tenant.phone`.
- Submit reservations to `POST /api/reservations`; use returned `statusToken` and `reservationId` to show a tracking view and persist the tracking reference locally for reloads.
- Query `GET /api/reservations/status/:statusToken?tenant_id=...` to refresh status.

- [ ] **Step 1: Implement the QR welcome and contact view**
  - Add initial choices for “المنيو”, “احجز طاولة”, and “اتصل بنا”.
  - “المنيو” enters the existing menu without changing ordering behavior.
  - “اتصل بنا” opens `tel:<tenant.phone>` using the branch number already returned by `/api/menu`; show a clear message if no number is configured.
- [ ] **Step 2: Implement the booking form and tracking view**
  - Add a calendar date input and time selection, required name and phone inputs, positive guest count, and lounge choices VIP/indoor/outdoor.
  - Submit to the public reservation endpoint; display the pending state and tracking reference on success, and expose approved/rejected state after refresh.
  - Display API validation/conflict errors to the guest; do not make a submitted request look confirmed.
- [ ] **Step 3: Verify the public flow**
  - Run the backend test command from Task 1.
  - With the app running, scan/open the QR menu and verify each welcome choice, required-field validation, successful pending request, status refresh, and safe behavior when the branch phone is absent.
### Task 3: Manager reservation inbox and in-system notification

**Files:**
- Modify: `Frontend/lib/models.dart`
- Modify: `Frontend/lib/state/cafe_state.dart`
- Create: `Frontend/lib/screens/reservations_view.dart`
- Modify: `Frontend/lib/screens/cafe_shell.dart`
- Create: `Frontend/test/models/reservation_test.dart`
- Create: `Frontend/test/screens/reservations_view_test.dart`

**Interfaces:**
- `Reservation.fromJson(Map<String, dynamic>)` parses the manager API response into a typed reservation model.
- `CafeState.loadReservations()` refreshes the tenant's manager inbox; `CafeState.updateReservationStatus(id, status)` sends `PATCH /api/reservations/:id/status` and refreshes the inbox.
- The new `ReservationsView` lists pending/recent requests, presents guest details and a `tel:` call action, and provides approve/reject actions.

- [ ] **Step 1: Add failing model and widget tests**
  - Test parsing reservation date/time, lounge label, guest count, and status.
  - Test pending request rendering and continued visibility after inbox reload, approve/reject actions, unread notification deduplication, and the conflict/error message path.
- [ ] **Step 2: Run Flutter tests and verify they fail**

  Run: `cd Frontend; flutter test test/models/reservation_test.dart test/screens/reservations_view_test.dart`
  
  Expected: FAIL because the model, state methods, and screen are not implemented.
- [ ] **Step 3: Implement model and state integration**
  - Add the typed model and tenant-scoped `loadReservations`/`updateReservationStatus` methods.
  - Keep pending requests loaded independently from kitchen orders.
- [ ] **Step 4: Implement inbox, call action, and notification**
  - Add `ReservationsView` with status labels and manager actions.
  - Add a reservations navigation entry in `CafeShell`.
  - Extend the existing three-second shell refresh to load reservations. When a newly observed pending reservation arrives, play the existing alert sound and increment/show an unread indicator; keep the request visible in the inbox even if the notification was missed.
  - Reset reservation state on logout/tenant change and avoid notifying repeatedly for the same request during one active session.
- [ ] **Step 5: Run Flutter tests and static analysis**

  Run: `cd Frontend; flutter test test/models/reservation_test.dart test/screens/reservations_view_test.dart; flutter analyze`
  
  Expected: focused tests PASS and analyzer reports no new issues.
### Task 4: End-to-end verification

**Files:**
- No new files unless a directly related test exposes a gap.

- [ ] **Step 1: Run all backend tests**

  Run: `node --test Backend/tests/*.test.js`
  
  Expected: all tests pass.
- [ ] **Step 2: Run all Flutter tests and analysis**

  Run: `cd Frontend; flutter test; flutter analyze`
  
  Expected: all tests pass and no new analyzer issues.
- [ ] **Step 3: Verify complete guest-manager workflow**
  - Submit a QR reservation, confirm the in-app alert and inbox entry, approve it, refresh the guest status page, and verify it shows approved.
  - Repeat with rejection.
  - Attempt another approval for the same lounge and exact date/time; verify the second manager receives a conflict and it remains unapproved.
  - Verify another tenant cannot see or change the reservation.
