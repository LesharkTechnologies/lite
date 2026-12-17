# Ispilo Lite — Flutter App Architecture Plan

Last updated: 2026-11-19
Status: **UI foundation in progress** — responsive discovery, ISP profiles and
plans, hosted customer/staff auth, profile, request creation/list/detail, provider
selection, technician jobs/offers/earnings/profile, request-scoped chat,
notifications, quotations, common system states, guarded Dio, token store, app
lock/privacy shield, and Settings exist. Global inbox/SSE, ISP console, payment,
and handover remain.
APK builds are paused until UI review.

This document plans a Flutter client for the Ispilo Lite Go API. All paths below are
relative to the API base URL, e.g. `https://lite.ispilo.co.ke/api/v1`.

> **Source of truth:** the route table is `../api/routes/routes.go`. Older docs
> (`API_KEYS.md`, `api.md`, `ispiloliteapi.md`) describe intended shapes and are
> sometimes stale. Where they disagree with `routes.go`, follow `routes.go` and
> confirm payloads in `../api/handlers/*.go`.

---

## 1. Goals and non-goals

### Goals
- One app, four roles: `customer`, `isp`, `technician`, `admin` (admin is a thin
  console; see §7.4).
- Secure JWT session with silent refresh, secure token storage, and role guards.
- Full customer journey: discover ISP/technician → request installation → receive
  quotations → accept → track job → confirm handover → review.
- Full ISP console: packages, coverage, technicians, vacancies, jobs, subscriptions.
- Full technician workspace: available jobs, applications, schedule, proofs, QR
  handover, earnings.
- Kenya-first UX: E.164 phone input, KES, counties/towns, English + Swahili.

### Non-goals (for v1)
- No direct payment-gateway integration in the app. Payments/escrow are backend
  flows; the app only calls the job payment/escrow endpoints.
- No offline mutation queue in v1 (read caching only; see §9).
- No WebSocket client. The API exposes SSE streams; see §11.

---

## 2. Recommended stack

| Concern | Choice | Why |
|---|---|---|
| Framework | Flutter stable (Dart 3) | Team's stated platform |
| State management | `flutter_riverpod` + `riverpod_annotation` | Testable, no BuildContext coupling, easy async state |
| Routing | `go_router` | Declarative, deep links, role-based redirects |
| HTTP | `dio` | Interceptors for auth, retry, logging |
| Models | `freezed` + `json_serializable` | Immutable models, exhaustive unions for states |
| Secure storage | `flutter_secure_storage` | Tokens must not live in `SharedPreferences` |
| Preferences | `shared_preferences` | Theme mode and text size (non-secret) |
| Persistence/cache | `drift` (SQLite) or `hive_ce` | Offline lists, drafts, search history |
| Maps | `flutter_map` + OSM tiles | Native GeoJSON support for coverage map, no API key |
| Location | `geolocator` | Nearby ISP/technician queries |
| Images | `cached_network_image`, `image_picker`, `file_picker` | Cloudflare R2 URLs + uploads |
| SSE | `http` streaming client | `/notifications/stream`, `/jobs/:id/stream` |
| i18n | `flutter_localizations` + `intl`, remote catalogs | `/i18n/{en\|sw}` |
| Forms | Flutter `Form` + shared validators | Keep dependencies small |
| Testing | `flutter_test`, `mocktail`, `dio` mock adapter | Unit/widget/contract tests |
| CI | GitHub Actions | `dart format`, `flutter analyze`, `flutter test`, build |

Pin versions in `pubspec.yaml`; do not float major versions.

---

## 3. Directory layout

