# Ispilo Lite — UX Flows

**Focus:** make the app feel effortless. Every flow below is based on what the Go API
actually does today (`api/routes/routes.go` and the handlers/services, checked
2026-11-19) — not on older docs.

> Visual rules live in [`DESIGN_SYSTEM.md`](./DESIGN_SYSTEM.md). This document owns
> **journeys, screen transitions, status language, and failure recovery**. Security
> behaviour is specified in [`SECURITY.md`](./SECURITY.md).

---

## 0. UX goals

| Goal | Target |
|---|---|
| Understand the app in 10 seconds | Home shows location, search, providers, and one active request |
| Request internet in 3 taps from an ISP | ISP → package → **Request installation** |
| No dead ends | Every error, empty, and permission state has a next action |
| No surprise charges | Amount and payee shown before every payment or release |
| Status always explainable | Plain-language label + timeline + next step |
| Works on a weak connection | Cached lists, skeletons, retry, offline banner |
| Feels Kenyan, not generic | Counties, KES, +254, local names, mobile money |

### Seven rules for every screen

1. **One decision per screen.** If a screen asks two unrelated questions, split it.
2. **Ask only what changes the outcome.** Budget, description, and date are optional.
3. **Show progress, not spinners.** Use the status timeline and skeletons.
4. **Never lose input.** Drafts survive back navigation, app kill, and OTP.
5. **Explain the next step.** After every action, say what happens next and when.
6. **Confirm money and assignment.** Anything that moves money or rejects other
   providers gets a confirmation sheet with names and amounts.
7. **Recover in place.** Retry where the failure happened; do not send users home.

---

## 1. API reality that shapes the UX

### 1.1 Roles and sign-in

| Fact | UX consequence |
|---|---|
| Public signup supports **customer, technician, and ISP** accounts | Keep role selection explicit and verify every registered phone by SMS. |
| Every role signs in with **phone or username + password** | Use one predictable credential model; reserve OTP for registration and recovery. |
| Phone must be **E.164** (`^\+[1-9]\d{1,14}$`) | Lock the prefix to `+254`, strip leading `0`, validate before submit. |
| OTP: 6 digits, 10-minute TTL, 30s resend cooldown, 3 requests/15 min, 5 verify attempts | Show a live expiry countdown; no resend for unverified accounts; explain limits before the user hits them. |
| Registration returns `user_id` + `expires_in`; verification returns tokens | Persist `user_id` with the pending OTP so app restart can resume verification. |
| **No resend endpoint for an unverified account** | If the code expires, the user is stuck. See §9, gap U1. Design must prevent expiry and offer support. |
| Refresh tokens rotate and return a replacement token | Store the replacement in secure storage so normal app restarts do not require another login. |

### 1.2 Jobs and matching

| Fact | UX consequence |
|---|---|
| A request is `open` on creation. Broadcast requests auto-match providers within 10 km that are marked available. | After submit, say **“Sent to providers near you”** — never “Finding…” forever. |
| Providers must **apply** to a broadcast job (`POST /jobs/:id/apply`) even if they were matched. Match response only acknowledges. | ISP/tech UI must distinguish **“Interested”** (match acknowledge) from **“Send offer”** (apply). Do not imply acknowledgement assigns the job. |
| Customer assigns an application (`PUT /my/jobs/:id`); all other applications become `rejected`; job becomes `assigned`. Race returns `409`. | Assignment is a confirmed, irreversible-feeling action. Handle `409` with “This request was already filled” and refresh. |
| **Customer job detail endpoint returns applications only**, not the job | Hydrate detail from the cached `/my/jobs` list; deep links fetch the list and find the ID. See gap U3. |
| **No technician job detail route** | Use `/my/technician-jobs` list cash + SSE; see gap U4. |
| ISP has `GET /my/isp-jobs/:id` | ISP detail is the only clean direct fetch. |
| Job statuses actually written: `open`, `assigned`, `scheduled`, `accepted`, `in_progress`, `completed`, `cancelled`, `unavailable`, `lost`. `viewed`/`quoted` are referenced but not written. | Do not build UI around “viewed” or “quoted”. Use the timeline in §8. |
| Transitions: `accepted` from `open/assigned`; `in_progress` from `accepted/scheduled`; `completed` from `in_progress` | Provider actions must follow this order. Hide impossible actions instead of failing. |
| Manual completion requires **customer-confirmed installation proof** (photos, serial, checklist); QR confirmation completes directly | Proof is not optional on the manual path. Gate “Mark complete” on confirmation. |
| QR pairing is an alternative completion path: tech generates QR → customer confirms → job completes **and escrow release is requested** | Make QR handover the primary happy path. Warn clearly before release. |

### 1.3 Quotes, payments, and trust

| Fact | UX consequence |
|---|---|
| Quotations are `FINALIZED` → `ACCEPTED`/`REJECTED` by customer | Quote acceptance is a **document decision**, not a job assignment. |
| **Accepting a quote does not change the job** | After accept, show the next step explicitly (“Arrange installation with the provider”). See gap U5. |
| Escrow requires customer, assigned/target provider, amount, phone, provider | Do not show “Pay” before a provider is assigned. |
| Escrow is held until customer releases, or QR confirmation requests release | Always display amount, currency, and payee. Use an idempotency key. |
| Release only works after the job is `completed` | Explain why “Release” is disabled until completion. |
| Reviews only after `completed`; reviews may be moderated | Prompt after completion; never block completion on a review. |
| Warranty and disputes are post-completion flows | Keep them in the completed job, not global menus. |
| No push adapter; SSE exists | In-app realtime + refresh-on-focus. Do not promise background push. |

---

