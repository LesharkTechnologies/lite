# UI / UX implementation pass

## Design reference

`sample/login.jpg`: rounded white surface, left-aligned brand/heading, green
accent, a small dimensional illustration, spacious fields, one clear green
action. Adapted to connectivity rather than copying the food brand. No Google
button: the Go API does not provide Google authentication.

`sample/homescreensamplee.jpg`: a clear hero, short task categories, small
previews, and bottom navigation. Adapted without promotional clutter.

## Implemented

- Single login form for all roles; authenticated role selects the workspace.
- First-time, logged-out, and cache-cleared launches go to registration with no
  back stack; **Sign In** is an explicit link there. Restored phone/token
  sessions go straight to the appropriate workspace across restarts. App lock
  masks the first frame when enabled and never clears the session.
- Settings separates **Clear cache** from **Log out**. Both require
  confirmation and end the saved session, returning to registration with no
  back stack. App lock never ends the session by itself. The unconfirmed
  duplicate profile sign-out action has been removed.
- Provider registration includes county and town alongside credentials. Those
  fields are sent through `/auth/register` and persisted in the user record and
  role-specific records rather than discarded by the API.
- Billing-system discovery is reachable from customer Home / Find help and the
  ISP overview. Directory search/paging, detail, prices, and reviews are wired
  to `/billing-systems`. The directory is not a personal invoice or payment
  screen; portal/support links can be copied. Prices include setup and
  transaction fees when published. Unpublished amounts are not shown as free.
- Customer: Home / Find help / Requests / Account. No provider job feed or
  placeholder inbox on the customer landing page. Messages remain attached to
  the actual request.
- Separate ISP workspace: overview, own customer work, quotations, account.
  Uses `/my/isp-jobs`, not customer or technician list endpoints.
- Technician workspace remains dedicated to available work, assigned work,
  earnings, and technician profile. Profile-completion notice is not repeated
  across all work tabs.
- Router guards prevent ISP and technician workspace cross-access. Go API
  authorization is still authoritative.
- ISP and technician discovery are separate pages with category-specific
  search. Search filters the currently loaded API results (up to 100 cards),
  not an unlimited server-side full-text index.
- Shared soft surfaces, field styling, buttons, sheet radii, navigation styling,
  and platform page transitions establish consistent restrained depth.
- Request wizard bottom bar now hugs its button rather than occupying the
  whole screen; request header actions wrap on small displays.
- Selecting broadcast from a technician-targeted request no longer silently
  sends a direct request. Internet-installation requests use the internet
  request type, and request lists are invalidated after successful submission.
- Installation proof no longer submits a fabricated URL or prechecks completed
  work. Real photos are picked and uploaded to `/media/upload` before proof is
  submitted. Media storage must be configured on the Go deployment.

## Remaining / not represented as complete

- ISP package editing, serviceability configuration, company-team management,
  and technician assignment have backend routes but no full Flutter management
  UI yet. They are not shown as working buttons in the new ISP overview.
- Search pagination beyond the API card limit is not implemented.
- Customer job-detail hydration still loads the customer's job list because
  `/my/jobs/:id` returns applications rather than a complete job object.
- Quote acceptance does not itself assign a provider or take payment; UI copy
  explicitly separates these actions.
- Push notification delivery, production payments, media credentials, and
  device PIN/biometric behavior need deployment/device testing. Widget tests
  do not establish that those external integrations work live.
- The older mixed-role home implementation and tabbed sign-in implementation
  remain in source for now but are not the active router destinations. Do not
  add new navigation to those legacy surfaces.

## Validation

Run `flutter analyze --no-pub` and `flutter test --no-pub`. Regression tests cover
the single-form login, request role gate, and bottom-action layout. Visual
comparison on an Android/iOS device is still required; source tests do not
prove pixel-for-pixel matching to the sample.
