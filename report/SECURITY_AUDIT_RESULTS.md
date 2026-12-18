# Cafe-ERP security audit implementation report

Repository baseline: `e0be81e183472fd38c79ef347b23db57d626e800`.

## Findings and outcomes

1. **Super-admin seed credentials — fixed.** Removed the literal username and password, boot-time password reset, and console print. A fresh database with no super-admin requires both `SEED_SUPERADMIN_USERNAME` (minimum 3 characters) and `SEED_SUPERADMIN_PASSWORD` (minimum 12 characters). Existing super-admin accounts are found by role and left untouched, so a later username change does not break provisioning. The separate legacy `islam` and `mohamed` seed accounts still have their old default passwords. They were outside the requested super-admin change and are a remaining deployment risk that should be decided before using a fresh deployment.
2. **License HMAC key — fixed, with required reissue.** License signing/verification now requires `LICENSE_HMAC_SECRET` (at least 32 characters) and startup fails clearly if absent or a template placeholder. Signature length is 16 hex characters. Changing the secret invalidates every existing key; the format change also invalidates old 8-character signatures even if the same secret is retained. Existing devices need newly issued keys. No key is generated silently.
3. **Rate limiting and reset codes — fixed in code; reset delivery remains unavailable.** Added limits for login (10 failed attempts / 15 minutes), reset (5 / 15 minutes), orders (60 / minute), image upload (10 / minute), public reviews (10 / hour), and device ping (30 / minute). Reset attempts are atomically capped at five; new reset codes are throttled per account for 60 seconds; reset codes are no longer logged. This repository has no SMS provider, so a generated reset code is not delivered. The old implementation only printed it to logs. A real delivery integration is still needed for password resets to work.
4. **Cross-tenant user management — fixed.** Role change, phone change, and delete now verify the target user's tenant, except for super-admin actions.
5. **Paid-amount endpoint and guessable order IDs — fixed.** The paid-amount and customer order-status endpoints require the edit token; new order IDs are random. Customer review no longer accepts an order ID to mutate `customer_reviewed`.
6. **CORS reflection — fixed.** CORS now permits only origins listed in `CORS_ORIGINS`, plus requests without an Origin header. Same-origin use needs no CORS entry; cross-origin development hosts must be explicitly listed.
7. **Session cookie and transport — fixed with deployment requirement.** Cookies are `secure` in production or when explicitly enabled; trust-proxy configuration is supported. Production must be served over HTTPS, or the secure cookie will not be sent. HTTP remains available for local development.
8. **Product-image stored XSS — fixed for the identified sink.** Product image URLs are restricted to HTTP(S) or local product-upload paths, validated on add/update, scheme-checked in the public menu, and HTML-escaped in the image attribute.
9. **Client-controlled checkout prices/totals — fixed for POS checkout, draft checkout, and pending-order edits.** Subtotal, tax, and total are recomputed from tenant settings and stored product prices. Client unit prices/costs are ignored unless the item is explicitly marked custom and the user has the existing `canGiveDiscount` permission. Custom item discounts use the same permission.
10. **Attendance device key — fixed.** Device configuration is admin-only and masks the key on read. An admin-only rotation route returns a new key. The JSON attendance webhook now requires a valid key; the ZKTeco `/iclock/cdata` serial-only route remains for the device protocol.
11. **Super-admin logout token — fixed.** The super-admin page sends its `x-session-id` on logout.
12. **Cached session expiry — fixed.** Cache entries carry the database session expiry, expired entries are rejected, and expired cache entries are pruned.
13. **Unauthenticated device ping — fixed.** Ping validates a signed device license, derives IP from the socket rather than the body, validates location ranges, and returns a generic server error.
14. **Review spam/order mutation — partly fixed.** Public review submission is rate-limited and no longer updates order state from an anonymous order ID. Reviews remain public and can still be spammed within the configured limit; no CAPTCHA was added.
15. **Reservation-status enumeration — fixed for new reservations.** New reservations receive a random status token; the public status route looks up that token instead of the sequential reservation ID. Legacy reservations without a token cannot use the old public-ID lookup.
16. **Print-agent key exposure/query string — fixed.** Tenant/settings reads no longer return the print key, tenant list/create/switch responses omit it, and print-agent job/ack endpoints accept the key only in the `x-print-key` header. The admin rotation route still returns a newly issued key for setup.
17. **SQL-injection blacklist — no code change.** The audit found parameterized SQL throughout and no SQL-injection finding. The existing blacklist remains defense-in-depth only and is not relied on as the SQL boundary.
18. **Security headers — partly fixed.** Added `X-Content-Type-Options: nosniff` and `Referrer-Policy: no-referrer`. CSP and HSTS were not added in this pass; CSP needs a policy compatible with the existing inline-script pages, and HSTS should only be enabled once HTTPS deployment is confirmed.
19. **Example/default secrets — fixed for the identified database/session/license secrets.** `.env.example` now uses placeholders and documents required values. Database, session, license, and first super-admin provisioning no longer use hardcoded fallbacks. `init_all.js` also fails if `PGPASSWORD` is absent.
20. **SVG upload — fixed.** SVG was removed from the upload extension and magic-byte allowlists; accepted images are still re-encoded as WebP.

## Verification

- Backend: `node --check` passed for changed JavaScript files; `git diff --check` passed.
- Tests: `node --test tests/*.test.js` passed, 39/39.
- Flutter: `flutter analyze --no-pub` returned exit 1 due 70 info-level lint diagnostics (no errors). The async-context notices introduced by the table-check change were removed; remaining diagnostics are deprecated API and existing informational lints.
- Flutter web: `flutter build web --release --no-pub` succeeded and produced `Frontend/build/web`. Chrome screenshot of the built login screen was visually inspected at desktop size and rendered correctly.
- PostgreSQL was not available in the sandbox, so migration and route SQL were not exercised against a live database.
- Deployment must configure `SESSION_SECRET`, `LICENSE_HMAC_SECRET`, and database credentials. If the production instance changes the HMAC key or uses the new signature format, all existing licenses must be reissued. Production must use HTTPS. Reset delivery needs an SMS provider.