## 2. Role model and navigation

### 2.1 Customer (bottom nav, 5 tabs)

| Tab | Purpose | Primary action |
|---|---|---|
| **Home** | Service area, search, featured ISPs, active request | Continue active request |
| **Explore** | ISPs, technicians, packages, coverage map | Open provider |
| **Requests** | All jobs, grouped Active / Completed / Closed | New request |
| **Inbox** | Chat threads + notifications | Reply |
| **Profile** | Saved providers, addresses, settings, support | Edit profile |

### 2.2 ISP (bottom nav, 5 tabs)

| Tab | Purpose | Primary action |
|---|---|---|
| **Home** | New matches, open jobs, active installs, team status | Respond to match |
| **Jobs** | Matches, available jobs, assigned jobs | Send offer / update job |
| **Packages** | Packages, county pricing, coverage, serviceability | Add package |
| **Team** | Technicians, invitations, availability | Assign technician |
| **Profile** | Business profile, quotes, reviews, settings | Complete profile |

### 2.3 Technician (bottom nav, 5 tabs)

| Tab | Purpose | Primary action |
|---|---|---|
| **Home** | Availability toggle, nearby jobs, earnings snapshot | Go available |
| **Jobs** | Available, active, completed | Apply / start job |
| **Earnings** | Settled, pending release, completed count | View payout detail |
| **Inbox** | Job chat + notifications | Reply |
| **Profile** | Skills, service area, portfolio, settings | Edit skills |

### 2.4 Settings

One shared settings page for all roles, with role-aware rows (§9 of the design
system). Entry point: Profile → Settings, and the avatar menu.

---

## 3. First run and authentication

### 3.1 Launch → first value

```
Splash (wordmark + 3 skeleton boxes)
   │
   ├─ session valid ──────────────► role home (no flash)
   │
   └─ no session
        ▼
   Welcome (guest browse)
        ├─ Set area (county/town or GPS)
        ├─ Browse ISPs, packages, technicians
        └─ Any protected action → Auth
```

**UX decisions**
- Do **not** show a login wall on first open. Discovery is public (`/cards/*`,
  `/isps`, `/search/*`, `/serviceability`). Let people see value first.
- Persist the chosen area locally; restore it before the first network call.
- The splash must render the real background color and skeleton layout, not a
  spinner on white.

### 3.2 Auth choice

```
Continue with phone  ──► Phone entry ──► OTP ──► Role home (customer)
Staff sign in        ──► Username + password ──► Role home (ISP/technician/admin)
```

Copy:
- Title: **“Sign in to Ispilo”**
- Primary: **Continue with phone**
- Secondary: **Staff sign in**
- Footnote: **“ISPs and technicians are invited by Ispilo or their company.”**

Do not offer a role picker on signup. It cannot succeed.

### 3.3 Phone entry

- Fixed `+254` prefix; the user types `7XX XXX XXX`.
- Accept pasted `07…`, `254…`, `+254…`; normalize silently.
- Inline validation after blur, not on every keystroke.
- Primary button stays enabled only when 9 digits are present.
- Show the cost-free line: **“We'll text you a 6-digit code.”**

### 3.4 OTP

```
[ 1 ][ 2 ][ 3 ]  [ 4 ][ 5 ][ 6 ]
Code sent to +254 7XX XXX XXX     Edit
Expires in 8:42
Trouble? Contact support
```

**Rules**
- Autofill from SMS (`autofillHints: oneTimeCode`), paste anywhere in the field.
- Auto-submit on the 6th digit; show a small progress state, not a blocking modal.
- On success: store tokens + user, route by role, clear the auth stack.
- On wrong code: keep the code, shake once, clear the last digit, show
  **“That code didn't match. 4 attempts left.”**
- On `429`: show the server's `Retry-After` as a countdown.
- **Expiry warning at 8:00:** “Your code expires in 2 minutes. Enter it now.”
  Since resend is not supported for unverified users, keep **“Trouble? Contact
  support”** visible with WhatsApp/phone.
- Persist `user_id`, phone, and expiry. If the app is killed, reopen on OTP with
  the countdown intact.

### 3.5 Staff sign-in

- Username, password, show/hide, **Sign in**.
- No self-serve password reset exists. The link reads **“Forgot password? Contact
  your administrator.”**
- On `403` (“verify your phone”), show the exact instruction and a support link.
- Do not reveal whether the username exists.

### 3.6 Session handling

- Store access + refresh tokens in secure storage.
- **Single-flight refresh:** one refresh call at a time; queue other 401s.
- **Critical:** the refresh response contains only `access_token`. Do not
  overwrite the stored refresh token with null. Because the server revokes the
  old token, plan for re-login after the access token expires (see gap U2).
- On refresh failure: clear session, show **“Your session expired. Sign in again.”**
  and preserve the intended destination for post-login deep linking.
- Logout clears tokens, caches, drafts, and notification badges.

---

## 4. Customer journeys

### 4.1 Find internet (guest or signed in)

**Entry:** Home or Explore.

```
Set area (chip) ──► Home feed
                     ├─ Search
                     ├─ Category chips (Fibre, Fixed Wireless, Hotspot, Installation, Repairs, Business)
                     ├─ ISPs near you (horizontal cards)
                     ├─ Top-rated technicians (horizontal cards)
                     └─ Active request card
```

**UX decisions**
- The area chip is the first thing on the screen; changing it refreshes all lists.
- If location permission is denied, fall back to a searchable county/town picker
  without nagging. Show **“Using Nairobi”** not an error.
- Cards use the shared `EntityCard`. ISP card shows name, rating, starting price,
  town, verified badge. Technician card shows name, rating, jobs done, skills,
  distance, availability.
