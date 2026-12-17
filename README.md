# Ispilo Lite — Flutter App

The mobile client for the Ispilo Lite platform. It talks **only** to the Go API in the
repository root (`/api/v1`) — never to Postgres, Redis, RabbitMQ, Elasticsearch, or any
third-party provider directly.

> Status: **UI foundation in progress** — responsive guest discovery, the provider
> directory/detail UI, customer and staff sign-in screens, system states, and the
> security foundation are being built. APK builds are paused until UI review.

## Implemented now

- Keychain/Keystore token storage; no tokens in preferences or plain files.
- A single guarded Dio client: HTTPS-only release base URL, bearer-token
  injection only to the API host, single-flight refresh on `401`, retry for
  idempotent reads, request IDs, idempotency keys, and redacted debug logs.
- Input, URL, deep-link, and pairing-payload guards; private SQLi rules remain
  server-side.
- App lock, app-switcher privacy shield, Android `FLAG_SECURE` bridge, and a
  protected-screen preview.
- Light/dark themes, Small/Normal/Big text scaling, app-lock and session
  clearing in Settings.
- One reusable `EntityCard` with ISP, technician, and customer adapters; shared
  `SystemStateView`; skeleton/loading components; launch fallback and the
  offline, maintenance, error, not-found, and no-access screens.
- Responsive mobile/tablet/desktop navigation; county selection; public ISP and
  technician directories and open job listings from `/cards/isps`,
  `/cards/technicians`, and `/cards/jobs`, with hosted search and provider
  details/plans.
- Password sign-in for every role, using a phone number or username. SMS codes
  verify a new phone number and reset forgotten passwords; they are never a
  routine login mode. Network failures show plain-language copy, never raw
  endpoints.
- Request composer follows **What → Where → Responses** and posts custom work to
  the hosted idempotent `POST /my/jobs` route; ISP installation requests use the
  existing `POST /installations`. Requests and installation records have separate
  list screens (`/my/jobs`, `/my/installations`).
- Technician workspace reads available and assigned work, sends an offer, updates
  supported job states, reads earnings, and manages skills/work-profile fields.
- Request detail includes applications and assignment confirmation; quotation
  inbox/detail support explicit accept/decline. Per-job text chat and the
  notification center use existing authenticated routes; global inbox/SSE and
  file attachments remain future work.
- A bounded local queue stores sanitized network diagnostics. R2 delivery is
  blocked until an existing R2-capable hosted API route is confirmed; the app
  never uploads directly with bucket credentials.
- Flutter UI has not been APK-built after these changes; wait for UI review.

## Read first

- [`UX_FLOWS.md`](./UX_FLOWS.md) — end-to-end customer, ISP, and technician journeys,
  status language, failure recovery, API friction log, and UX acceptance criteria.
- [`SECURITY.md`](./SECURITY.md) — the security contract from user input to the
  database: validation, token storage, TLS/pinning, SQL injection, uploads, payments,
  deep links, and the API audit findings.
- [`DESIGN_SYSTEM.md`](./DESIGN_SYSTEM.md) — color roles, typography, the reusable
  `EntityCard`, theme switching, text size, and caching/refresh behavior.
- [`design/tokens.json`](./design/tokens.json) — machine-readable design tokens.
- [`ARCHITECTURE.md`](./ARCHITECTURE.md) — stack, folder layout, networking, auth,
  per-role screen map, endpoint-to-screen mapping, key flows, and phased milestones.
- [`API_INTEGRATION.md`](./API_INTEGRATION.md) — routes wired in Flutter and the
  hosted API capabilities still missing or blocked.
- [`../API_KEYS.md`](../API_KEYS.md) — client-safe config and request/response examples.
- [`../api.md`](../api.md) and [`../docs/user-features.md`](../docs/user-features.md) —
  feature API reference.
- `../api/routes/routes.go` — **the source of truth** for which routes actually exist.

## Run targets

```bash
flutter pub get
flutter analyze
flutter test

# Android emulator -> host machine (debug only)
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8001/api/v1

# iOS simulator / desktop (debug only)
flutter run --dart-define=API_BASE_URL=http://localhost:8001/api/v1

# Production (HTTPS is required in release)
flutter build apk --dart-define=API_BASE_URL=https://lite.ispilo.co.ke/api/v1
```

Only `API_BASE_URL` is shipped in the app. Every other key/secret stays on the server.

## Assets and licenses

- **Plus Jakarta Sans** is bundled under the SIL Open Font License 1.1; the
  license text is in [`assets/fonts/OFL.txt`](./assets/fonts/OFL.txt).
- The launcher/app icon source is [`design/ispilo.png`](./design/ispilo.png).
  The generated Android, iOS, and web icons use the mark derived from this asset.
- The app does not use Cloudflare R2. Existing hosted upload routes are legacy
  Cloudflare R2-backed, so photo uploads are not wired until an R2-capable route is
  confirmed; no Go API changes are being made in this phase.
