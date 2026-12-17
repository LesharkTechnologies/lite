# Ispilo Lite — Security

**Scope:** the Flutter client and its use of the Go API. This is a code-review and
design baseline, not a penetration-test report. It covers the path from **user
input → device → app → network → API → database → response → UI**.

> Related: [`UX_FLOWS.md`](./UX_FLOWS.md) for the user-facing behaviour of security
> states, and [`ARCHITECTURE.md`](./ARCHITECTURE.md) for the client structure.

> **Storage decision (Ispilo client): Cloudflare R2 only; never Cloudflare R2.** Do not
> add Cloudflare R2 SDKs, URLs, signatures, or upload requests to Flutter. The hosted
> Go API currently documents Cloudflare R2-backed upload routes; because the API is
> not being changed, uploads and remote diagnostic-log delivery remain blocked
> until an existing R2-capable API route is confirmed. Never embed R2 credentials
> in the app or upload logs directly to a bucket. Keep user-facing network errors
> generic and queue only sanitized diagnostic metadata for a server-authorized
> R2 delivery path.

---

## 0. Security invariants

1. **The client is untrusted.** Every rule enforced in Flutter is UX; the server is
   authoritative.
2. **Never trust a value because it came from the app.** Price, role, status,
   ownership, provider, and user ID are decided server-side.
3. **Least privilege.** Request the smallest token scope, expose the smallest API
   surface, and keep DB users away from DDL.
4. **Fail closed.** Missing secrets, failed TLS, invalid signatures, and expired
   sessions stop the action instead of degrading to insecure behaviour.
5. **Minimise data.** Do not collect, cache, log, or display PII that the screen
   does not need.
6. **Defence in depth.** Validation exists at the form, DTO, handler, service,
   repository, and database layers. One bypass must not be enough.
7. **Money and identity need step-up.** Payments, escrow release, KYC, and account
   changes get a confirmation and, where possible, re-authentication.

### Data-flow diagram

```text
User input
  │
  ├─ 1. Flutter form validation ......... type, length, enum, range, format
  ├─ 2. Typed request model ............. no free-form maps, no SQL strings
  ├─ 3. Dio client ...................... HTTPS, auth header, timeouts, pinning
  ├─ 4. Edge ............................ WAF, rate limit, body cap, headers
  ├─ 5. API middleware ................. JWT verify, role guard, account active
  ├─ 6. Handler ........................ strict JSON, field limits, enum checks
  ├─ 7. Service ........................ ownership, participant, state transition
  ├─ 8. Repository ..................... parameterised SQL ($1), whitelisted sort
  ├─ 9. PostgreSQL ..................... least-privilege role, constraints, RLS*
  ├─ 10. Response ...................... projection, no secrets, no stack traces
  └─ 11. Flutter render ................ plain text, URL allowlist, no HTML
```

> **Note:** Row-level security is a worthwhile future hardening step; today
> ownership is enforced in repository queries.

---

## 1. Threat model

### Assets

| Asset | Why it matters |
|---|---|
| Phone number + OTP | Account takeover, SIM-swap fraud |
| Access + refresh tokens | Full account access |
| KYC documents / ID numbers | Identity theft, KDPA breach |
| Job addresses + live location | Physical safety, stalking |
| Chat messages | Harassment, extortion, PII |
| Escrow state + payment phone | Financial loss, fraud |
| Provider ratings/reviews | Reputation manipulation |
| Admin session | Platform-wide compromise |

### Actors

- Opportunistic scanner / scripted bot
- Malicious customer, provider, or competitor
- Fraudster abusing payments or refunds
- Thief with a lost/unlocked phone
- Network attacker on public Wi-Fi
- Malicious or compromised third-party package
- Insider/admin with excessive access

### Trust boundaries

1. User ↔ device
2. Device ↔ app sandbox
3. App ↔ network
4. Network ↔ API edge
5. API ↔ database / Redis / queue
6. API ↔ third parties (Cloudflare R2, SMS, M-Pesa, Airtel)

---

## 2. User → app: input is hostile by default

### 2.1 Validate at the form, but never only there

| Field | Client rule | Server authority |
|---|---|---|
| Phone | Normalise to `+254…`; E.164 pattern; max 16 chars | `ValidatePhone` E.164 regex |
| OTP | Exactly 6 digits; numeric keyboard; no spaces | 6-digit check + attempt limit |
| Name | 2–80 chars; trim; reject control chars | Required on register |
| Email | RFC-lite pattern; max 254; optional | `omitempty,email` |
| County/town/village | Picker from API; max 80 chars | Stored and compared |
| Service type | Fixed enum | Enum validation |
| Budget/price | Numeric, `>= 0`, `<= 10,000,000`, max 2 decimals | Money validation |
| Speed | Integer, `1–10000` Mbps | Stored as int |
| Date | ISO-8601/RFC3339; not in the past by more than 5 min | Parsed by server |
| Description/message | Max 2,000 (job) / 4,000 (chat); trim | Length check |
| ID number | 4–20 alphanumeric; no spaces | Length/type check |
| URLs | HTTPS + allowlisted host only | `Cloudflare R2URLs` |
| IDs | UUID format before use | Parameterised lookup |