- Search is debounced 300 ms; keep the last 5 searches locally; show suggestions
  from `/search/suggest`; show a “limited results” note when `meta.degraded` is
  true.
- No promotional interstitial. Promos live in a single restrained rail.

**API:** `/cards/isps`, `/cards/technicians`, `/cards/jobs`, `/cards/overview`,
`/isps`, `/search/isps`, `/search/technicians`, `/search/locations`,
`/geo/nearby/isps`, `/geo/nearby/technicians`, `/promotions`.

### 4.2 Check availability

**Entry:** Area chip, ISP detail, or request wizard.

```
Check availability
   ├─ Serviceable     → “Yes — Fibre is available in Westlands.”  [Request installation]
   ├─ Not serviceable → “Not yet in your area.”  [Join waitlist] [See nearby wireless]
   └─ Unknown         → “We couldn't confirm. Send a request and providers will respond.”
```

- Call `GET /serviceability?county&town&estate&building&location_id`.
- Show provider count and the speed recommendation when returned.
- Waitlist is one tap (`POST /serviceability/waitlist`), no form beyond the
  location already chosen.
- Never block a request because availability is unknown; broadcast is the
  fallback.

### 4.3 Request installation (the core flow)

**Target:** 3 screens, under 90 seconds for a returning user.

```
1. What do you need?
   [Fibre] [Fixed wireless] [Hotspot] [Installation] [Repair] [Business]
   Optional: package, speed, budget, note
        │
2. Where?
   County · Town · Village/Estate
   [Use my location]  [Save as Home]
   Preferred date (optional, quick chips: Today / Tomorrow / This week / Pick)
        │
3. How should providers respond?
   ( ) Send to nearby providers — compare offers   (default)
   ( ) Send only to [ISP name]                     (when arriving from ISP detail)
   Review: service, area, budget, date
   [Send request]
```

**Rules**
- Preselect the service and ISP when the user arrives from an ISP/package page.
- Budget is optional and labelled **“Budget (optional)”**; do not force a number.
- Description is optional; offer quick chips (“New installation”, “Move my
  line”, “No internet”, “Slow speed”) that fill the field.
- Save a draft on every change. Restore after OTP or app kill.
- The primary button says **Send request**, not “Submit”.
- On success, replace the wizard with the request screen. Do not dump the user
  back to Home.

**API:** `POST /my/jobs` with `request_type`, `mode`, `county`, `town`,
`village`, `service_type`, `speed_mbps`, `description`, `budget`,
`preferred_date` (RFC3339), optional `target_isp_id` / `target_technician_id`.

### 4.4 Wait for responses and compare

```
Request screen
  Status: Looking for providers
  [Progress timeline]
  Providers matched: 4     Offers: 2
  ─────────────────────────────
  Offer cards (EntityCard)
   Name · rating · price · message · distance
   [View profile]  [Choose]
```

**Rules**
- Refresh on focus and pull-to-refresh; SSE updates the header count.
- Sort offers by **best match** (rating, price, distance), with a visible sort
  control. Do not hide price differences.
- Show the provider's proposed price and what it includes. If no offers yet,
  show **“Most requests get their first offer within 30 minutes.”** with a
  support link after 24 hours.
- Pause (`PATCH available=false`) is labelled **“Pause requests”** and explains
  that existing offers stay.
- Delete is allowed only while `open`; use **“Cancel request”** with a reason.

### 4.5 Choose a provider

Confirmation sheet:

```
Assign to [Provider name]?
KES 3,500 · Installation
Other offers will be declined. You can still message the provider after assigning.
[Not yet]  [Assign provider]
```

- On success: job becomes `assigned`; show the timeline and next step
  **“Coordinate a time in chat.”**
- On `409`: “This request was already filled.” Refresh and show the current state.
- Do not auto-open chat before assignment; the other applicants are not
  participants.
- After assignment, the primary action becomes **Message provider**.

**API:** `GET /my/jobs/:id` returns applications; `PUT /my/jobs/:id`
`{application_id}`. Hydrate the job from the list cache (gap U3).

### 4.6 Track the job

**Timeline labels** (see §8 for the full map):

```
Request sent → Provider assigned → Scheduled → In progress → Completed
```

**Screen layout**
- Sticky header: provider name, status chip, price.
- Timeline with timestamps and who acted.
- Next-step card: the single most useful action (message, confirm date, pay,
  confirm installation, release payment, review).
- Provider card with call/chat.
- Job details collapsible: service, address, budget, description, reference.
- Overflow: reschedule (via chat), cancel/terminate, report a problem.

**Live updates**
- Open `GET /jobs/:id/stream` while the screen is visible; close on background.
- Fallback poll every 15s foreground, 60s background, and on focus.
- Chat uses `GET/POST /jobs/:id/messages`.
- Location (when technician shares) via `GET /jobs/:id/location`; never show a
  map by default, only when the technician is en route.

### 4.7 Installation proof and handover

Two supported paths. **Make QR the primary path.**

#### Path A — QR handover (recommended)

```
Technician shows QR
   → Customer scans (camera) or taps the deep link
   → Review sheet: provider, amount, what you're confirming
   → [Confirm & release KES 3,500]
   → Job completed · payment release requested · optional rating
```

- The QR payload contains `pairing_id`, signature, code, amount, expiry. Parse it;
  do not ask the customer to type anything.
- Manual fallback: 6-digit code shown by the technician.
- **High-trust confirmation:** show the amount and provider name in large type,
  plus **“This confirms the installation and releases payment.”**
- Optional 1–5 rating at confirmation. Do not require text.
- Expired QR (`410`): **“This code expired. Ask the technician to refresh it.”**
- Already confirmed (`409`): show the completed state, not an error.