```
ispiloliteapp/
├─ pubspec.yaml
├─ analysis_options.yaml
├─ README.md
├─ ARCHITECTURE.md
├─ lib/
│  ├─ main.dart                     # bootstrap, ProviderScope
│  ├─ app.dart                      # MaterialApp.router, theme, locale
│  ├─ config/
│  │  ├─ env.dart                   # API_BASE_URL via --dart-define
│  │  └─ constants.dart             # timeouts, page sizes, counties
│  ├─ core/
│  │  ├─ network/
│  │  │  ├─ api_client.dart         # Dio wrapper + typed helpers
│  │  │  ├─ api_envelope.dart       # {success,data,message,errors}
│  │  │  ├─ api_exception.dart      # status + message + field errors
│  │  │  ├─ pagination.dart         # normalize page/limit/offset/cursor
│  │  │  └─ interceptors/
│  │  │     ├─ auth_interceptor.dart
│  │  │     ├─ refresh_interceptor.dart
│  │  │     ├─ idempotency_interceptor.dart
│  │  │     └─ logging_interceptor.dart
│  │  ├─ storage/
│  │  │  ├─ token_store.dart
│  │  │  └─ cache_store.dart
│  │  ├─ router/
│  │  │  ├─ app_router.dart
│  │  │  └─ route_guards.dart
│  │  ├─ session/session_controller.dart
│  │  ├─ theme/app_theme.dart
│  │  ├─ l10n/
│  │  └─ widgets/                   # buttons, empty/error/loading, form fields
│  ├─ features/
│  │  ├─ auth/            {data, domain, presentation}
│  │  ├─ discovery/       # home, search, map, cards
│  │  ├─ isps/
│  │  ├─ technicians/
│  │  ├─ jobs/
│  │  ├─ quotations/
│  │  ├─ payments/
│  │  ├─ notifications/
│  │  ├─ profile/
│  │  ├─ social/          # follows, favorites, reactions, devices
│  │  ├─ media/           # Cloudflare R2 signed upload
│  │  └─ admin/
│  └─ shared/
│     ├─ models/          # cross-feature DTOs (User, Location, Money, Page)
│     └─ utils/           # phone, date, currency, county helpers
└─ test/
   ├─ unit/
   ├─ widget/
   └─ integration/
```

Each feature follows `data → domain → presentation`:
- `data`: remote data source calling `ApiClient`, DTO parsing.
- `domain`: entities, repository interfaces, use cases/notifiers.
- `presentation`: screens, widgets, Riverpod providers.

---

## 4. Configuration and environments

`lib/config/env.dart`:

```dart
class Env {
  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://lite.ispilo.co.ke/api/v1',
  );
  static const compileEnv = String.fromEnvironment(
    'APP_ENV',
    defaultValue: 'prod', // dev | staging | prod
  );
}
```

| Environment | Base URL |
|---|---|
| Android emulator → host | `http://10.0.2.2:8001/api/v1` |
| iOS simulator / desktop | `http://localhost:8001/api/v1` |
| Production | `https://lite.ispilo.co.ke/api/v1` |

Rules:
- Only `API_BASE_URL` (and environment label) is embedded. No JWT secret, DB URL,
  SMS token, or Elasticsearch key ever ships in the app.
- Android release builds must use HTTPS; cleartext is dev-only via a debug
  `network_security_config`.
- Force portrait on phones, allow landscape on tablets.

---

## 5. Networking layer

### 5.1 Envelope
Every JSON endpoint returns:

```json
{ "success": true, "data": {}, "message": "...", "errors": {"field": "..."} }
```

`ApiClient` unwraps `data` into typed models. On failure it throws `ApiException`
carrying `statusCode`, `message`, `errors`, `code` (when present), and `retryAfter`.

### 5.2 Dio configuration
- `baseUrl: Env.apiBaseUrl`
- Default headers: `Content-Type: application/json`, `Accept: application/json`,
  `X-Request-Id` (uuid v4), `Accept-Language` from current locale.
- Connect timeout 15s, receive timeout 30s (60s for uploads/downloads).
- Retry: GET/HEAD only, max 2, exponential backoff; never auto-retry POST/PUT/PATCH/DELETE.

### 5.3 Auth interceptor
- Attach `Authorization: Bearer <access>` when a token exists and the path is not
  `/auth/login`, `/auth/register`, `/auth/verify-otp`, `/auth/refresh`.
- On `401` with `token_use`/expired signal, run a **single-flight** refresh:
  one refresh call shared by all queued requests, then replay them.