**Rules**
- Use `TextInputType`, `FilteringTextInputFormatter`, and `LengthLimitingTextInputFormatter`
  as the first gate.
- Reject control characters (`\u0000`–`\u001F`) and bidi overrides in names,
  messages, and review text. They enable spoofing and log injection.
- Normalise Unicode (NFC) before comparison; do not silently strip accents.
- Show inline errors, but never echo raw server errors.
- Do not put user input into `Semantics` labels or analytics without redaction.

### 2.2 Social-engineering defenses

- The OTP screen says: **“Ispilo will never ask for this code in chat or by
  phone.”**
- Chat shows a persistent safety notice on first open: **“Never pay outside the
  app. Report anyone who asks.”**
- A provider asking for an off-platform deposit is a reportable abuse signal.
- Payment and release screens show the **server-confirmed** amount and payee.
- Never render a “support agent” message from a normal chat thread.

### 2.3 Clipboard and screenshots

- Do not offer “copy” for OTP, ID numbers, full phone numbers, or payment
  references.
- If copy is unavoidable, clear the clipboard after 30 seconds.
- Mark OTP, KYC, payment, receipt, and dispute-evidence screens as secure
  (Android `FLAG_SECURE`; iOS app-switcher blur).
- Do not include sensitive values in notification previews.

---

## 3. Device → app: local storage and app integrity

### 3.1 Token storage

- **Refresh token:** `flutter_secure_storage` (Android Keystore / iOS Keychain),
  `ThisDeviceOnly`, no iCloud/Google backup.
- **Access token:** memory only where possible; if persisted, same secure store.
- **Never** use `shared_preferences`, a plain file, Hive, or Drift for tokens.
- Clear tokens, user, caches, drafts, and badges on logout, account switch, role
  change, or a failed refresh.

```dart
// Illustrative — pin the package version and verify current options.
const storage = FlutterSecureStorage(
  aOptions: AndroidOptions(encryptedSharedPreferences: true),
  iOptions: IOSOptions(
    accessibility: KeychainAccessibility.first_unlock_this_device,
  ),
);
```

### 3.2 PII cache

- Cache only what the screen needs; prefer IDs and display fields over full
  records.
- Encrypt the local database if it stores addresses, phone numbers, KYC state, or
  chat. Use SQLCipher or an encrypted Hive box; do not rely on the app sandbox
  alone on rooted devices.
- Exclude KYC images and payment receipts from the image cache.
- Android: `android:allowBackup="false"` and `dataExtractionRules` exclude secure
  storage and cache. iOS: mark cache files “do not back up”.
- Provide **Clear cache** in Settings; clear on logout.

### 3.3 App lock

- Optional biometric/PIN lock for all roles, **required** for ISP/admin and
  recommended for technicians.
- Lock after 5 minutes in the background; require unlock before payment, release,
  KYC, or account deletion.
- Use `local_auth` with device-credential fallback; never store the biometric
  result as authorization.

### 3.4 Root / jailbreak / tampering

- Treat root/jailbreak as a **risk signal**, not a hard block. Blocking creates
  support pain and is bypassable.
- Do not store secrets in the app; there is nothing to protect by obfuscation
  alone.
- Release builds: `--obfuscate --split-debug-info`, signed with Play App Signing /
  Apple distribution.
- Add Play Integrity / App Attest in a later phase for high-value actions
  (payments, payouts, admin).
- Never trust a client-side “isPremium” or “isVerified” flag.

### 3.5 Logging

Never log or send to analytics:

- tokens, refresh tokens, OTPs, passwords
- full phone/email, ID numbers, addresses
- chat bodies, review text, dispute evidence
- payment references or provider payloads

Use a redactor at the Dio/logger boundary. In release, disable verbose network
logging entirely. Crash reports may include a user hash and route name, not PII.

---

## 4. App → network: transport security

### 4.1 TLS rules

- Release builds **must** use `https://`; fail the build if `API_BASE_URL` is not
  HTTPS. `http://10.0.2.2` is allowed only in debug.
- Android: `android:usesCleartextTraffic="false"`; network-security-config blocks
  cleartext except debug loopback.
- iOS: App Transport Security on; no arbitrary loads.
- Do not implement `badCertificateCallback => true`. That disables the only
  integrity check the user has.
- Validate the certificate chain and hostname. Pin the **API** SPKI with at least
  one backup pin and a rotation plan; do not pin Cloudflare R2 or payment providers
  (they rotate independently). If the team cannot operate pins, rely on TLS +
  Play Integrity and document the decision.

