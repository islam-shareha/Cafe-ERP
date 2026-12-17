# Dark Roast & Morning Light UI Redesign Implementation Plan

> **For agentic workers:** Use `executing-plans` to implement this plan task-by-task.

**Goal:** Apply the Dark Roast (default dark) and Morning Light design system, Cairo/Tajawal/Source Code Pro typography, Top Horizontal Command Shell, and AR/EN + Theme toggles across the entire ASCS Cafe system (`Frontend/lib/` Flutter app + `Frontend/public/` HTML portals) while preserving all existing API integrations and business logic.

**Architecture:**
- `Frontend/lib/state/app_prefs_state.dart`: Persisted `ThemeMode` (defaults to `ThemeMode.dark`) and `Locale` (`ar`/`en`, defaults to `ar`) with a lightweight bilingual `tr(ar, en)` helper.
- `Frontend/lib/theme.dart` & `Frontend/lib/ui.dart`: `AppColors` `ThemeExtension` carrying the exact Dark Roast (`#1A110C` / `#F6B99C` / `#FFB688`) and Morning Light (`#FFF8F5` / `#301102` / `#954912`) tokens, plus theme-aware `Panel`, `AppTopHeader`, `BrandFooter`, dialogs, and snackbars.
- `Frontend/lib/screens/`: Refactor `CafeShell` from a vertical sidebar to the Top Horizontal Command Shell (brand + primary pill nav + "المزيد/More" menu + shift pill + AR/EN toggle + Theme toggle + New Shift button + avatar), refactor `LoginScreen` and `SuperAdminScreen` to match the mockups, refactor `PosView` to the 8/4 split workspace, and migrate every remaining view/screen off hardcoded light colors onto `AppColors.of(context)`.
- `Frontend/public/`: Redesign `qr_menu.html`, `qr_reviews.html`, `super_admin.html`, and `print_qr.html` with the exact Tailwind Dark Roast / Morning Light tokens, AR/EN & Theme toggles, and layouts while keeping every DOM ID, modal, Leaflet map, cart/reservation flow, and `/api/*` endpoint intact.

**Tech Stack:** Flutter 3.47.8 (Material 3, Provider, GoRouter, SharedPreferences), HTML5 + Tailwind CDN (`forms,container-queries`) + Vanilla JS, Express backend static serving.

---

### Task 1: Core Theme Tokens, AppPrefsState, Shared UI Primitives, and Web Fonts
- Create `Frontend/lib/state/app_prefs_state.dart`
- Update `Frontend/lib/theme.dart` with `AppColors` (`ThemeExtension`), `buildDarkTheme()`, `buildLightTheme()`, and helper extensions `context.colors` / `context.prefs`.
- Update `Frontend/lib/ui.dart`, `Frontend/lib/widgets/brand_footer.dart`, `Frontend/lib/widgets/uiverse_alert_card.dart`, `Frontend/web/index.html`, and `Frontend/lib/main.dart`.

### Task 2: Flutter Shell & Auth Screens
- Redesign `Frontend/lib/screens/cafe_shell.dart` with the Top Horizontal Command Shell (matching the POS/Licenses HTML header + responsive drawer/More menu for all 14 modules + admin quick actions + theme & language toggles).
- Redesign `Frontend/lib/screens/login_screen.dart` & `Frontend/lib/screens/forgot_password_screen.dart` to match the Auth HTML mockup.
- Redesign `Frontend/lib/screens/super_admin_screen.dart` to match the Supervisor Login + Licenses/Users Management HTML mockups while keeping existing API endpoints (`/api/super-admin/login`, `/api/users`, `/api/tenants`, etc.).

### Task 3: POS & Core Operational Views
- Redesign `Frontend/lib/screens/pos_view.dart` (search bar + category pills + 3-col dark-roast product cards + 4-col current order ticket with pill payment selector and summary).
- Update `Frontend/lib/screens/receipt_dialog.dart`, `dashboard_view.dart`, `products_view.dart`, `tables_view.dart`, `kitchen_view.dart`, `reservations_view.dart` to use `AppColors.of(context)` and the new rounded cards/pills/tables.

### Task 4: Remaining ERP Management Views & Screens
- Migrate `warehouse_view.dart`, `warehouses_view.dart`, `history_view.dart`, `returned_items_view.dart`, `finance_view.dart`, `suppliers_view.dart`, `traders_view.dart`, `reports_view.dart`, `sales_decisions_section.dart`, `staff_screen.dart`, `feedback_dashboard_screen.dart`, `users_screen.dart`, `tenants_screen.dart` to `AppColors.of(context)` and the unified Top Bar / Dark Roast & Morning Light aesthetic.

### Task 5: Public & Super Admin HTML Portals (`Frontend/public/`)
- Update `Frontend/public/qr_menu.html` using the full Customer Portal & Menu HTML design (header + Welcome Hub + Editorial Hero + Hot/Cold Highlights + Category Pills + Menu Grid + Footer) while preserving all interactive modals, cart, table reservations, branch/table query params, and `/api/public/*` calls.
- Update `Frontend/public/qr_reviews.html` using the Customer Reviews HTML design (split form + reviews feed + stats + AR/EN & Theme toggles) while preserving `/api/public/reviews` and `/api/public/menu` integration.
- Update `Frontend/public/super_admin.html` using the Supervisor Login + Licenses & Users Management HTML designs (Top Command Shell, POS License Generator, Leaflet GPS Tracker & table, 5 KPI cards, Staff Directory & modals) while preserving all existing `/api/super-admin/*` and `/api/users/*` calls.
- Harmonize `Frontend/public/print_qr.html` with the Dark Roast / Morning Light tokens.

### Task 6: Build, Analyze & Verify
- Run `flutter analyze` and `flutter test` in `Frontend/`.
- Run `flutter build web --release` and sync output to `Frontend/flutter_web/`.
- Verify HTML syntax/scripts and run backend tests (`npm test` in `Backend/`).