- On refresh failure (`401`), clear tokens and route to login.
- **Refresh tokens are single-use, but the current API does not return a new one.**
  It revokes the old refresh token and returns only `access_token`. Persist the
  existing token, never null it, and expect re-login after the next access expiry.
  Tracked as UX gap U2 / R7; fix server-side before release.

### 5.4 Idempotency
- Generate an `Idempotency-Key` (uuid v4) for every POST that mutates money or
  creates records: `/my/jobs`, `/installations`, `/quotations`,
  `/jobs/:id/payments`, `/escrows/:id/release`.
- Reuse the same key when retrying the same logical action.
- Respect `Idempotency-Replayed: true` on the response.

### 5.5 Rate limits
- Handle `429` with `Retry-After`; surface a friendly countdown.
- Auth endpoints: ~5/min; OTP verify ~3/min. Disable the submit button after a
  request and show cooldown.
- Never silently loop on `429`.

### 5.6 Pagination normalization
The API mixes styles. Wrap all list calls in `Paged<T>` with
`items`, `total`, `page`, `hasMore`, `nextCursor`.

| Style | Endpoints |
|---|---|
| `page`/`page_size` or `limit`/`offset` | `/isps`, `/my/jobs`, `/my/technician-jobs` |
| cursor (`next_cursor`) | `/search/*` |
| plain arrays | favorites, notifications, technicians |

### 5.7 Error mapping
| HTTP | App behavior |
|---|---|
| 400 `VAL_001/002` | Inline field errors from `errors` |
| 401 `AUTH_002` | Try refresh, else logout |
| 403 `PERM_001` | "You don't have access" + role check |
| 404 | Empty state / "not found" |
| 409 | Conflict toast, refetch |
| 422 | Field errors |
| 429 | Cooldown with `Retry-After` |
| 5xx / timeout | Retry button, never crash |
| Offline | Cached data + banner |

### 5.8 Other rules
- UUIDs are strings; keep them as `String`.
- Dates are RFC3339 UTC; render in `Africa/Nairobi`.
- Money: parse to `num` and store as integer KES cents internally to avoid float
  drift; format with `NumberFormat.currency(locale: 'en_KE', symbol: 'KES')`.
- Phone: strict E.164 (`+2547XXXXXXXX`), default prefix `+254`, validate before submit.

### 5.9 Security layer
The full contract is [`SECURITY.md`](./SECURITY.md): input validation, secure token
storage, TLS/pinning, SQL-injection defenses, media/KYC rules, payment integrity,
deep-link guards, and the API audit findings (S1–S20).

Non-negotiables for the client:
- Release builds refuse a non-HTTPS `API_BASE_URL`.
- Refresh token lives only in secure storage; access token is memory-first.
- No string-built SQL, including local Drift queries; sort/order values are whitelisted.
- All API-provided URLs pass an allowlist before opening; no raw HTML in WebViews.
- No tokens, OTPs, phone numbers, IDs, or chat bodies in logs or analytics.
- OTP, KYC, payment, release, and receipt screens are screenshot-protected and
  excluded from the image cache.
- Payments display the server-confirmed amount and payee; release is never automatic.
- Pairing QR payloads are server-verified; scanning never auto-confirms.

---

## 6. Authentication and session

### 6.1 Customer — phone + OTP
1. `POST /auth/register` `{phone, name, email?}` → `{user_id, expires_in}`.
2. `POST /auth/login` `{phone}` → `{user_id, expires_in}`.
3. `POST /auth/verify-otp` `{user_id, otp}` → `{access_token, refresh_token,
   token_type, expires_in, user}`.
4. Save tokens in secure storage; load `user` into session state.

### 6.2 Staff (ISP / technician / admin) — username + password
`POST /auth/login` `{username, password}` → same token payload.

### 6.3 Session lifecycle
- App start: read tokens → call `GET /my/profile` → hydrate role → redirect.
- Refresh: `POST /auth/refresh` `{refresh_token}` → new access only (no rotated refresh in the current API; see §5.3).
- Logout: `POST /auth/logout`, clear secure storage, clear caches, go to registration.
- Access TTL defaults to 15m; refresh TTL 7d. Until U2 is fixed, refresh only on
  `401`; proactive refresh would consume the single-use token and force re-login.