### 4.2 Dio hardening

- Connect timeout 10s; receive timeout 20s (longer for uploads).
- Retry only GET/HEAD, max 2, with jitter. Never auto-retry POST/PUT/PATCH/DELETE.
- Send `Idempotency-Key` on create/pay/release; reuse it on retry.
- Send `X-Request-ID` for correlation; never send device fingerprints.
- Reject responses that are not JSON when JSON is expected; cap error-message
  length before display.
- Do not follow redirects to non-allowlisted hosts.
- Do not attach the Authorization header to third-party upload URLs; Cloudflare R2
  uses its own signature.

### 4.3 URL allowlist

Any URL opened from API data (logo, portfolio, quote PDF, support link) must pass:

```dart
const allowedHosts = {
  'lite.ispilo.co.ke',
  'ispilo.co.ke',
  'media.ispilo.co.ke',
  'quotations.ispilo.co.ke',
};

bool isAllowedUrl(String raw) {
  final uri = Uri.tryParse(raw);
  if (uri == null || uri.scheme != 'https') return false;
  if (uri.userInfo.isNotEmpty) return false;
  return allowedHosts.any(
    (h) => uri.host == h || uri.host.endsWith('.$h'),
  );
}
```

Open external links only after a confirmation sheet. Never pass a URL directly to
`url_launcher` without this check.

---

## 5. Input → database: rejecting SQL injection

SQL injection is not prevented by “sanitising quotes”. It is prevented by keeping
data and code separate.

### 5.1 Three gates

**Gate 1 — App**

- Send typed DTOs, never raw SQL or string-built queries.
- Validate enums, numbers, dates, UUIDs, and lengths before sending.
- Never send a `sort` or `order` string that the server does not whitelist.
- Local Drift queries must use bound variables.

**Gate 2 — API**

The Go code already uses PostgreSQL placeholders (`$1`, `$2`, …). Dynamic SQL is
limited to placeholder positions and fixed clauses. Keep it that way:

```go
// Safe: value is bound, not interpolated.
rows, err := r.db.Query(
    `SELECT id, name FROM isps WHERE county = $1 AND is_active = true`,
    county,
)

// Safe: fmt.Sprintf only builds placeholder indexes and a whitelisted ORDER BY.
where = append(where, fmt.Sprintf("p.category=$%d", len(args)))
order := "cheapest_price ASC"
if filter.Sort == "price_desc" {
    order = "cheapest_price DESC"
}
```

**Forbidden**

```go
// SQL injection: user input becomes SQL.
query := "SELECT * FROM users WHERE phone = '" + phone + "'"

// SQL injection through ORDER BY (cannot be parameterised).
query := "SELECT * FROM isps ORDER BY " + r.URL.Query().Get("sort")

// SQL injection through an IN list built by string join.
query := "SELECT * FROM jobs WHERE id IN (" + ids + ")"
```

**Gate 3 — Database**

- The API connects with a role that has no DDL and no `SUPERUSER`.
- Separate reader/writer is already used; keep both least-privilege.
- Use constraints and foreign keys so invalid states fail even if a handler is
  bypassed.
- Do not expose database errors to clients; log a correlation ID instead.

### 5.2 Dynamic clauses

| Pattern | Rule |
|---|---|
| `WHERE` | Build with `$n` placeholders; append values to `args`, never to the SQL string |
| `ORDER BY` | Map user input to a fixed whitelist; never pass it through |
| `LIMIT/OFFSET` | Bind as integers and cap the maximum |
| `IN (...)` | Generate `$1,$2,…` from the slice length; bind values |
| `LIKE/ILIKE` | Bind the pattern, and escape `%`, `_`, `\` if the user should not use wildcards |
| JSON/array | Decode into a typed struct; validate each item |
| Identifiers/table names | Never user-controlled; if unavoidable, allowlist |

### 5.3 Local database (Drift / SQLite)

```dart
// Safe.
final rows = await db.customSelect(
  'SELECT * FROM jobs WHERE status = ? AND county = ? LIMIT ?',
  variables: [
    Variable.withString(status),
    Variable.withString(county),
    Variable.withInt(50),
  ],
).get();

// Forbidden.
await db.customStatement(
  "SELECT * FROM jobs WHERE status = '$status'",
);
```

Also:

- Use Drift’s generated tables/columns for normal CRUD.
- Escape `%` and `_` in local search:

```dart
String escapeLike(String value) => value
    .replaceAll('\\', '\\\\')
    .replaceAll('%', '\\%')
    .replaceAll('_', '\\_');