#### Path B — Proof review (remote / no QR)

```
Technician uploads photos, serial, checklist
   → Customer gets “Review installation” card
   → Photo gallery + checklist + serial
   → [Confirm installation] or [Report a problem]
   → Technician marks complete
   → Customer releases payment
```

- Proof requires at least one photo, a device serial, and a non-empty checklist.
- After confirming, tell the customer **“Installation confirmed. The provider
  will mark the job complete, then you can release payment.”**
- If the provider has already marked complete, the next-step card is
  **Release payment**.

**API:** `POST /jobs/:id/pairing-qr` (tech), `GET /jobs/:id/pairing-status`,
`POST /jobs/:id/confirm-pairing`, `POST /jobs/:id/installation-proof` (tech),
`GET /jobs/:id/installation-proof`, `POST /jobs/:id/installation-confirm`.

### 4.8 Pay and release

**Before work (optional hold)**
- Show **“Pay securely”** only when a provider is assigned.
- Sheet: amount, provider, phone (prefilled), provider rail (M-Pesa first).
- Use an idempotency key per attempt. Disable the button while pending.
- STK push pending state: **“Check your phone and enter your M-Pesa PIN.”**
  Poll `GET /jobs/:id/escrow` every 3s for 90s.
- On failure: keep the amount, offer **Try again** and **Change number**.

**After completion**
- Next-step card: **Release KES 3,500 to [Provider]**.
- Confirmation sheet repeats amount and payee and explains that release is final.
- On `202`: **“Release requested. The provider will be paid shortly.”**
- Receipt screen: amount, job, provider, date, reference, **Share receipt**.
- If escrow was already released by QR confirmation, show a receipt link, not a
  release button.

**API:** `POST /jobs/:id/payments`, `GET /jobs/:id/escrow`,
`POST /escrows/:id/release`.

### 4.9 Review, warranty, dispute

- **Review:** after `completed`, a single card on the job screen and a one-time
  prompt on Home. Stars + optional tags + optional text. **Not now** is always
  available. Reviews may be `pending` moderation; show “Published after review”
  only if the API returns that status.
- **Warranty:** completed job → **Report a recurrence**. Photos + description.
  Statuses: `open`, `in_progress`, `resolved`, `rejected`.
- **Dispute:** job overflow → **Report a problem**. Reason + description +
  evidence. Show the dispute thread and status. Withdraw is allowed while open.
- Do not surface warranty/dispute in global navigation; they belong to the job.

**API:** `/isps/:id/reviews`, `/technicians/:id/reviews`, `/jobs/:id/warranty-claims`,
`/jobs/:id/disputes`, `/disputes/:id`, `/disputes/:id/comments`.

### 4.10 Quotes received

```
Quote card → Quote detail (PDF-style)
   Header: provider, quote number, valid until
   Line items, transport, tax, total
   Terms, payment details
   [Decline]  [Accept quote]
```

- Accept confirmation: **“Accept this quote for KES X? This does not book the
  installation.”**
- After accept: show **“Quote accepted. Next: arrange installation with
  [Provider].”** with **Message provider** and, if a request is linked, **Open
  request**.
- If the quote is expired, disable Accept and show **“This quote expired on …”**.
- Public quote link (`/public/quotations/:code`) is view-only; accepting requires
  sign-in. Preserve the quote in the post-login return path.

---

## 5. ISP journeys

### 5.1 First login and profile readiness

```
Staff login → Profile checklist
   [ ] Business name + logo
   [ ] Description + customer care number
   [ ] Service area / coverage
   [ ] At least one package
   [ ] At least one technician
   [ ] Identity / business verification
```

- Use `GET /my/profile/completion` and `/my/missing-fields` to drive the checklist.
- Show the checklist on Home until 100%, but never block browsing jobs.
- Verification status is visible on the public card. Do not imply unverified ISPs
  are untrusted; say **“Verification pending.”**

### 5.2 Home dashboard

Order by urgency, not by widget count:

1. **New matches** (respond/decline)
2. **Jobs needing an offer** (broadcast, open)
3. **Active installations** (assigned/scheduled/in progress)
4. **Team availability** (who is online)
5. **Unread messages**
6. **Profile/verification prompt** (only if incomplete)

Avoid a wall of equal KPI cards. One compact summary line is enough:
**“3 new · 2 active · 1 needs attention.”**

### 5.3 Matches vs jobs — make the difference explicit

This is the most confusing part of the API:

| Concept | Endpoint | What it means | UI label |
|---|---|---|---|
| Match | `GET /my/matches` | A broadcast request near you | **“Nearby request”** |
| Acknowledge | `POST /matches/:id/respond` | “I've seen it” — does **not** assign or apply | **“Interested”** |
| Decline | `DELETE /matches/:id` | Remove from your list | **“Not for us”** |
| Apply / send offer | `POST /jobs/:id/apply` | Submit price + message to the customer | **“Send offer”** |
| Assignment | Customer chooses an application | Job becomes yours | **“Assigned”** |

**UX rule:** after “Interested”, the card changes to **“Send offer”** with copy
**“You'll be considered only after you send an offer.”** Never say “Accepted”.

### 5.4 Send an offer

Sheet:
```
Send an offer
Price (KES)        [ 3,500 ]
Message (optional) [ We can install tomorrow morning. ]
[Cancel]  [Send offer]
```
- Prefill price from the package or the customer's budget, never force it.
- Show what the customer sees: provider name, rating, price, message.
- After send: **“Offer sent. The customer will compare offers and choose.”**
- Allow updating the offer while the job is still open (same endpoint upserts).