- Roles come from the token/`user.role`; never trust a client-side role switch.
  Admin may impersonate via `?as=role` — support only in the admin console.

### 6.4 Guards
`go_router` `redirect`:
- No token + protected route → `/login`.
- Token + wrong role for a route → role home.
- Onboarding incomplete (`GET /my/profile/completion`) → `/complete-profile`.
- Deep links `GET /u/:slug`, `GET /places/:county[/:town[/:estate]]` are public
  and open in-app as read-only profile/area pages.

---

## 7. Screen map by role

### 7.1 Customer

| Screen | API calls |
|---|---|
| Splash / boot | `GET /health`, `GET /my/profile` |
| Register | `POST /auth/register` |
| Login (phone) | `POST /auth/login` |
| OTP verify | `POST /auth/verify-otp` |
| Home / discover | `GET /cards/overview`, `GET /isps`, `GET /promotions` |
| Search + suggestions | `GET /search/isps`, `GET /search/technicians`, `GET /search/locations`, `GET /search/suggest`, `GET /search/health` |
| Map / nearby | `GET /geo/nearby/isps`, `GET /geo/nearby/technicians`, `GET /geo/coverage-map`, `GET /geo/locations/search` |
| ISP detail | `GET /isps/:id`, `GET /isps/:id/packages`, `GET /isps/:id/reviews` |
| Package detail | `GET /isp-packages`, `GET /package-units` |
| Technician detail | `GET /technicians/:id/profile`, `GET /technicians/:id/reviews`, `GET /technicians/:id/availability` |
| Create request | `POST /installations`, `POST /my/jobs` (idempotent) |
| Serviceability check | `GET /serviceability`, `POST /serviceability/waitlist` |
| My jobs list | `GET /my/jobs?status=&limit=&offset=` |
| Job detail | `GET /my/jobs/:id`, `PUT /my/jobs/:id`, `PATCH /my/jobs/:id`, `DELETE /my/jobs/:id` |
| Match results | `GET /matches/request/:id` |
| Quotations list | `GET /quotations` |
| Quotation detail | `GET /quotations/:id`, `GET /documents/:id/download` |
| Accept/reject quote | `POST /quotations/:id/respond` |
| Public quote link | `GET /public/quotations/:code` |
| Escrow / pay | `GET /jobs/:id/escrow`, `POST /jobs/:id/payments`, `POST /escrows/:id/release` |
| Job tracking | `GET /jobs/:id/stream`, `GET /jobs/:id/events`, `GET /jobs/:id/location` |
| Chat | `GET/POST /jobs/:id/messages`, `POST /jobs/:id/messages/read` |
| Handover confirm | `GET /jobs/:id/pairing-status`, `POST /jobs/:id/confirm-pairing` |
| Installation confirm | `GET /jobs/:id/installation-proof`, `POST /jobs/:id/installation-confirm` |
| Notifications | `GET /notifications`, `PUT /notifications/:id/read`, `PUT /notifications/read-all`, `GET /notifications/stream` |
| Profile | `GET/PUT/PATCH /my/profile`, `PATCH /my/display-name` |
| Complete profile | `GET /my/profile/completion`, `PATCH /my/profile/fill-missing` |
| Business profile | `GET/PUT /my/business-profile` |
| Favorites | `POST/DELETE /favorites/:type/:id`, `GET /my/favorites` |
| Follows | `POST/DELETE /users/:id/follow`, `GET /users/:id/follow-stats` |
| Reviews | `POST /isps/:id/reviews`, `POST /technicians/:id/reviews`, `POST /reviews/:id/report` |
| Subscriptions | `POST /package-reservations`, `POST /package-reservations/:id/subscribe`, `GET /my/subscriptions`, `PUT /subscriptions/:id`, `PATCH /subscriptions/:id/auto-renew` |
| Disputes | `POST /jobs/:id/disputes`, `GET /disputes/:id`, `POST /disputes/:id/comments` |
| Warranty | `POST /jobs/:id/warranty-claims`, `GET /warranty-claims` |
| Identity | `POST /identity/verify`, `GET /identity/status` |
| Referrals | `GET /my/referrals` |
| Speed test | `GET /speed-tests/isps`, `POST /speed-tests`, `GET /my/speed-tests`, `GET /my/speed-tests/:id` |
| Settings / appearance / cache | `POST /auth/logout`, `DELETE /my/profile` (request deletion); theme, text size, and cache are local |

