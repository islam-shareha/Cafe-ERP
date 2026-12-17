# QR Menu Table Reservations Design

**Date:** 2026-12-05  
**Status:** Awaiting final user approval

## Intent

Let a guest scanning the cafe's QR code choose the menu, table reservation, or contact options. A guest can submit a reservation request and wait for the manager to accept or reject it. The manager must receive an in-system notification and be able to call the guest.

## Goals

- Add a welcome/options view to the existing public QR menu, with links to the menu, reservation form, and the branch's contact number.
- Collect guest name and phone, date and time, guest count, and lounge type: VIP, indoor, or outdoor.
- Persist each request per branch with a pending, approved, or rejected status.
- Notify the branch manager in the existing management system when a request arrives; show the guest's phone number and provide a call action.
- Let the manager approve or reject requests and let the guest check the resulting status.
- Prevent more than one approved reservation for the same lounge at the same selected date/time. Different lounges may accept reservations at that time.

## Non-goals

- Taking deposits or payments, automatic table assignment, SMS/WhatsApp notifications, or integrating an external booking service.
- Changing existing QR ordering, POS orders, or table occupancy flows beyond what is needed to avoid reservation conflicts.

## Constraints

- Preserve the current stack: public HTML/JavaScript QR menu, Express 5 API, PostgreSQL, and Flutter management app.
- All reservation data and manager notifications are branch/tenant-scoped.
- The backend already broadcasts tenant events over SSE, while the Flutter shell currently polls for incoming orders every three seconds. Prefer existing patterns and avoid introducing a new notification provider.
- Do not treat a submitted request as a confirmed reservation. Only manager approval confirms it.

## Approaches considered

1. **Use the existing system (recommended):** Add a reservations table and API, extend the QR menu, and add a manager inbox/notification to the Flutter app. Reuses the existing database, tenant model, and polling/event infrastructure.
2. **Use a third-party booking/notification service:** Could provide hosted availability and push notifications, but adds external dependencies, setup, and potentially recurring costs.
3. **Send requests by phone messaging only:** Simple to contact the manager, but does not provide a durable in-system approval queue or reliable reservation status.

The existing-system approach best fits the current app and the requirement for an in-system manager notification.

## Proposed flow

1. Scanning the QR code opens the welcome options. The menu remains available as it is today; “Contact us” opens the branch phone number; “Reserve a table” opens the booking form with a calendar date picker and time selection.
2. The guest submits their name, phone, date/time, party size, and lounge type.
3. The server validates and stores the request as pending, then signals the branch's management app. The guest receives a reservation reference and a status-check link/page.
4. The manager sees a new-request indicator and an inbox entry with the details and a tap-to-call action. The manager approves or rejects the request.
5. The guest's status page shows pending, approved, or rejected. Approval is only allowed if another approved reservation does not already have the same lounge and selected date/time.

## Decisions and implementation calls

- A phone number is required because the manager needs to call the guest.
- Persist the guest's status lookup reference separately from manager authorization; guests must not be able to approve or alter requests.
- Use server-side validation and a database transaction/constraint strategy to prevent concurrent approvals for the same lounge and selected date/time.
- Do not impose a booking duration, guest-capacity limit, or operating-hours restriction unless an existing cafe setting provides one. The manager decides whether to approve requests outside practical limits.
- Use the existing management-app polling/event conventions for the in-app alert, with pending reservations remaining visible in the inbox even if an alert is missed.
- The branch contact number comes from its existing tenant settings; provide a clear fallback if it is not configured.

## Open for implementation

- Exact presentation and component styling should follow the current QR menu and Flutter management UI.
- Determine the safest way to serialize concurrent approvals in PostgreSQL based on the existing schema and supported PostgreSQL version.
- Add focused backend and UI tests for request validation, tenant isolation, notification visibility, approval/rejection, and conflicting reservations.