```

- Never store a raw SQL string from an API response.
- Cap local result sets; do not let a malicious server response create millions of
  rows.
- If the local DB is encrypted, keep the key in secure storage and rotate on
  logout.

### 5.4 Search / NoSQL / Elasticsearch

- The API uses structured `multi_match` queries, not raw `query_string`. Keep it
  structured; never pass user JSON into an ES query body.
- Escape or reject Lucene control characters if a raw query mode is ever added.
- Treat search results as untrusted data when rendering.

### 5.5 Injection test payloads

Run these against every string field, sort parameter, and path ID:

```text
' OR '1'='1
" OR "1"="1
1; DROP TABLE users;--
1' UNION SELECT NULL--
%' OR name LIKE '%'--
_%_
\'; WAITFOR DELAY '00:00:05'--
\u0000
<long 10k string>
```

Expected: the value is treated as a literal, the request is rejected with `400`,
or the result is empty. **Never** a `500`, a SQL error, a delay, or a full table.

### 5.6 Other injection classes

| Class | Control |
|---|---|
| Command injection | No `Process.run` with user input; server avoids shelling out |
| Path traversal | Never use a user filename as a storage path; Cloudflare R2 server-scoped folder |
| SSRF | Server never fetches user-submitted URLs; app never fetches arbitrary URLs |
| Template injection | No user-controlled templates; fixed copy/i18n keys |
| Log injection | Strip CR/LF and control chars before logging |
| CSV injection | Prefix `= + - @` when exporting user text to CSV |
| Deserialization | JSON only; typed models; no dynamic code loading |

---

## 6. Output → UI: XSS and unsafe rendering

Flutter’s `Text` widget is not an HTML renderer, so normal labels and chat are
safe **if** you do not opt into HTML. Risks appear in WebViews, share pages, and
link previews.

- Render chat, reviews, and descriptions as plain text. Do not enable raw HTML
  markdown.
- If a WebView is used for quote PDFs or public pages:
  - `javaScriptEnabled: false` unless a specific page requires it.
  - `allowFileAccess: false`, `allowContentAccess: false`.
  - Navigation allowlist; block `file://`, `javascript:`, `intent://`, and
    `data:` URLs.
  - No `addJavascriptInterface`.
  - Show the host before opening an external link.
- Linkify only `https://` URLs that pass the allowlist.
- Do not render server-provided HTML in a `TextSpan` or `Html` widget.
- Server public pages must escape user content and keep the existing CSP; the app
  must not weaken it.
- Treat QR payloads and deep links as hostile input (§8).

---

## 7. Media and KYC

### 7.1 Upload rules

- Accept images only: JPEG, PNG, WebP, HEIC/HEIF.
- Enforce size before upload: profile/logo 5 MB, proof/portfolio 15 MB, chat 10 MB.
- Re-encode/compress locally to strip EXIF GPS and thumbnails.
- Upload via a server-issued Cloudflare R2 signature; never embed the API secret.
- Show upload progress and retry; do not silently drop a failed proof photo.
- Do not trust the file extension; the server checks magic bytes.

### 7.2 KYC documents — high sensitivity

Current API risk: identity documents are uploaded to Cloudflare R2 and submitted as
a `secure_url`. A normal Cloudflare R2 `secure_url` is publicly retrievable by anyone
who knows it. Host allowlisting does not make it private.

Required app behaviour:

- Preview from the local file only; do not cache the uploaded image.
- Mark the screen secure (no screenshots, blurred app switcher).
- Delete the temp file after upload.
- Never put the URL in logs, analytics, chat, or notifications.
- Show **“Only the verification team can review this.”**

Required server fix:

- Use Cloudflare R2 authenticated delivery or a private bucket.
- Return short-lived signed URLs to admins only.
- Audit every admin view.
- Verify the submitted `public_id` belongs to the user's folder, not just the
  host.
- Set a retention period and delete rejected documents.

### 7.3 Malware and image bombs

- Keep image codecs and Flutter updated.
- Re-encode uploads; do not serve original bytes.
- Cap pixel dimensions and decode time.
- Cloudflare R2 transformations can normalise format and strip metadata.

---

## 8. Deep links, QR, and pairing

- Prefer HTTPS App Links / Universal Links. If a custom scheme is used, treat it
  as untrusted input and verify the host/path mapping.
- Allowlist routes and validate IDs:

```text
/jobs/<uuid>
/isps/<uuid>
/technicians/<uuid>
/quotations/<uuid>
/pairing?job=<uuid>&...
```

- Reject unknown schemes, hosts, huge payloads, and non-UUID IDs.
- A QR code is **not** proof of payment or identity. The server verifies the
  signature, expiry, job, technician, customer, amount, and currency.
- Never auto-confirm a pairing on scan. Show the provider, server-confirmed
  amount, and **“Confirm & release”**.
- Reject expired/used codes with a clear recovery (“Ask the technician to refresh
  the QR”).
- Do not put secrets or PII in the QR beyond what the signed payload requires.
- Rate-limit pairing confirmation attempts; log failures.

---

## 9. Authentication and session security

### 9.1 Customer OTP