### 5.5 Assign a technician

```
Job → [Assign technician]
   List: company technicians, availability, distance, active jobs
   Select → confirm: “Assign [Name]? They'll see the job and customer address.”
   → Job becomes scheduled
```

- Use `PUT /my/requests/:id/assign-technician`.
- If the job is a technician-service request, use
  `POST /my/technician-work-requests` instead of assigning an existing job.
- Show a warning if the technician is unavailable or already has an active job.
- After assignment, the technician appears on the job timeline.

### 5.6 Packages and coverage

- **Packages:** list with price, speed, billing cycle, active toggle. Create/edit
  in a full-screen form, not a modal. Preview the customer card before saving.
- **County pricing:** override per county; show the base price struck through only
  when an override exists.
- **Coverage:** add serviceability records by county/town/estate; status
  `serviceable` / `planned` / `not_serviceable`. Map preview uses
  `/geo/coverage-map`.
- **Waitlist:** show demand by area; a “planned” area with waitlist entries is a
  useful expansion signal.

### 5.7 Quote builder

```
New quote
  Customer (from job or search)
  Line items (item, qty, unit price, discount)
  Transport
  Tax (if configured)
  Payment method + details
  Terms + notes + expiry
  [Preview] → [Finalize quote]
```

- Finalizing returns a public code/link and a document. Offer **Share** and
  **Download**.
- Quote statuses: `FINALIZED`, `ACCEPTED`, `REJECTED`.
- Because acceptance does not change the job, the quote detail must show
  **“Next step: schedule the installation”** and link back to the job.
- Do not let the builder submit without at least one line item and a customer.

### 5.8 Team

- List company technicians with status (`active`, `suspended`, `inactive`),
  availability, rating, active jobs.
- Invite/add technician, link/unlink, suspend/activate.
- Use `GET /my/technicians`, `POST /my/technicians`, `POST /my/technicians/:id/link`,
  `POST /my/technicians/:id/end`, `PATCH /my/technicians/:id/status`.
- Removing a technician with active jobs requires a confirmation that explains
  what happens to those jobs.

### 5.9 Job lifecycle

- Status actions follow the state machine: **Accept → Start → Complete**.
- “Complete” is disabled until the customer confirms proof (API gate). Explain:
  **“Waiting for the customer to confirm the installation.”**
- QR handover is preferred; if used, the job completes on the customer's scan.
- Always show the customer's name, address, and preferred date above the fold.

---

## 6. Technician journeys

### 6.1 Availability first

- Home opens with a prominent **Available / Unavailable** switch.
- Going available requires a service area and at least one skill; if missing,
  route to the profile checklist instead of failing silently.
- Show **“You're visible to customers in [area]”** and the last update time.
- Availability should be one tap; persist it and retry if offline.

### 6.2 Find work

```
Jobs → Available
   Filters: county, town, service type
   Cards: title, area, budget, distance, posted time, customer identity
   [View]  [Send offer]
```

- Sort by distance + recency; do not hide budget.
- Show **“New”** for jobs posted in the last 24h.
- If the list is empty: **“No open jobs in [area] right now. We'll notify you when
  one appears.”** with **Change area** and **Refresh**.
- Applied jobs move to an **Applied** tab with status `pending`, `accepted`, or
  `rejected`.

### 6.3 Send an offer

- Price + short message. Prefill price/hour if set; allow a job-specific price.
- Show the customer's budget as context, not a constraint.
- After send: **“Offer sent. You'll be notified if you're chosen.”**

### 6.4 Execute a job

```
Assigned → Accept → Start travel → Start job → Upload proof → Generate QR
   → Customer confirms → Completed → Payment release requested
```

**Job detail** (hydrated from `/my/technician-jobs` list cache — gap U4):
- Customer name, phone, address, map pin, preferred date.
- Primary action changes with status:
  - `assigned` → **Accept job**
  - `accepted` → **Start job**
  - `in_progress` → **Upload proof** / **Show QR**
  - `completed` → **View receipt**
- Secondary: **Message**, **Call**, **Navigate**.
- Location sharing starts only when the technician taps **Start travel**, and stops
  at completion. Show a persistent indicator while sharing.
- If the customer cancels, show the reason and any completed-work note.

### 6.5 Proof

Required before completion:
- At least one photo (camera or gallery).
- Device serial.
- Checklist items (e.g. cable secured, signal tested, speed tested, customer
  shown).
- Optional notes.

UX:
- Use a single scrolling form with a progress count (**“2 of 3 required”**).
- Compress images client-side; show upload progress per photo; allow retry.
- Save a local draft; proof uploads can be slow.
- After save: **“Proof submitted. Ask the customer to confirm.”**

### 6.6 QR handover

- **Show QR** is the primary action when proof is ready.
- Display a large QR, the 6-digit fallback code, the amount, and a 10-minute
  countdown.
- Copy: **“Ask the customer to scan this. Confirming completes the job and
  releases payment.”**
- Refresh QR when it expires; do not reuse.
- After confirmation: success screen with amount released and rating received.

### 6.7 Complete and get paid

- If QR is used, completion and release are automatic.
- If proof review is used, wait for customer confirmation, then **Mark complete**.
  Show **“Waiting for customer confirmation”** with a nudge button.
- Completion asks for warranty days (0–3650). Default 0; explain **“Optional
  warranty for this installation.”**
- Earnings screen:
  - Settled, pending release, completed jobs, rating.
  - Each entry links to the job and receipt.
  - No payout endpoint exists; **“Payouts are handled by Ispilo”** with support.

---

## 7. Cross-cutting behaviour

### 7.1 Navigation and deep links

