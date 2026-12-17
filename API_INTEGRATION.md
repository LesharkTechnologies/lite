# API integration audit

Client contract checked against [`../api.md`](../api.md) and the registered
routes in [`../api/routes/routes.go`](../api/routes/routes.go). The Go API is
hosted already and is not modified by this app work.

## Base URL

The client default is `https://lite.ispilo.co.ke/api/v1` in
`lib/core/config/api_config.dart`. Override only with the build-time
`API_BASE_URL` define. Never display this URL or raw server errors in the UI.

## Integrated in Flutter

| API route | Flutter use |
|---|---|
| `POST /auth/register` | Customer, technician, or ISP registration with role metadata |
| `POST /auth/login` | Password sign-in for every role using a phone number or username |
| `POST /auth/verify-otp` | New-number verification and secure token storage (never a login mode) |
| `POST /auth/refresh` | Single-flight refresh; client discards the revoked refresh token when the hosted API returns no replacement (U2) |
| `POST /auth/logout` | Best-effort remote logout, then local token clearing |
| `GET /cards/isps` | Guest-first featured ISP directory, county filter, 15-minute public-data cache |
| `GET /search/isps` | Debounced ISP search |
| `GET /cards/technicians` | Guest-first technician directory with county filtering and the shared `EntityCard` |
| `GET /search/technicians` | Debounced technician/skill/location search |
| `GET /cards/jobs` | Guest-accessible open job listings; offers are sent only from the invited-provider workspace |
| `GET /isps/:id` | Provider detail profile |
| `GET /isps/:id/packages` | Provider plans and prices |
| `GET /my/profile` | Signed-in profile (role-specific handler) |
| `POST /my/jobs` | Three-step customer request; stable idempotency key retained for retries |
| `POST /installations` | ISP-specific internet-installation request from the provider detail screen |
| `GET /my/jobs` | Customer request list and request-detail hydration |
| `GET /my/installations` | Separate active/recorded installation tracker screen |
| `GET /my/jobs/:id` | Customer application/offer list |
| `PUT /my/jobs/:id` | Customer assignment of a selected application, with confirmation and 409 recovery |
| `GET /quotations`, `GET /quotations/:id`, `POST /quotations/:id/respond` | Quotation inbox/detail and explicit accept/decline confirmation; acceptance is not job assignment or payment |
| `GET /available-jobs` | Technician available-work feed |
| `GET /my/technician-jobs` | Technician assigned/active work list (`data.requests`) |
| `POST /jobs/:id/apply` | Technician offer submission (`message`, `proposed_price`) |
| `PUT /jobs/:id` | Technician-supported job status transitions |
| `GET /my/earnings` | Technician settled/pending earnings dashboard |
| `GET /technicians/:id/profile` | Technician profile for the signed-in technician workspace |
| `GET /my/skills`, `POST /my/skills`, `DELETE /my/skills/:skill` | Technician skill management in the profile tab |
| `PUT /my/portfolio/profile` | Technician bio, experience, hourly rate, availability, and work area |
| `POST /technicians/:id/requests` | Customer request sent directly to an independent technician |
| `GET /notifications`, unread count, read/read-all/delete/clear | Signed-in notification center and unread badge |
| `GET/POST /jobs/:id/messages`, `POST /jobs/:id/messages/read` | Per-request chat for customers and assigned technicians (text-only for now) |

The technician workspace is responsive across phone, tablet, and desktop/web,
with Available / My Work / Earnings / Profile destinations. The status editor
only exposes supported transitions (`assigned → accepted → in_progress`); it
does not offer a manual `completed` action that would bypass customer-confirmed
proof or QR handover.

## Not integrated yet / blocked

| Route group | Reason / next step |
|---|---|
| `PUT /my/availability`, availability exceptions | Schedule editor is not in the current UI pass |
| `GET /technicians/:id/availability`, `GET /technicians/:id/reviews` | Public profile availability calendar and review screen remain |
| `PATCH /my/account-type` and aliases | Account-type switching UI is not exposed; provider access remains invitation/staff-auth based |
| `GET /my/profile/completion`, `POST/PATCH /my/profile/fill-missing` | Profile-completion checklist remains |
| `GET/POST/PUT/DELETE /my/portfolio/posts` | Portfolio screens remain |
| Technician vacancy apply/withdraw routes | Vacancy browse/apply UI remains |
| Technician public reviews routes | Review UI remains |
| `POST /jobs/:id/installation-proof`, `GET /jobs/:id/installation-proof` | Requires media upload; hosted docs describe Cloudflare R2, which the app must not use |
| `POST /jobs/:id/payments`, `GET /jobs/:id/escrow`, `POST /escrows/:id/release` | Payment screens remain. Do not initiate or release real money until amount/payee are server-bound to the accepted quote and shown in explicit confirmation |
| `POST /jobs/:id/pairing-qr`, pairing status/confirm routes | Handover UI remains; bind any amount to the server-accepted quote and require explicit customer confirmation |
| notifications and SSE streams | Notification REST calls are integrated; live SSE reconnect/background delivery remains |
| conversation index, message delete, attachments | Chat is opened per request; no global conversation list or attachment UI. Attachments wait for R2 support |
| technician identity verification routes | KYC UI remains; documents must be private and R2-compatible |
| media signature/upload routes | Existing hosted implementation is Cloudflare R2-backed. Do not call it; wait for an existing R2-capable route |
| R2 diagnostic upload | No hosted R2 diagnostics route is registered. Sanitized offline/server failures are queued locally only; no bucket credentials are embedded |

## Other registered route families not wired yet

These are present in `routes.go` (and generally described in `api.md`) but do
not yet have Flutter screens/repositories:

- **ISP workspace:** `/my/isp-jobs*`, `/my/technicians*`, `/my/vacancies*`,
  `/my/technician-work-requests`, `/my/requests/:id/assign-technician`, ISP
  package create/update/archive/pricing, `/my/coverage*`, `/my/serviceability*`,
  ISP subscriptions, and ISP notifications.
- **Customer commerce:** ISP reviews, package reservations/subscriptions,
  quotation creation/download, payment/escrow
  initiation/release, warranties, disputes, referrals, and waitlist.
- **Geo/serviceability:** location search/submission, nearby provider search,
  coverage maps, serviceability checks, and coverage recommendations.
- **Technician follow-up:** availability schedules/exceptions, portfolio posts,
  vacancy applications, public reviews, identity verification, location updates,
  installation proof, and QR handover.
- **Engagement/social:** notifications and SSE, job messages, follows, favorites,
  reactions, speed tests, and device registration/push.
- **Admin-only operations:** user provisioning/moderation, KYC review, dispute
  resolution, audits, billing administration, and other `/admin/*` routes are
  intentionally outside the customer/technician app surfaces.

The profile view exists: the signed-in customer Profile tab calls
`GET /my/profile` and shows account name, role, and masked contact details. The
technician workspace Profile tab calls the same role-dispatched route and adds
the technician profile/skills endpoints. It does not yet provide profile editing
for every role or completion checklists.

This is a feature integration map, not a claim that every registered route is
implemented. For each new screen, verify its route and payload against
`routes.go` and the corresponding Go handler before wiring it.

**Hosted API distinction:** the current `POST /installations` handler creates a
`service_requests` record with `request_type=internet`; it is visible in
`GET /my/jobs`. `GET /my/installations` reads the separate installations table,
so the UI treats it as an installation-record tracker rather than the request
submission response. The registered POST route is not wrapped with the server's
idempotency middleware, so on a transport timeout the UI tells users to check
their request list before submitting again.