- 6 digits, 10-minute TTL, hashed at rest, single-use.
- 30s resend cooldown, 3 requests/15 min, 10/IP, 5 verification attempts.
- Never reveal whether a phone is registered. Use: **“If this number is
  registered, we sent a code.”** (The current API returns distinct errors — see
  S7.)
- Do not allow OTP in a URL, query string, or analytics event.
- Warn about SIM swap and never accept an OTP read aloud by a “support agent”.
- On success, rotate the session and clear the pending OTP state.

### 9.2 Staff passwords

- bcrypt is used server-side; keep the cost at 12+ if latency allows.
- Enforce a minimum length (12+) and block common passwords.
- Add TOTP/WebAuthn for ISP staff and **mandatory** for admin.
- No password reset endpoint exists today; use an audited admin-assisted reset.
- Never log passwords or include them in crash reports.
- Limit attempts per account, not just per IP; add progressive delays.

### 9.3 Tokens

- Access token: ~15 minutes, memory-first.
- Refresh token: default one year, configurable, rotated on use, and stored in secure storage. Explicit logout/revocation invalidates the session; local app lock does not.
- Single-flight refresh; queue concurrent 401s.
- **Current bug:** the server revokes the old refresh token but returns only a new
  access token, so a second refresh fails. Until fixed, expect re-login after
  access expiry. Never overwrite the stored refresh token with null.
- On any refresh failure, wipe the session and route to sign-in with a neutral
  message.
- Logout calls the server, revokes refresh sessions, and clears local state even
  if the network call fails.
- Do not decode the JWT to make authorization decisions; use it only for display
  hints and route guards. The server decides.

### 9.4 Session and device management

- Add a “Signed-in devices” screen when the API exposes sessions.
- Allow “Sign out everywhere” (server already has `RevokeAllSessions`; no route
  yet).
- Show last login time/device in Settings.
- Require re-auth before changing phone, payout number, or password.

### 9.5 Admin and impersonation

- Admin is **not** part of the consumer mobile build unless explicitly required.
- If included: separate app flavor, biometric step-up, short session, no cached
  PII, and every `?as=role` action audited.
- Treat `?as=` as a privileged feature; never expose it through deep links.
- Admin super-access means one stolen token is platform-wide. MFA and IP/device
  restrictions are mandatory.

---

## 10. Authorization: IDOR and role confusion

- The app never sends `user_id` to prove identity; the server derives it from the
  token.
- Treat every object ID as potentially someone else’s. The server must check
  ownership/participant on every read and write.
- Client-side filtering is not authorization. Do not fetch “all jobs” and filter
  by provider in Flutter.
- On `403`/`404`, show a neutral “not available” state; do not reveal whether the
  object exists.
- Clear cached objects on account switch; never show the previous user’s job or
  chat while the new profile loads.
- Role comes from the server profile. Do not persist a role flag that survives a
  logout.
- The `both` role can act as customer/ISP/technician; show an explicit role
  switcher and re-check permissions after switching.

**API posture (good):** job, chat, proof, location, quote, and escrow queries
generally join on the authenticated participant. Keep contract tests for every
role × object combination; one missing `WHERE customer_id = $n` is a breach.

---

## 11. Payments and escrow

- **Server-confirmed amounts only.** Never calculate the final total in Flutter
  and send it as authoritative. The API currently accepts `amount` at initiation
  and validates it against the intent/milestones, but not against an accepted
  quote or package. Prefill from the agreed price, show a breakdown, and require
  server validation before release.
- Show provider/payee and amount on the confirmation sheet. No one-tap release.
- QR confirmation releases payment; make that explicit before the scan result is
  submitted.
- STK push: mask the phone, never store card data, poll for status, and handle
  timeout without double-charging.
- Use idempotency keys for initiate/release; disable the button while pending.
- Webhooks: verify HMAC/token, reject replays (event ID dedupe), and compare the
  amount to the intent. Current code does this; change the plain token comparison
  to constant-time.
- Receipts: mask the phone (`+254 7•• ••• 123`), never show full provider payloads.
- Refunds/partial releases need a server-side policy; do not invent one in the
  client.
- Fraud signals: multiple phones, mismatched payer, repeated failed releases,
  velocity. Report to the server; do not block silently.

---

## 12. Realtime, chat, and notifications

- SSE endpoints authenticate with the normal bearer token and check job
  participation before subscribing. Keep that check; never subscribe by topic
  name alone.
- Chat: 4,000-char cap, Cloudflare R2-only attachments, participant check on
  send/list/read/delete. Render as plain text.
- Rate-limit message sends client-side (e.g. 1/second) and server-side.
- Report/block flows must be available without leaving the thread.
- Notification payloads carry IDs, not PII. Deep links re-fetch and re-authorize.
- Do not trust a notification’s “amount” or “status”; fetch the object.
- If push is added: no OTP, ID, address, or message body in the payload; use a
  generic title and an ID.

---

## 13. Privacy and KDPA