- Use `go_router` with role guards. A deep link while signed out is stored and
  replayed after auth.
- Canonical deep links: `/jobs/:id`, `/isps/:id`, `/technicians/:id`,
  `/quotations/:id`, `/pairing?job=…&code=…`.
- If the target cannot be fetched (missing detail route), load the parent list,
  find the ID, then render. If not found, show a neutral “This item is no longer
  available” with **Go to requests**.
- Never leave a back stack that returns to auth after sign-in.

### 7.2 Realtime and notifications

- SSE: `GET /notifications/stream` and `GET /jobs/:id/stream`.
- Reconnect with backoff (2s → 4s → 8s → 15s, cap 30s) and a jitter.
- On reconnect, refetch the list/detail to close gaps.
- Notification list: group by Today / Earlier; unread dot; mark read on open;
  “Mark all read”.
- Deep link map:
  - `job.*` → job detail
  - `quotation.*` → quote detail
  - `message.*` → chat thread
  - `payment.*` → escrow/receipt
- No FCM: badges update only while the app is running or on focus. Do not show
  “Push notifications” in settings until the server supports it.

### 7.3 Chat

- Job-scoped only. Entry points: job detail, notification, inbox.
- Optimistic send with a pending tick; retry on failure; show delivered/read when
  available.
- Do not allow chat before assignment unless the API permits the participant;
  otherwise hide the action.
- Keep the composer above the keyboard; preserve draft per job.
- Report/block actions live in the thread overflow.

### 7.4 Search

- Debounce 300 ms; cancel in-flight requests.
- Recent searches (local) + suggestions (`/search/suggest`).
- Tabs: ISPs · Technicians · Locations · Packages.
- Show `meta.total`; if `meta.degraded` or `meta.fallback`, show
  **“Showing approximate results.”**
- Empty: **“No matches for ‘…’. Try a town or service.”** with clear filters.

### 7.5 Location and permissions

- Ask for location only when the user taps **Use my location** or **Near me**.
- Explain the benefit in one line before the OS prompt.
- Denied: manual picker, no repeated prompts. “Not now” is a real option.
- Store Home/Work addresses locally and reuse them in requests.
- Never block browsing on location.

### 7.6 Security in the flow

Security is a UX state, not a hidden layer. The user should feel protected, not
interrogated.

| Moment | What the user sees |
|---|---|
| OTP | **“Ispilo will never ask for this code in chat or by phone.”** The code is never shown in a notification. |
| First chat | **“Never pay outside the app. Report anyone who asks.”** A report action is one tap away. |
| Payment | Server-confirmed amount, payee, and a **“This releases payment”** warning. No one-tap release. |
| QR handover | Preview the provider and amount, then **Confirm & release**. A scan never auto-confirms. |
| KYC | **“Only the verification team can review this.”** Screenshots are blocked; the image is not cached. |
| Session expiry | **“For your security, sign in again.”** Keep the route, restore the draft, and return the user to the same step. |
| Deep link | Fetch and re-authorize the object; if it is not yours, show a neutral “not available” state. |
| Logout | Clear tokens, cached PII, drafts, and badges; confirm locally even if the network call fails. |

Do not show raw security errors, server stack traces, or whether another account
exists. Security copy should name the next safe action.

### 7.7 Offline and weak networks

- Cache last-good data per screen; show it with a **“Last updated 12 min ago”**
  line.
- Offline banner: **“You're offline. Showing saved results.”** with Retry.
- Queue only safe actions: drafts, favourites, read state, availability toggle.
  Never queue payments, assignments, or job completion.
- Images: cached, low-quality placeholder, retry on tap.
- Timeouts: connect 10s, receive 20s; surface a retry, not a raw error.

### 7.8 Errors and rate limits

| Code | User-facing behaviour |
|---|---|
| `400` | Inline field error where possible; otherwise “Check your details.” |
| `401` | Refresh once; if it fails, re-auth and preserve destination |
| `403` | “You don't have access to this action.” Hide impossible actions |
| `404` | Neutral “No longer available” + parent destination |
| `409` | Explain the conflict and refresh the resource |
| `410` | Expired QR/code; offer refresh |
| `429` | Countdown from `Retry-After`; disable the action |
| `5xx` | “Something went wrong on our side.” Retry + support reference |

Never show raw JSON, stack traces, or “Unknown error”.

### 7.9 Refresh model

- **On focus:** refetch active lists if older than 60s.
- **Pull-to-refresh:** always available on lists.
- **SSE:** patch the visible item; do not refetch the whole list on every event.
- **Stale-while-revalidate:** show cached content immediately, then update.
- **After mutation:** update the local cache optimistically, then reconcile with
  the server response.

---

## 8. Status model and copy

Never show a raw status. Map every value to a label, tone, and action.

### 8.1 Job status

| Raw | Label | Tone | Customer action | Provider action |
|---|---|---|---|---|
| `open` | Looking for providers | info | Pause, cancel, view offers | Send offer |
| `assigned` | Provider assigned | primary | Message, pay | Accept job |
| `scheduled` | Scheduled | primary | Confirm time, message | Start job |
| `accepted` | Accepted | primary | Message, pay | Start job |
| `in_progress` | Installation in progress | warning | Message, view location | Upload proof |
| `completed` | Completed | success | Release payment, review | View receipt |
| `cancelled` | Cancelled | neutral | View reason | — |
| `unavailable` | Paused | neutral | Resume | — |
| `lost` | Closed | neutral | New request | — |
| `deleted` | Removed | neutral | — | — |

Progress: `open` 15% → `assigned` 35% → `scheduled/accepted` 50% →
`in_progress` 75% → `completed` 100%.

### 8.2 Other statuses

