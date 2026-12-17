# Ispilo Authentication & Security Architecture (AUTH.md)

This document specifies the end-to-end authentication system, credential models, token lifecycles, and security practices implemented in **Ispilo** across the hosted Go backend (`/api/v1`) and the Flutter mobile client (`ispiloliteapp`).

---

## 1. Architectural Overview

Ispilo implements a **stateless, token-based authentication architecture** backed by JSON Web Tokens (JWT) and E.164 telecommunications standards.

```mermaid
flowchart TD
    Client["Flutter Client (ispiloliteapp)"]
    Gateway["API Gateway / Middleware (/api/v1)"]
    AuthHandler["Auth Handler (/api/v1/auth/*)"]
    UserDB[(PostgreSQL Users)]
    RedisCache[(Redis Rate Limits & OTP Store)]
    SMSProvider["SMS Gateway (Talksasa / Telco APIs)"]

    Client -->|HTTPS Bearer JWT| Gateway
    Client -->|Unauthenticated Requests| AuthHandler
    AuthHandler --> UserDB
    AuthHandler --> RedisCache
    AuthHandler -->|Dispatch 6-Digit Code| SMSProvider
    SMSProvider -->|SMS Message| Client
```

### Core Security Guiding Principles
1. **Mandatory Authentication Upfront**: Almost all marketplace APIs require a valid Bearer token (`/my/profile`, `/my/jobs`, `/quotations`, `/matches`, etc.). The client enforces an authentication gate upfront so users receive an access token upon entry.
2. **Password Login for Every Role**: Customers, technicians, and ISPs sign in with a phone number or username plus password.
3. **OTP for Verification and Recovery**: SMS codes verify a new phone number and authorize password recovery; they are not used for routine sign-in.
4. **Strict E.164 Phone Formatting**: All mobile numbers are strictly validated against Kenyan mobile numbering ranges (`+254 7XX XXX XXX` or `+254 1XX XXX XXX`).
5. **Detailed Terminal Error Diagnostics, Calm Screen Feedback**:
   - Technical error details (HTTP method, URL, headers, request payload, response status, response payload, DioException traces) are dumped to the developer console/terminal.
   - On-screen error notices remain calm, friendly, and non-technical.

---

## 2. The 5 Consolidated Auth Screens

To eliminate fragmented sign-in flows and provide an intuitive user journey, Ispilo consolidates all authentication into exactly **5 streamlined screens**:

```mermaid
flowchart LR
    Login["1. LoginScreen (/sign-in)"]
    Register["2. RegisterScreen (/register)"]
    Forgot["3. ForgotPasswordScreen (/forgot-password)"]
    OTP["4. OtpVerificationScreen (/sign-in/verify)"]
    Reset["5. ResetPasswordScreen (/reset-password)"]
    Home["App Workspace (/ or /technician)"]

    Login -->|Phone or Username + Password| Home
    Login -->|Need Account| Register
    Login -->|Forgot Password| Forgot

    Register -->|Submit Details| OTP

    Forgot -->|Enter Phone / Username| Reset

    OTP -->|Verify 6 Digits| Home
    Reset -->|Verify Code & Set Password| Home
```

### 1. Unified Login Screen (`/sign-in`)
- **Route**: `/sign-in`
- **Entry**: Reached from the **Sign In** link on `/register` or a protected-action prompt. A signed-out app launch opens `/register`, never `/sign-in` directly.
- **One form**: phone number or username, with password underneath. No role-selection tabs; the authenticated account opens its own workspace (`/`, `/technician`, or `/isp`).
- **Footer Links**: Direct links to "Create Account" (`/register`) and "Trouble signing in? Reset Password" (`/forgot-password`).

### 2. Unified Registration Screen (`/register`)
- **Route**: `/register`
- **Role Tabs**:
  - **Customer**: Full Name, Mobile Phone (+254...), optional Email/Username, and Password.
  - **Technician**: Full Name, Mobile Phone, Username, Password, County, and Town / service area.
  - **ISP Provider**: Company Legal Name, Official Phone, Official Email, Organization Username, Password (min 8 chars), County, and Town / service area.
- Submitting the form calls `POST /auth/register` with role metadata and navigates seamlessly to `/sign-in/verify` with `PendingOtp`.
- First-time entry, logged-out entry, and cache-cleared entry open `/register` with no back stack; **Sign In** is an explicit link there. Restored sessions skip all authentication pages and open the matching workspace. A saved phone/access-token session is never interrupted by app restarts or app lock.
- **Settings → Clear cache** removes temporary cache and images, then confirms and signs out of this phone. **Settings → Log out** is a separate confirmed action beneath Clear cache. Both return to `/register` with no back stack, with **Sign In** available there.
- App lock is opt-in in Settings. It covers app startup and returns after five minutes away; device PIN/biometrics unlock the existing session rather than creating a new session. Server revocation and expired refresh credentials still require authentication.

### 3. Forgot Password Screen (`/forgot-password`)
- **Route**: `/forgot-password`
- **Purpose**: For Technicians and ISP Providers to recover access.
- Enter registered phone number (+254...) or username.
- Calls `POST /auth/forgot-password`.
- On success, dispatches a 6-digit SMS code and navigates to `/reset-password`.