- Collect only what the flow needs. Budget, description, and date stay optional.
- Location: request only on **Use my location** / **Near me**; explain why; stop
  sharing at job completion; show a persistent indicator while sharing.
- KYC: separate consent, restricted access, retention limit, deletion on rejection.
- Account deletion: explain the retention window and what is anonymised vs kept
  for financial/legal records.
- Data subject requests: provide a support path and an in-app reference number.
- Analytics: no PII, no free-text, no precise location; hash user IDs.
- Third parties: disclose Cloudflare R2, SMS, M-Pesa/Airtel, and analytics in the
  privacy policy.
- Do not enable ad IDs or cross-app tracking unless the product explicitly needs
  it.

---

## 14. Supply chain and release

- Commit `pubspec.lock`; review every new package’s permissions and maintenance.
- Run `dart pub outdated`, `flutter analyze`, and an OSV/dependency scan in CI.
- Avoid packages that request broad Android permissions or ship native binaries
  you cannot audit.
- No secrets in Dart, `--dart-define`, assets, or git. Only public config
  (`API_BASE_URL`, environment name) is shipped.
- Release builds: obfuscate, split debug info, sign, and disable debug logging.
- Protect CI secrets; require review for dependency and workflow changes.
- Produce an SBOM for each release.
- Keep Play Integrity / App Attest as a later layer, not a replacement for
  server-side authorization.

---

## 15. Monitoring and incident response

Log/alert on:

- repeated OTP failures, OTP requests per phone/IP, account lockouts
- refresh-token reuse and revoke-all events
- `403` spikes per user/IP (IDOR probing)
- invalid/expired pairing QR attempts
- payment amount mismatches, webhook signature failures, duplicate events
- upload rejections (type/size/host), KYC access
- certificate pin failures and unexpected host errors

Client-side:

- Report security events with a route name and a hashed user ID; no PII.
- A “Report a problem” flow that attaches a correlation ID, not a full log.
- Remote kill switch for payments/QR if an incident is active.
- Runbook: revoke sessions, rotate JWT/payment/pairing secrets, disable a provider,
  notify affected users, preserve audit logs.

---

## 16. API audit findings

Severity: **Critical** = exploitable platform compromise; **High** = account,
money, or KYC exposure; **Medium** = meaningful hardening; **Low** = defence in
depth.

| # | Sev | Finding | Evidence | Required action |
|---|---|---|---|---|
| S1 | **Critical** | Auth service falls back to a hard-coded dev JWT secret | `internal/services/auth/auth_service.go` (`ispilolite-dev-secret`) | Remove the fallback entirely; fail startup if `JWT_SECRET` is missing or < 32 bytes; add key ID/rotation |
| S2 | **Critical** | KYC documents are public Cloudflare R2 URLs; host allowlist is not privacy | `media_handler.go` `identity_document`; `identity_verification_handler.go`; `validation/media.go` | Private/authenticated delivery, short-lived admin URLs, folder ownership check, access audit, retention |
| S3 | **High** | No MFA for ISP/admin; admin token grants platform-wide access | `middleware/auth.go` admin super-access; `?as=` dispatcher | Mandatory TOTP/WebAuthn for admin, step-up for ISP; separate admin build; audit impersonation |
| S4 | **High** | Payment amount is client-supplied and not tied to an accepted quote/package | `payment_handler.go` initiate; `payment/service.go` | Prefill from server-side agreed price; validate amount server-side; reject underpayment |
| S5 | **High** | No user-facing session/device management | `RevokeAllSessions` exists, no route | Add sessions list + revoke-all; show last login |
| S6 | **Medium** | Rate limits are per IP, not per account | `middleware/ratelimit.go`; auth group 5/min | Add per-phone/username counters, progressive lockout, alerting |
| S7 | **Medium** | Account enumeration via register/login errors | `Register` conflicts; login “not registered” | Generic responses and timing; do not reveal existence |
| S8 | **Medium** | Webhook token compared with `!=` (not constant-time) | `payment/mpesa.go`, `payment/service.go` | `subtle.ConstantTimeCompare`; keep HMAC path |
| S9 | **Medium** | Upload submission accepts any allowlisted Cloudflare R2 URL, not proof of ownership | `validation/media.go` host-only check | Verify `public_id`/folder prefix and signature; re-encode; malware scan |
| S10 | **Medium** | EXIF/GPS may survive uploads | No strip guarantee in media flow | Strip client-side; set Cloudflare R2 `strip_metadata`; document retention |
| S11 | **Medium** | HSTS is set even when TLS may terminate elsewhere | `middleware/security.go` | Enforce HTTPS at the edge; redirect HTTP; only send HSTS over TLS |
| S12 | **Medium** | No certificate pinning | App design | Pin the API SPKI with backup/rotation, or document the accepted risk |
| S13 | **Low** | HS256 shared secret only; no `kid`/rotation | `middleware/auth.go` | Prefer Ed25519/RS256 with `kid`; rotate on a schedule |
| S14 | **Low** | CORS can be wildcard if misconfigured | `CORS_ALLOWED_ORIGINS` | Production check that rejects `*`; no credentials |
| S15 | **Low** | Public share pages need output escaping/CSP review | `profilelink`, `public_discovery` | Escape all user content; test CSP; no inline script |
| S16 | **Good** | SQL injection posture is sound | Parameterised queries; `ORDER BY` whitelist; typed DTOs; 1 MB JSON cap; unknown fields rejected | Keep tests; do not add string-built SQL |
| S17 | **Good** | Auth controls are solid | bcrypt, hashed OTP, hashed refresh tokens, revocation, account-active check, rate limits | Add MFA and per-account limits |
| S18 | **Good** | Object-level checks exist | Job/chat/proof/location/quote/escrow queries join participants | Add a role × object authorization test matrix |
| S19 | **Good** | Payment webhooks are replay-protected and amount-checked | `payment_webhook_events` unique key; amount comparison | Keep; add constant-time token compare |
| S20 | **Good** | Media uses magic-byte detection and size caps | `media_handler.go` | Add ownership verification and KYC privacy |

