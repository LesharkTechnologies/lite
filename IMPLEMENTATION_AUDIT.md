# Flutter ↔ Go implementation audit

This file distinguishes working end-to-end flows from Go APIs that still have
no product UI. A backend route existing does not mean a Flutter feature is
complete.

## Implemented and wired

| Flow | Flutter | Go API |
|---|---|---|
| Register customer / technician / ISP | Role form, credentials, county/town, OTP verification | `/auth/register`, `/auth/verify-otp` |
| Login and durable session | Phone or username + password; encrypted rotating session | `/auth/login`, `/auth/refresh`, `/auth/logout` |
| Forgot/reset password | Username or phone → SMS code → new password → fresh tokens | `/auth/forgot-password`, `/auth/reset-password` |
| Profile image / ISP logo | R2 upload placeholder; URL persisted to profile and ISP record | `/media/upload-signature`, `/my/profile/fill-missing` |
| Identity documents | Front/back R2 upload placeholders and verification form | `/identity/verify` |
| ISP / technician / customer cards | Card adapters display stored logo/avatar URL with fallback icon | `/cards/isps`, `/cards/technicians`, `/cards/customers-with-jobs`, `/cards/jobs` |
| Internet / technician / other connectivity requests | Service, location, budget, response mode, up to 6 R2 photos | `/my/jobs`, `/installations`, `/technicians/:id/requests` |
| Request tracking and provider applications | List, details, assignment, cancellation/termination | `/my/jobs*` |
| Installation proof | Device/checklist plus multiple real R2 photos | `/jobs/:id/installation-proof`, `/installation-confirm` |
| Technician portfolio | Add completed work with up to 10 R2 images; display posts | `/my/portfolio/posts` |
| Job chat | Text and up to 5 R2 image attachments | `/jobs/:id/messages*` |
| Quotations | Provider creation, units, itemized estimate; customer response | `/quotations*`, `/quotation-units` |
| Billing directory | Search/paging, logo cards, details, pricing, reviews | `/billing-systems*` |
| Billing owner forms | Create/update listing and R2 logo; add/update a pricing row | `POST/PUT /billing-systems*` |
| Billing review form | Authenticated 1–5 score and comment | `/billing-systems/:id/reviews` |
| App lock / cache / logout | Confirmed local actions; cache clearing and logout end the session and open registration | Local secure storage + `/auth/logout` |

## Go routes intentionally not shown as complete Flutter features

These are backend-only or partial and must not be represented by working-looking
buttons until their forms and state handling exist:

### Customer

- Package reservation/subscription purchase and auto-renew management.
- Speed-test capture/history UI.
- Warranty-claim creation and claim tracking.
- Dispute creation, evidence/comments, cancellation, and withdrawal.
- ISP/technician review submission and review reporting.
- Favorites, follows, reactions, and referral dashboard.
- Serviceability waitlist form.
- Quotation PDF download/open action.

### ISP workspace

- Package create/edit/archive and county pricing.
- Coverage areas/polygons and serviceability management.
- Company technician invitation/link/suspend/assignment screens.
- Subscription and usage management.
- Promotion create/renew/cancel/payment/insights/enquiry screens.
- Vacancy creation and application decisions.
- Billing listing archive, flag, ownership claim, owner replies, and advanced
  pricing fields. Basic create/update/logo/pricing/review is implemented.

### Technician

- Availability calendar and exception editor (the basic available toggle works).
- Portfolio edit/delete controls (create/list works).
- Warranty/dispute case screens.

### Platform operations

- Admin routes are not part of this customer/provider Flutter client.
- Payment webhooks/settlements are server-to-server and must never have ordinary
  client forms.

## Media contract

- Cloudflare R2 only.
- Flutter requests a short-lived presigned `PUT`, uploads directly, receives a
  stable delivery URL, then submits that URL through the business endpoint.
- Go validates media kind, role, MIME, size, maximum URL count, HTTPS delivery
  host, and rejects presigned query strings as stored URLs.
- Single-image fields: profile avatar, ISP logo, billing logo, each document
  side.
- Multi-image fields: request photos (6), portfolio (10), installation proof
  (10), chat (5), reviews (6), disputes (10), warranties (8).

## Required deployment work

1. Apply `migrations/0049_cloudflare_r2_media.sql` before deploying the API.
2. Set every `R2_*` environment variable from `.env.example`.
3. Configure R2 CORS for Flutter web `PUT`, `GET`, and `HEAD` with
   `Content-Type`.
4. Point `R2_PUBLIC_BASE_URL` to the custom R2 delivery domain and pass the same
   hostname to Flutter using `--dart-define=MEDIA_HOST=...` when it is not
   `media.ispilo.co.ke`.
5. Deploy Flutter and Go together; request and media payloads changed together.