| Entity | Values | Label / action |
|---|---|---|
| Application | `pending`, `accepted`, `rejected` | “Offer received”, “Chosen”, “Not selected” |
| Match | `notified`, `seen`, `assigned`, `declined` | “New”, “Seen”, “Assigned”, “Declined” |
| Quotation | `FINALIZED`, `ACCEPTED`, `REJECTED` | “Awaiting your decision”, “Accepted”, “Declined” |
| Escrow | `held`, `release_requested`, `released`, `refunded` | “Paid securely”, “Releasing”, “Released”, “Refunded” |
| Proof | `pending`, `approved`, `rejected` | “Awaiting confirmation”, “Confirmed”, “Needs attention” |
| Dispute | `open`, `in_progress`, `resolved`, `withdrawn` | “Open”, “Under review”, “Resolved”, “Withdrawn” |
| Warranty | `open`, `in_progress`, `resolved`, `rejected` | Same pattern |
| Identity | `unverified`, `pending`, `id_verified`, `business_verified`, `both` | “Not verified”, “Under review”, “ID verified”, “Business verified” |
| Subscription | `pending`, `active`, `suspended`, `cancelled`, `expired` | “Pending”, “Active”, “Suspended”, “Cancelled”, “Expired” |

Tone mapping follows `AppStatusColors` in the design system. Always pair color
with icon + label.

---

## 9. Friction log and API gaps

Severity: **P0** blocks release, **P1** degrades a core flow, **P2** papercut.

| # | Sev | Finding | UX workaround now | Recommended API fix |
|---|---|---|---|---|
| U1 | P0 | No OTP resend for an unverified user; `login` rejects unverified accounts | Show expiry early; preserve `user_id`; offer support. Never let the user think resend works | `POST /auth/resend-otp` for unverified users, or allow `login` to reissue |
| U2 | Resolved | Refresh returns a rotated replacement token | Store both tokens in encrypted storage; preserve them during transient outages | Keep rotation contract-tested |
| U3 | P1 | Customer `GET /my/jobs/:id` returns applications only, not the job | Hydrate detail from `/my/jobs` cache; deep link loads list then finds ID | Include the job object (or add `GET /my/jobs/:id/detail`) |
| U4 | P1 | No technician job detail route | Hydrate from `/my/technician-jobs`; keep SSE patching | Add `GET /my/technician-jobs/:id` |
| U5 | P1 | Accepting a quote does not update the job or assign the provider | Show a clear next step; link quote → job; never imply booking | On accept, link/update the request status |
| U6 | P1 | Match acknowledge is not an application | Separate **Interested** and **Send offer**; copy explains it | Return application state on matches |
| U7 | Resolved | Public signup supports all three app roles | Keep role tabs and role-specific validation aligned with the API | Keep server role authorization authoritative |
| U8 | P2 | Completion requires customer-confirmed proof | Gate “Mark complete”, show waiting state, nudge customer | Return a specific `proof_required` error code |
| U9 | P2 | QR confirmation requests escrow release immediately | High-trust confirmation sheet with amount and payee | Keep; add an explicit `release` flag if partial release is ever needed |
| U10 | P2 | No push adapter (SSE only) | In-app realtime; refresh on focus; no push promises | Add FCM/APNs and device token registration |
| U11 | Resolved | SMS password reset is available to every role | Link every password form to the shared recovery screen | Keep reset revoking prior refresh sessions |
| U12 | P2 | No reschedule endpoint | Use chat + a structured message | `POST /jobs/:id/reschedule` |
| U13 | P2 | Cancel/terminate reasons are free text | Preset reasons + optional note | Reason codes |
| U14 | P2 | No technician payout endpoint | Show payout status + support | Payout summary/history |
| U15 | P3 | Mixed list envelopes (`Data` array vs `{requests}`) | Normalize in the API client | Standardize envelopes |
| U16 | P3 | Search can degrade (`meta.degraded`) | Show “approximate results” | Keep the flag |

**Release gate:** U1 and U2 must be fixed before shipping auth. U3–U6 need
explicit UX handling even if the API is not changed.

---

## 10. Screen-flow diagrams

### 10.1 Customer

```mermaid
flowchart TD
  A[Launch] --> B{Session?}
  B -- yes --> C[Home]
  B -- no --> D[Guest browse]
  D --> E[Set area]
  E --> F[ISP detail / package]
  F --> G[Request installation]
  G --> H{Auth?}
  H -- no --> I[Phone + OTP]
  I --> H2[Resume draft]
  H -- yes --> H2
  H2 --> J[Request sent · open]
  J --> K[Offers / matches]
  K --> L[Choose provider]
  L --> M[Assigned]
  M --> N[Chat · schedule · pay]
  N --> O[In progress]
  O --> P{Handover}
  P -- QR --> Q[Confirm & release]
  P -- Proof --> R[Confirm proof]
  R --> S[Provider completes]
  S --> T[Release payment]
  Q --> U[Completed]
  T --> U
  U --> V[Review / warranty]
```

### 10.2 ISP

```mermaid
flowchart TD
  A[Staff login] --> B[Home]
  B --> C{Profile complete?}
  C -- no --> D[Checklist]
  C -- yes --> E[Matches / available jobs]
  E --> F[View request]
  F --> G[Interested?]
  G --> H[Send offer]
  H --> I[Wait for customer]
  I -- chosen --> J[Assigned]
  I -- not chosen --> E
  J --> K[Assign technician / schedule]
  K --> L[Track installation]
  L --> M[Complete / QR]
  M --> N[Paid]
```

### 10.3 Technician