### 7.2 ISP

| Screen | API calls |
|---|---|
| Dashboard | `GET /my/isp-jobs`, `GET /my/installations`, `GET /my/matches` |
| Incoming matches | `GET /my/matches`, `POST /matches/:id/respond`, `DELETE /matches/:id` |
| Jobs queue | `GET /my/isp-jobs`, `GET /my/isp-jobs/:id` |
| Assign technician | `PUT /my/requests/:id/assign-technician` |
| Update installation | `PUT /installations/*path` |
| Packages | `POST /my/packages`, `PUT /packages/:id`, `PUT /packages/:id/prices`, `POST /packages/:id/archive`, `DELETE /packages/:id` |
| Technicians | `GET /my/technicians`, `POST /my/technicians`, `POST /my/technicians/:id/link`, `POST /my/technicians/:id/end`, `PATCH /my/technicians/:id/status`, `PATCH /my/technicians/:id/account-type`, `DELETE /my/technicians/:id` |
| Vacancies | `POST/GET /my/vacancies`, `DELETE /my/vacancies/:id`, `GET /my/vacancies/:id/applications`, `PATCH /my/vacancies/:id/applications/:application_id` |
| Coverage areas | `GET/POST /my/coverage`, `DELETE /my/coverage/areas/:id` |
| Coverage polygons | `POST /my/coverage/polygons`, `DELETE /my/coverage/polygons/:id`, `GET /geo/coverage-map` |
| Coverage recommendations | `GET /my/coverage/recommendations` |
| Serviceability | `GET/POST /my/serviceability`, `DELETE /my/serviceability/:id`, `GET /my/serviceability/waitlist` |
| Subscriptions | `GET /my/subscriptions`, `PUT /subscriptions/:id`, `POST /subscriptions/:id/usage` |
| Quotations | `POST /quotations`, `GET /quotations`, `GET /quotations/:id`, `GET /quotation-units`, `POST /quotation-units`, `GET /tax-rates`, `POST /tax-rates` |
| Business profile | `GET/PUT /my/business-profile` |
| Reviews | `GET /isps/:id/reviews` |
| Speed stats | `GET /my/speed-tests/stats`, `GET /my/speed-tests` |
| Notifications | `GET /my/notifications`, `PUT /my/notifications/:id`, `GET /my/notifications/stream` |
| Profile | `GET/PUT/PATCH /my/profile` |

### 7.3 Technician

| Screen | API calls |
|---|---|
| Dashboard | `GET /available-jobs`, `GET /my/technician-jobs`, `GET /my/earnings` |
| Available jobs | `GET /available-jobs`, `POST /jobs/:id/apply` |
| My jobs | `GET /my/technician-jobs`, `PUT /jobs/:id` |
| Job detail | `GET /my/technician-jobs` (find by id), `GET /jobs/:id/stream`, `GET /jobs/:id/events` |
| Schedule | `PUT /my/availability`, `POST /my/availability/exceptions`, `DELETE /my/availability/exceptions/:date` |
| Skills | `GET /my/skills`, `POST /my/skills`, `DELETE /my/skills/:skill` |
| Portfolio profile | `PUT /my/portfolio/profile` |
| Portfolio posts | `GET/POST /my/portfolio/posts`, `PUT/DELETE /my/portfolio/posts/:id` |
| Vacancies | `POST /vacancies/:id/apply`, `DELETE /vacancies/:id/application` |
| Installation proof | `POST /jobs/:id/installation-proof`, `GET /jobs/:id/installation-proof` |
| QR handover | `POST /jobs/:id/pairing-qr`, `GET /jobs/:id/pairing-status` |
| Live location | `POST /jobs/:id/location` |
| Chat | `GET/POST /jobs/:id/messages`, `POST /jobs/:id/messages/read` |
| Earnings | `GET /my/earnings?period=week\|month\|year` |
| Identity | `POST /identity/verify`, `GET /identity/status` |
| Speed tests | `GET /my/speed-tests`, `POST /speed-tests` |
| Notifications | `GET /notifications`, `PUT /notifications/:id/read`, `GET /notifications/stream` |
| Profile | `GET/PUT/PATCH /my/profile` |
| Reviews received | `GET /technicians/:id/reviews` |