**Release gate:** S1 and S2 must be fixed before public launch. S3–S4 must be
fixed before handling real money or KYC at scale.

---

## 17. Flutter security blueprint

### 17.1 Implemented controls

| Control | Code | Status |
|---|---|---|
| Token storage | `core/security/secure_token_store.dart` | Implemented; Keychain/Keystore, auth keys only |
| HTTPS/base URL | `core/config/api_config.dart` | Implemented; release fails closed |
| Guarded HTTP | `core/network/safe_dio.dart` | Implemented; request IDs, idempotency, GET retry, redacted log |
| Auth rotation | `core/network/auth_interceptor.dart` | Implemented; API-host-only token, single-flight refresh |
| Refresh call | `core/network/auth_api.dart` | Implemented; handles missing rotated refresh token |
| Input checks | `core/security/input_validators.dart` | Implemented; E.164, OTP, money, UUID, LIKE escaping |
| URL allowlist | `core/security/url_allowlist.dart` | Implemented |
| Deep/pairing links | `core/security/deep_link_guard.dart` | Implemented; server re-authorization still required |
| Log redaction | `core/security/log_redactor.dart` | Implemented |
| Diagnostics queue | `core/diagnostics/diagnostic_queue.dart` | Implemented locally; no PII, raw bodies, or query strings |
| App lock | `core/security/app_lock.dart` | Implemented; local convenience gate |
| App-switcher cover | `core/security/privacy_shield.dart` | Implemented |
| Android `FLAG_SECURE` | `core/security/secure_screen.dart`, `MainActivity.kt` | Implemented; sensitive screens only |
| Certificate pinning | — | Planned; document pin rotation before enabling |
| Encrypted offline cache | — | Planned with the cache phase |
| iOS capture detection | — | Planned; app-switcher cover only for now |

R2 diagnostic delivery is **not wired**: the hosted API currently has no
confirmed R2 diagnostic-upload route. The app must not reuse its legacy
Cloudflare R2 media-signature routes or contain R2 credentials. Add delivery only
after an existing, server-authorized R2 path is identified.

```text
lib/
  core/
    config/api_config.dart
    network/
      auth_api.dart
      auth_interceptor.dart
      safe_dio.dart
    preferences/app_preferences.dart
    security/
      app_lock.dart
      deep_link_guard.dart
      input_validators.dart
      log_redactor.dart
      privacy_shield.dart
      secure_screen.dart
      secure_token_store.dart
      url_allowlist.dart
  app/
    app.dart
    app_lock_gate.dart
    app_providers.dart
    router.dart
```

### 17.2 Secure store

```dart
class SecureTokenStore {
  static const _accessKey = 'auth.access_token';
  static const _refreshKey = 'auth.refresh_token';
  static const _expiryKey = 'auth.access_expires_at';
  final FlutterSecureStorage _storage;

  Future<void> save(TokenPair tokens) async {
    await _storage.write(key: _accessKey, value: tokens.accessToken);
    if (tokens.refreshToken != null) {
      await _storage.write(key: _refreshKey, value: tokens.refreshToken);
    }
  }

  Future<void> clear() async {
    await _storage.delete(key: _accessKey);
    await _storage.delete(key: _refreshKey);
    await _storage.delete(key: _expiryKey);
  }
}
```

### 17.3 Auth interceptor

- Attach the access token only to the API host.
- Single-flight refresh.
- On refresh failure, clear the session and emit `SessionExpired` once; do not loop.
- Never log headers or bodies.
- Do not refresh for `/auth/login`, `/auth/register`, `/auth/verify-otp`,
  `/auth/refresh`.