```mermaid
flowchart TD
  A[Login] --> B{Profile + area + skills?}
  B -- no --> C[Onboarding checklist]
  B -- yes --> D[Available jobs]
  D --> E[Send offer]
  E --> F{Chosen?}
  F -- no --> D
  F -- yes --> G[Assigned]
  G --> H[Accept]
  H --> I[Travel / start]
  I --> J[Upload proof]
  J --> K[Show QR]
  K --> L[Customer confirms]
  L --> M[Completed + release]
  M --> N[Earnings]
```

---

## 11. Microcopy deck

Use sentence case. No exclamation marks. No “Oops”.

### Buttons
- **Send request**
- **Send offer**
- **Choose provider**
- **Confirm installation**
- **Release payment**
- **Mark complete**
- **Show QR**
- **Message provider**
- **Pause requests**

### Empty states
- Requests: **“No requests yet. Tell us what you need and nearby providers will respond.”**
- Offers: **“No offers yet. Most requests get their first offer within 30 minutes.”**
- Available jobs: **“No open jobs in Westlands right now. We'll notify you when one appears.”**
- Notifications: **“You're all caught up.”**
- Chat: **“Messages about this job will appear here.”**

### Status and waiting
- **“Sent to 4 providers near you.”**
- **“Usually heard back within 30 minutes.”**
- **“Waiting for the customer to confirm the installation.”**
- **“The provider will mark the job complete, then you can release payment.”**

### Errors
- OTP wrong: **“That code didn't match. 4 attempts left.”**
- OTP expired: **“This code has expired. Contact support to get a new one.”**
- Job taken: **“This request was already filled. Here's the latest.”**
- Offline: **“You're offline. Showing saved results.”**
- Generic: **“Something went wrong on our side. Try again.”**
- Payment: **“We couldn't start the payment. Check the number and try again.”**

### Money
- **“You'll pay KES 3,500 securely. The provider is paid after you confirm.”**
- **“This confirms the installation and releases KES 3,500 to [Provider].”**
- **“Release is final. The provider will be paid shortly.”**

---

## 12. UX acceptance criteria

A flow is done when:

- [ ] It has a first-run path, a returning path, and a deep-link path.
- [ ] Every step has a loading, empty, error, and offline state.
- [ ] The primary action is visible without scrolling on a 360×640 screen.
- [ ] The user can go back without losing input.
- [ ] The status is explainable in one sentence.
- [ ] All money/assignment actions have a confirmation with amount + name.
- [ ] `401`, `403`, `404`, `409`, `429`, and `5xx` have designed copy.
- [ ] Rate limits and OTP expiry are visible before they block the user.
- [ ] Works at 320 px width, 200% text, light and dark.
- [ ] Screen-reader labels exist for icon-only actions.
- [ ] Analytics events fire for start, success, failure, and abandon.

### Metrics to watch

- Time to first request (target: < 90s returning, < 3 min new).
- Request completion rate (started → sent).
- Offer response time; assignment rate.
- Job completion without support contact.
- Payment success rate; release time after completion.
- OTP verification success; resend/support rate.
- 7-day repeat request rate.

---

## 13. Flutter mapping

| Flow | Route | Guard | Primary state |
|---|---|---|---|
| Welcome | `/welcome` | public | local area |
| Phone | `/auth/phone` | public | draft phone |
| OTP | `/auth/otp` | public | `pendingUserId`, expiry |
| Staff | `/auth/staff` | public | — |
| Home | `/home` | role | location, feed |
| Explore | `/explore` | public | filters |
| ISP detail | `/isps/:id` | public | ISP + packages |
| Technician | `/technicians/:id` | public | profile + reviews |
| New request | `/requests/new` | customer | draft |
| Request detail | `/requests/:id` | customer | job + applications |
| Job detail | `/jobs/:id` | participant | job + timeline |
| Available jobs | `/jobs/available` | tech/isp | filters |
| Quote | `/quotations/:id` | participant | quote |
| Chat | `/jobs/:id/chat` | participant | thread |
| Pairing | `/pairing` | customer | QR payload |
| Settings | `/settings` | auth | prefs |
| State screens | `/offline`, `/maintenance`, `/error` | public | — |

**State machines to implement explicitly**
- `AuthState`: signedOut → otpPending → authenticated → refreshing → expired.
- `RequestState`: draft → submitting → open → assigned → inProgress → completed.
- `PaymentState`: idle → initiating → pending → held → releasing → released/failed.
- `PairingState`: idle → showing → scanned → confirming → confirmed/expired.

**Cache keys**
- `jobs:list:<role>:<status>`
- `job:<id>` (hydrated; never assume a detail endpoint)
- `isps:list:<county>`, `isp:<id>`, `isp:<id>:packages`
- `technicians:list:<county>:<skill>`
- `notifications:list`, `chat:<jobId>`
- `serviceability:<county>:<town>:<estate>`

**Analytics events**
`auth_phone_submit`, `auth_otp_success`, `auth_otp_fail`, `request_start`,
`request_submit`, `offer_sent`, `provider_assigned`, `job_started`,
`proof_submitted`, `pairing_confirmed`, `payment_initiated`, `payment_held`,
`payment_released`, `review_submitted`, `support_opened`.

---

## 14. What not to do

- Don't show a login wall before discovery.
- Don't ask for a role on signup.
- Don't promise push notifications.
- Don't show “Pay” before a provider is assigned.
- Don't let “Mark complete” run before proof is confirmed.
- Don't treat match acknowledgement as an application.
- Don't treat quote acceptance as a booking.
- Don't auto-release money without an explicit amount + payee confirmation.
- Don't hide a disabled action without explaining why.
- Don't use raw status codes, raw errors, or lorem ipsum.