### 4. OTP Verification Screen (`/sign-in/verify`)
- **Route**: `/sign-in/verify`
- **Purpose**: Verify 6-digit SMS codes for new-account phone verification and account recovery.
- Displays masked recipient phone (e.g. `+254 712 ••• 78`).
- 6-digit monospaced code field with auto-submission upon entering the 6th digit.
- Expiration countdown timer (10 minutes) and resend options.
- Verifying exchanges code for `access_token` and `refresh_token`, applies role switching if needed, and routes to `/` or `/technician`.

### 5. Reset Password Screen (`/reset-password`)
- **Route**: `/reset-password`
- **Purpose**: Enter 6-digit SMS code + new password (minimum 8 characters) + confirm password.
- Calls `POST /auth/reset-password`.
- Verifies code, updates password hash in database, revokes prior sessions, returns fresh authentication tokens, and directly signs the user in.

---

## 3. Terminal Logging vs. On-Screen Error Handling

The application separates diagnostic logging from user-facing presentations:

### Terminal Console Output (`SafeDio` & `_DetailedTerminalLogInterceptor`)
Whenever any API call fails (especially authentication), `SafeDio` outputs a comprehensive, unredacted diagnostic block in the terminal:

```text
=== [API AUTH ERROR] ===
Target: POST https://lite.ispilo.co.ke/api/v1/auth/login
Status Code: 404 Not Found
Request Headers: {Accept: application/json, Content-Type: application/json, X-Request-Id: ...}
Request Data: {"phone": "+254712345678"}
Response Status: 404 Not Found
Response Headers: {...}
Response Body: {"success": false, "data": null, "message": "phone not registered"}
Dio Error: The request returned an invalid status code of 404.
=====================================================
```

### On-Screen User Interface (`_InlineNotice`)
The mobile screen displays friendly, non-technical notices:
- **Rate Limit (429)**: *"Too many attempts. Please try again in 30 seconds."*
- **Unregistered Phone (404)**: *"Account not found. Please check your details or create an account."*
- **Invalid Credentials (401)**: *"Those details didn’t match. Check them and try again."*
- **Offline / Network**: *"Can’t connect to server right now. Check your internet connection."*

---

## 4. Auth API Endpoints Matrix

| Endpoint | Method | Role Guard | Request Body | Response Payload |
| :--- | :--- | :--- | :--- | :--- |
| `/api/v1/auth/register` | `POST` | Public | `name`, `phone`, `password`, `role?`, `email?`, `username?`, `locale?` | `{"user_id": "...", "expires_in": 600}` |
| `/api/v1/auth/login` | `POST` | Public | (`phone` OR `username`) + `password` | `{"access_token": "...", "refresh_token": "...", "user": {...}}` |
| `/api/v1/auth/verify-otp` | `POST` | Public | `user_id`, `otp` (6 digits) | `{"access_token": "...", "refresh_token": "...", "expires_in": 900, "user": {...}}` |
| `/api/v1/auth/forgot-password` | `POST` | Public | `phone` OR `username` | `{"user_id": "...", "phone": "...", "expires_in": 600}` |
| `/api/v1/auth/reset-password` | `POST` | Public | `user_id` / `phone`, `otp`, `new_password` | `{"access_token": "...", "refresh_token": "...", "expires_in": 900, "user": {...}}` |
| `/api/v1/auth/refresh` | `POST` | Public | `refresh_token` | `{"access_token": "...", "refresh_token": "...", "expires_in": 900}` |
| `/api/v1/auth/logout` | `POST` | Authenticated | Empty | `{"success": true, "message": "logged out"}` |
| `/api/v1/my/account-type` | `PATCH` | Authenticated | `account_type` (`customer`, `technician`, `isp`) | `{"token": "...", "account_type": "..."}` |

---

## 5. Token Storage, Expiration & Automatic Refresh

```mermaid
flowchart LR
    Request["Outgoing API Call"] --> Interceptor["SafeDio AuthInterceptor"]
    Interceptor -->|Has valid token| AddHeader["Set Authorization: Bearer <token>"]
    AddHeader --> Send["Execute HTTP Request"]
    Send -->|401 Unauthorized| Refresh["Single-flight POST /auth/refresh"]
    Refresh -->|Success| Save["Save new token & Retry original call"]
    Refresh -->|Failed / Expired| Logout["Clear Secure Storage & Go to /register"]
```

### Token Lifecycle Specifications
| Token Type | Lifespan | Storage Mechanism | Transmission Header |
| :--- | :--- | :--- | :--- |
| **Access Token** | 15 Minutes | `FlutterSecureStorage` (Encrypted) | `Authorization: Bearer <access_token>` |
| **Refresh Token** | 1 Year, rotated on use | `FlutterSecureStorage` (Encrypted) | Body payload on `POST /auth/refresh` |

### Single-Flight Refresh Mutex
In `lib/core/network/auth_interceptor.dart`, if multiple simultaneous API calls receive a `401 Unauthorized`, `AuthInterceptor` ensures **only a single refresh request** is transmitted to the backend. All waiting requests are queued and replayed automatically once the new access token is obtained.