Public portfolio tabs (other roles viewing a technician):
`GET /technicians/:id/profile`, `GET /technicians/:id/reviews`,
`GET /technicians/:id/availability`.

### 7.4 Admin (thin console, optional v1)
Dashboard (`GET /admin/database/overview`), users (`GET/POST/PATCH /admin/users`,
`PATCH /admin/users/:id/status`), reviews (`GET/PUT /admin/reviews`), disputes
(`GET/PATCH /admin/disputes`), identity (`GET /admin/identity-verifications`,
approve/reject), flags (`GET/PATCH /admin/flags`), promotions, billing flags/claims,
deletion requests, audit (`GET /admin/audit`, `POST /admin/audit/export`), SMS and
critical alerts.

> Admin can hit any role endpoint with `?as=customer|isp|technician`.

---

## 8. Key flows

### 8.1 Customer request → quotation → job
```
Register/Login (OTP)
  → Discover ISP or technician (search/geo)
  → POST /installations | POST /my/jobs          [Idempotency-Key]
  → GET  /matches/request/:id                     (customer sees providers)
  → Providers respond: POST /matches/:id/respond  (ISP/tech)
  → GET  /quotations                              (list received quotes)
  → POST /quotations/:id/respond ACCEPTED         → returns job_id + technician
  → GET  /jobs/:id/escrow / POST /jobs/:id/payments
  → Track: GET /jobs/:id/stream + /location + /messages
  → Technician POST /jobs/:id/installation-proof
  → Customer POST /jobs/:id/installation-confirm
  → Technician POST /jobs/:id/pairing-qr → Customer POST /jobs/:id/confirm-pairing
  → POST /escrows/:id/release
  → POST /isps/:id/reviews | /technicians/:id/reviews
```

### 8.2 ISP onboarding a technician
`POST /my/technicians` → `POST /my/technicians/:id/link` (existing account) →
`PATCH /my/technicians/:id/status` → optional `PATCH .../account-type`.
Offboarding: `POST /my/technicians/:id/end` or `DELETE /my/technicians/:id`.

### 8.3 Technician schedule and work
`PUT /my/availability` (weekly slots) + exception dates → appears on
`GET /technicians/:id/availability` → customer books → technician applies via
`POST /jobs/:id/apply` → updates status with `PUT /jobs/:id` → uploads proof.

### 8.4 Media upload (Cloudflare R2, no bytes through Go)
```
POST /media/upload-signature  {kind, ...}   → {upload_url, upload_params}
PUT/POST direct to Cloudflare R2 with upload_params + file
Receive secure_url → send in existing *_urls fields on the domain endpoint
```
Fallback: multipart `POST /media/upload`. Allowed delivery host defaults to
`media.ispilo.co.ke`; accept only `secure_url` values the API will validate.
Do not enable watermark removal — payment entitlement is not implemented server-side.

### 8.5 Notifications
- SSE `GET /notifications/stream` (and `/my/notifications/stream` for ISP).
- Reconnect with backoff; on reconnect re-fetch the list to fill gaps.
- Job-scoped: `GET /jobs/:id/stream`, replay with `GET /jobs/:id/events`.
- Push (FCM) is not implemented server-side yet (see `../TODO.md`); keep an
  in-app badge + SSE first, add FCM behind a feature flag later.

---

## 9. State, caching, offline

- Riverpod providers per feature: `AsyncNotifier` for lists/details, `Notifier`
  for filters and form state.
- Cache read-only data (ISP lists, packages, profiles, geo) in SQLite/Hive with a
  TTL; always show cached data first, then refresh.
- No offline writes in v1. Disable mutation buttons without connectivity and show
  a banner.
- Quotation drafts may live locally (per `../quotation.md`) until finalized; never
  submit a draft as final.
