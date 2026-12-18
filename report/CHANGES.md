# Cafe-ERP combined update v4

This archive replaces the earlier combined update. It includes the existing image-URL, table-occupancy and security changes, plus the new login lockout and email password-reset work.

## Archive layout

- `source/` preserves repository-relative paths and contains every changed tracked file versus `e0be81e183472fd38c79ef347b23db57d626e800`, plus the new backend modules and tests. It excludes generated build output, dependencies, and actual `.env` files. `Backend/package-lock.json` is included for the required `nodemailer` dependency.
- `report/SECURITY_AUDIT_RESULTS.md` contains the earlier security audit. `report/LOGIN-RESET-UPDATE.md` records newer auth/reset behavior and supersedes the earlier report's note that no reset delivery provider was configured.
- `build-web/` is the compiled Flutter web release from the same source tree.

## New login and reset changes

- Removed the quoted Arabic role-detection helper and its empty info panel from the Flutter login screen. A whole-tree search found no remaining copy in the web or Flutter UI.
- All three login routes share a database-backed per-username attempt counter. The third failed attempt locks that username for 5 minutes. A blocked response shows remaining time. The counter is stored in PostgreSQL and survives server restarts. Unknown usernames and incorrect passwords receive the same failure response.
- Added an editable email address to users. Super-admin user editing, user creation and the existing user-management screen can maintain it, subject to admin/tenant access checks.
- Password reset now asks for username and sends a 6-digit code to that account's registered email. Codes are stored hashed, expire after 10 minutes, and are invalidated after 5 incorrect attempts or a successful reset. Account lookup does not change the generic success response, and codes are not logged.
- Gmail SMTP settings are listed in `source/Backend/.env.example`: host `smtp.gmail.com`, port `587` with STARTTLS, sender/user `islamsamirsuleiman2@gmail.com`, and a placeholder for `SMTP_PASSWORD`. The actual app password is not present in this archive. A vault save link was sent separately. Add the saved value to the deployment's runtime environment and restart the backend. Until configured, the request endpoint returns a clear SMTP-missing error. Live Gmail delivery has not been tested.

## Existing changes

- Product image URLs persist through editing, are validated on save, scheme-checked on the public menu, and HTML-escaped.
- Table occupancy comes from open order rows (`table_closed_at IS NULL`). Busy tables are labeled/disabled, the customer menu fetches and rechecks status, checkout/edit paths serialize claims and reject conflicts with HTTP 409, and manual release closes open rows. Migration performs a one-time six-hour recency backfill.
- First super-admin provisioning reads `SEED_SUPERADMIN_USERNAME` and `SEED_SUPERADMIN_PASSWORD` only when no super-admin exists. Existing accounts are found by role and are not overwritten.
- Other audit outcomes and deployment risks remain in `report/SECURITY_AUDIT_RESULTS.md`.

## Verification and deployment notes

- Backend: all 46 tests passed; changed JavaScript parsed and `git diff --check` passed.
- Flutter analysis returned exit 1 for 77 info-level diagnostics, with no reported errors. The web release build succeeded.
- Chrome captures of the rebuilt login and reset screens were visually inspected. The login page no longer shows the helper panel; the reset page shows the username-first flow.
- No live PostgreSQL database was available, so migrations and DB-backed route behavior were not integration-tested against a running database.
- Configure the existing required DB/session/license values and the SMTP variables in the deployment environment. Production must use HTTPS for secure cookies. Rotating the license key or adopting the new signature format still requires reissuing prior licenses.

Serve `build-web/` over HTTP with the Cafe-ERP backend available at the expected same origin; do not open the bundle with `file://`.