- **U2 workaround:** the API revokes the old refresh token but returns no
  replacement. The client stores no refresh token after that rotation, so the
  next expiry forces a clean re-login. Fix the API before public launch.

### 17.4 Release URL guard

```dart
String resolveBaseUrl() {
  const raw = String.fromEnvironment('API_BASE_URL');
  final uri = Uri.parse(raw);
  if (kReleaseMode && uri.scheme != 'https') {
    throw StateError('Release builds require HTTPS');
  }
  return raw;
}
```

### 17.5 Screen protection

- Apply secure flags on: OTP, KYC, payment, release, receipt, dispute evidence.
- Blur the app switcher snapshot.
- Do not block screenshots on ordinary browsing; it annoys users and is not the
  threat model.

### 17.6 Deep-link guard

- Parse with `Uri.tryParse`; reject userinfo, fragments with scripts, unknown
  hosts, and non-UUID IDs.
- Re-authorize by fetching the object; never render from the link payload alone.
- For pairing, submit the signed payload to the server and render the server’s
  response.

---

## 18. Security test plan

### Static and dependency

- [ ] `flutter analyze` clean; no `print` in release paths.
- [ ] `dart pub outdated`; OSV scan; no abandoned packages.
- [ ] Secret scan (gitleaks/trufflehog) on every commit.
- [ ] Android manifest review: no unnecessary permissions; `allowBackup=false`.
- [ ] iOS entitlements review: no arbitrary loads; Keychain groups minimal.

### Dynamic

- [ ] TLS: reject self-signed, expired, wrong-host, and pinned-mismatch certs.
- [ ] Certificate pinning bypass test on a rooted device (document result).
- [ ] Token storage: no tokens in logs, backups, screenshots, or crash reports.
- [ ] Session: kill app, rotate network, expire access, refresh once, fail closed.
- [ ] IDOR matrix: customer/ISP/technician/admin × job/quote/chat/proof/escrow.
- [ ] SQLi payloads on every string, sort, ID, and search field (§5.5).
- [ ] XSS/HTML payloads in chat, review, description, and public profile.
- [ ] Upload: wrong MIME, oversized, polyglot, EXIF GPS, malicious URL host.
- [ ] KYC: cannot access another user's document; URLs expire; no cache.
- [ ] Payment: tamper amount, duplicate tap, replay webhook, release before
  completion, release as non-payer.
- [ ] Pairing: expired, reused, wrong job, wrong technician, tampered amount.
- [ ] OTP: brute force, resend abuse, enumeration, SIM-swap messaging.
- [ ] Deep links: unknown host, malformed UUID, `javascript:`, `file://`.
- [ ] Offline: no sensitive data left in plaintext cache.

### Manual abuse cases

- Provider asks customer to pay outside the app.
- “Support” asks for the OTP.
- Customer uploads someone else’s ID.
- Technician submits a photo of a different installation.
- Attacker changes the `job_id` in a request.
- User switches accounts on a shared phone.

---

## 19. Security acceptance checklist

- [ ] Release build refuses non-HTTPS API URLs.
- [ ] No secret or private key exists in the app bundle.
- [ ] Refresh token only in secure storage; access token memory-first.
- [ ] Single-flight refresh; session expiry clears all state.
- [ ] Logout revokes server sessions and clears local data.
- [ ] All user input is length/type/enum validated before send.
- [ ] All local SQL uses bound parameters; no string interpolation.
- [ ] All ORDER BY/sort values are whitelisted.
- [ ] All outbound URLs pass the allowlist.
- [ ] Chat/reviews render as plain text; WebView is locked down.
- [ ] Uploads are type/size checked; EXIF stripped; KYC private.
- [ ] KYC and payment screens are screenshot-protected and excluded from cache.
- [ ] Payments show server-confirmed amount/payee; release is explicit.
- [ ] Pairing QR is server-verified; never auto-confirms.
- [ ] Deep links validate host, scheme, and IDs; no direct object trust.
- [ ] No PII/tokens/OTP in logs, analytics, or notifications.
- [ ] IDOR tests cover every role and object.
- [ ] Dependency and secret scans are clean.
- [ ] Incident runbook and session-revoke path exist.

---

## 20. What not to do

- Do not “sanitise” SQL by escaping quotes; use parameters.
- Do not build `ORDER BY`, table names, or `IN` lists from user strings.
- Do not store tokens in `shared_preferences`, Hive, or a plain file.
- Do not disable certificate validation to make a proxy work.
- Do not put the Cloudflare R2 API secret or any server key in Flutter.
- Do not log request/response bodies in release.
- Do not cache KYC images or payment receipts.
- Do not trust an amount, role, status, or user ID from the client.
- Do not auto-confirm a QR scan or auto-release money without a confirmation.
- Do not show whether an account/phone exists.
- Do not ship admin impersonation in the consumer build.
- Do not treat obfuscation or root detection as a security boundary.