- Clear all caches and secure storage on logout or account switch.
- Cache TTLs, refresh triggers, stale badges, and pull-to-refresh behavior are specified
  in [`DESIGN_SYSTEM.md` §8](./DESIGN_SYSTEM.md#8-data-states-caching-and-refresh).
- Theme mode (System/Light/Dark) and text size (Small/Normal/Big) are user preferences
  persisted locally; specs in [`DESIGN_SYSTEM.md` §3.6 and §4.1](./DESIGN_SYSTEM.md).

---

## 10. UI/UX conventions

- Material 3, light + dark themes, KES formatting, `en_KE` + `sw_KE`.
- Phone input widget with `+254` prefix and E.164 validation.
- County/town pickers sourced from `GET /geo/locations/by-county` and
  `GET /geo/locations/search`; allow manual entry via `POST /geo/locations`
  (3 distinct submissions verify a new location).
- Shared states: `LoadingView`, `EmptyView`, `ErrorView(retry)`, `OfflineBanner`.
- Shared full-screen states: `SystemStateView` for offline, maintenance, error, not-found,
  and no-access, plus a launch screen with brand + skeleton boxes (design: §6.12–6.13, §7.17–7.20).
- Shared settings page for all roles: theme, text size, language, notifications, cache,
  account, support, and delete account (design: §7.21).
- List cards match the API "e-commerce cards" shapes (`/cards/*`).
- Accessibility: semantics labels, 48dp targets, dynamic text scaling, contrast.
- Craft bar: follow the anti-AI standards in [`DESIGN_SYSTEM.md` §13](./DESIGN_SYSTEM.md) —
  restrained color, one icon set, real content, varied layout, purposeful motion.
- Money and IDs never truncated in detail views; mask phone numbers in public views
  unless the API returns them.

---

## 11. Realtime notes

Implemented SSE/job endpoints (from `routes.go`):
- `GET /notifications/stream`, `GET /my/notifications/stream`
- `GET /jobs/:id/stream`, `GET /jobs/:id/events`, `GET /jobs/:id/location`
- `GET/POST /jobs/:id/messages`, `POST /jobs/:id/messages/read`

Do **not** build a WebSocket client: no `/ws/*` routes are registered. If the
backend later adds them, isolate transport behind a `RealtimeService` interface so
swapping SSE → WS does not touch feature code.

---

## 12. Testing and CI

- Unit: DTO parsing, envelope/error mapping, phone/currency/date utils, pagination.
- Contract tests: replay recorded API JSON through mappers; catch backend shape drift.
- Widget: auth forms, request form validation, quotation accept, job cards.
- Integration: mock server (Dio adapter) for login → request → quote → accept → job.
- CI: `dart format --set-exit-if-changed`, `flutter analyze`, `flutter test`,
  build debug APK on PR; signed release on tags.
- Add an API-contract job that diffs the client's expected routes against
  `../api/routes/routes.go` (see risk R1).

---

## 13. Phased milestones

| Phase | Deliverable | Status |
|---|---|---|
| 0 — Foundation | Project scaffold, themes + text size, router, Dio, token store, launch/system states, Settings | Partial: foundation and responsive shell exist; offline persistence beyond public ISP cards, localization, and full API error mapping remain |
| 1 — Auth & session | Customer registration/login/OTP, staff login, refresh/logout, role guards | UI and hosted customer/staff auth calls exist; OTP resend is unavailable for unverified accounts and refresh rotation remains a server gap |
| 2 — Discovery | Home, ISP directory/detail/packages, search, map, serviceability | Home, county selection, public ISP cards/search, profile and package UI are connected; map/serviceability/reviews remain |
| 3 — Customer jobs | Create request, my jobs, offers, assign, quote, escrow | Request create/list/detail and provider assignment are connected; quotations and payment UI remain |
| 4 — ISP console | Jobs queue, assign technician, packages, technicians, coverage | Not started |
| 5 — Technician | Available jobs, apply, schedule, skills, proofs, QR, earnings | Not started |
| 6 — Engagement | Notifications, job chat, media, reviews, identity, disputes | Partial planning only; do not use Cloudflare R2. R2 delivery needs an existing hosted route |
| 7 — Polish | i18n, offline cache, accessibility, analytics, tests, release pipeline | Not started |

Ship phases in order; each phase should end with a demoable build.

---

## 14. Risks and API gaps (verify before coding)

> Detailed user-impact analysis and workarounds live in
> [`UX_FLOWS.md` §9](./UX_FLOWS.md). U1 and U2 are release blockers.

| # | Risk | Mitigation |
|---|---|---|
| R1 | Docs and code disagree (e.g. docs list `/search/isp`, code registers `/search/isps`, `/search/locations`, `/search/technicians`, `/search/suggest`, `/search/health`) | Treat `routes.go` as truth; generate a route manifest and contract-test against it |
| R2 | No general `GET /jobs/:id`; customer `GET /my/jobs/:id` returns applications only; no technician job detail route | Hydrate detail from role lists (`/my/jobs`, `/my/isp-jobs/:id`, `/my/technician-jobs`) and cache; request job-in-response and technician detail endpoints (UX gaps U3–U4) |
| R3 | No global match-request list | Customer uses `/my/jobs`; ISP uses `/my/installations` / `/my/matches` |
| R4 | Payment verification + watermark entitlement not implemented | Keep watermark removal disabled; no client-side payment trust |
| R5 | FCM/push adapters not implemented (server TODO) | Ship SSE + in-app badges; feature-flag FCM |
| R6 | No WebSocket routes | Use SSE; isolate behind `RealtimeService` |
| R7 | Long-lived rotating sessions increase device-loss exposure | Keep tokens in Keychain/Keystore, rotate refresh tokens, and offer the opt-in device PIN/biometric app lock |
| R8 | Mixed pagination and list envelopes | Normalize via `Paged<T>` and per-endpoint adapters |
| R9 | `PUT /my/profile` allowed for customer/isp, technician uses customer handler per route table | Verify technician profile update against `PUT/PATCH /my/profile` |
| R10 | Admin impersonation via `?as=` could leak into normal builds | Only expose in admin build/profile |
| R11 | Local base URL differs across docs (`8080` vs `8001`) | Default dev to `8001`; keep it in `--dart-define` |
| R12 | No OTP resend for unverified users; login rejects unverified accounts | Keep the OTP screen alive with an expiry countdown and support link; server needs resend/verify-only endpoint (UX gap U1, P0) |
| R13 | Accepting a quotation does not update or assign the job | Quote screen must show a separate next step and link back to the request (UX gap U5) |
| R14 | Public registration can create customer, ISP, or technician accounts | Verify every phone by OTP and enforce role authorization at each API route |
| R15 | Job completion is gated on customer-confirmed installation proof | Disable “Mark complete” until confirmed; surface the waiting state (UX gap U8) |
| R16 | Match acknowledgement does not create an application | Separate “Interested” from “Send offer”; copy explains the difference (UX gap U6) |
| R17 | KYC documents are submitted as public Cloudflare R2 `secure_url`s | Do not cache or display the URL in-app; server must use authenticated delivery and short-lived admin URLs (security S2) |
| R18 | Payment amount is client-supplied and not bound to an accepted quote | Prefill from the server-side agreed price; require server validation; show a confirmation sheet (security S4) |
| R19 | No MFA for ISP/admin; an admin token is platform-wide | TOTP/WebAuthn, separate admin build, audited impersonation (security S3) |
| R20 | Auth service has a hard-coded development JWT fallback | Remove it; fail startup when `JWT_SECRET` is missing or weak (security S1) |

> Security risks and test gates are owned by [`SECURITY.md`](./SECURITY.md), not
> duplicated here. S1 and S2 are public-launch blockers.

### Open questions
1. State management: Riverpod (recommended) or Bloc?
2. Is the admin console in v1, or a separate web tool?
3. Maps: OSM/`flutter_map` (recommended, free, GeoJSON) or Google Maps?
4. App package id / bundle id and branding assets?
5. Minimum Android/iOS versions and target devices?
6. Should quotation PDFs be generated/shared in-app (download + share sheet)?
