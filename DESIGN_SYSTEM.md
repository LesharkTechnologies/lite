# Ispilo Lite — Design System

Version 1.0 · 2026-11-19 · Status: **design approved for build**
Scope: Flutter mobile app for the Ispilo Lite internet marketplace (ISPs, technicians, packages, installations).

> This is a **marketplace for internet service**, not food delivery. We borrow layout patterns
> from the reference screens, never their brands, logos, photos, copy, or food-specific flows.
> The core loop is: **Discover a provider → request installation → compare quotes → track the job → verify handover.**

Companion files:
- [`design/tokens.json`](./design/tokens.json) — canonical tokens (light/dark values, type, spacing, radius, elevation, motion).
- [`ARCHITECTURE.md`](./ARCHITECTURE.md) — app structure and endpoint mapping.
- `app designinspos/` — layout and depth references only; do not reuse their logos,
  photography, food copy, or brand-specific elements.

---

## 1. Direction

**Personality:** confident, local, practical, trustworthy.
**Visual story:** deep green = action and reliability; warm yellow = attention and value; calm neutrals = the content.
**Surface strategy:** light is the launch default (warm near-white with a green tint). Dark is a first-class theme from day one, not an afterthought.

**Brand line:** *One platform. Better connectivity.*

### Non-negotiables
1. One primary (green) per screen for the main action.
2. Yellow only for attention, never for large surfaces or body text.
3. Every color carries a label or icon. No color-only meaning (verified, availability, status).
4. Components ask for a **role** (`primary`, `surface`, `textMuted`), never a hex value.
5. Body text ≥ 4.5:1 contrast in both themes.
6. No pure `#000000` or `#FFFFFF` for large surfaces. Light mode uses a warm near-white surface on the tinted canvas.

---

## 2. What to borrow from the references

| Reference | Pattern worth taking | How Ispilo Lite uses it |
|---|---|---|
| ShopMate (green grocery, light) | Service-area bar at top, category tile grid, rating + time on cards, floating pill nav | **Service area** bar, **service tiles** (Fibre, Fixed Wireless, Hotspot, Installation, Repairs, Business), ISP cards with rating + **response time**, floating pill nav on Home |
| BiteBox login | Short hero copy, icon-led fields, strong primary button, divider + social fallback | Phone-first login: brand hero, `+254` field, primary **Continue**, "I'm an ISP / technician" secondary path |
| KFC app (light) | Promo carousel with dots, circular category row, badge tags (Popular / Save), price + add on card, bottom nav | Promo carousel for offers, **package badges** (Popular / Best value), price + "Get quote" on package cards |
| Dark food app | Warm accent on dark, chips row, promo banner, product customization (chips + toggles), sticky action with price | Dark theme, **package customization** (speed, billing cycle, add-ons), sticky **"Request installation · KES …"** |
| Green grocery set | Featured cards, nearby vendor cards, stepper cart with promo + total, pay button | **Request summary sheet** (not a cart), totals + "Send request" |
| Purple shoe shop | Filter tabs, color/size chips, sticky add-to-cart | **Filter chips** (county, budget, speed, rating), package variant chips, sticky CTA |
| Dark restaurant site | Editorial spacing, large type, dark surface layering | ISP/technician profile heroes, section rhythm, dark card stack |

### Do not copy
- Brand names, logos, mascots, product photography, or exact copy.
- Orange as the primary accent — our actions are green; yellow is the highlight.
- Food language ("delivery", "menu", "cart", "order"). Use "service area", "packages", "request", "quotation", "job".
- Pure black backgrounds or heavy drop shadows.

---

## 3. Color system

### 3.1 Roles — light

| Role | Hex | Use |
|---|---|---|
| `primary` | `#4A7C0F` | Primary buttons, active tab, selected chip, links |
| `onPrimary` | `#FFFFFF` | Text/icon on primary |
| `primaryContainer` | `#E6F2D9` | Tonal buttons, selected nav pill, icon circles |
| `onPrimaryContainer` | `#33540A` | Text/icon on primary container |
| `secondary` | `#F4B41A` | Rating stars, promo labels, price highlights |
| `onSecondary` | `#1F1B0A` | Text/icon on yellow (must be dark) |
| `secondaryContainer` | `#FFF3D1` | Promo badge background, highlight chip |
| `onSecondaryContainer` | `#6B4E00` | Text on promo background |
| `background` | `#F7FAF4` | App canvas |
| `onBackground` | `#14200F` | Body text on canvas |
| `surface` | `#FCFEFA` | Cards, sheets, inputs on canvas |
| `onSurface` | `#14200F` | Text on cards |
| `surfaceVariant` | `#EEF3E9` | Inputs, unselected chips, nested panels |
| `onSurfaceVariant` | `#5C6B55` | Muted/secondary text, icons |
| `surfaceContainerLow` | `#FBFDF9` | Subtle raised areas |
| `surfaceContainer` | `#F3F7EF` | Section backgrounds |
| `surfaceContainerHigh` | `#EDF2E8` | Pressed/selected neutral surfaces |
| `outline` | `#C9D4C0` | Visible borders on inputs |
| `outlineVariant` | `#DDE6D5` | Dividers, hairline card borders |
| `inverseSurface` | `#1E2A1A` | Snackbars, tooltips |
| `onInverseSurface` | `#EAF1E4` | Text on inverse |
| `inversePrimary` | `#9ACD5A` | Primary accent on inverse |
| `shadow` | `#0B1408` | Shadows |
| `scrim` | `#0B1408` | Modal scrim |

### 3.2 Roles — dark

| Role | Hex | Use |
|---|---|---|
| `primary` | `#9ACD5A` | Primary buttons, active tab, selected chip |
| `onPrimary` | `#0B1408` | Dark text on bright green |
| `primaryContainer` | `#22360F` | Tonal buttons, selected nav pill, icon circles |
| `onPrimaryContainer` | `#CBE8A6` | Text/icon on primary container |
| `secondary` | `#D9B85C` | Stars, promo labels, price highlights |
| `onSecondary` | `#241D07` | Dark text on softened yellow |
| `secondaryContainer` | `#3A2F10` | Promo badge background |
| `onSecondaryContainer` | `#F3DCA0` | Text on promo background |
| `background` | `#0E1410` | App canvas (dark green-gray, not black) |
| `onBackground` | `#EAF1E4` | Off-white body text |
| `surface` | `#161F18` | Cards, sheets — one step lighter |
| `onSurface` | `#EAF1E4` | Text on cards |
| `surfaceVariant` | `#1F2A21` | Inputs, unselected chips, nested panels |
| `onSurfaceVariant` | `#A6B3A0` | Muted/secondary text, icons |
| `surfaceContainerLow` | `#131A15` | Recessed areas |
| `surfaceContainer` | `#18221A` | Section backgrounds |
| `surfaceContainerHigh` | `#1F2A21` | Pressed/selected neutral surfaces |
| `outline` | `#3C4A3B` | Visible borders on inputs |
| `outlineVariant` | `#2C3A2D` | Dividers, hairline card borders |
| `inverseSurface` | `#EAF1E4` | Snackbars, tooltips |
| `onInverseSurface` | `#14200F` | Text on inverse |
| `inversePrimary` | `#4A7C0F` | Primary accent on inverse |
| `shadow` | `#000000` | Shadows (use sparingly) |
| `scrim` | `#000000` | Modal scrim |

### 3.3 Status roles

| Role | Light | Dark | Meaning |
|---|---|---|---|
| `success` / `onSuccess` | `#177A4C` / `#FFFFFF` | `#5FD08A` / `#06210F` | Verified, completed, paid, available |
| `successContainer` / `onSuccessContainer` | `#D7F0E1` / `#0B3A24` | `#12351F` / `#B8F0CD` | Verified badge background |
| `warning` / `onWarning` | `#8A5A00` / `#FFFFFF` | `#E8B84B` / `#2A1F00` | Expiring quote, waiting on customer |
| `warningContainer` / `onWarningContainer` | `#FFF0CC` / `#4A3000` | `#3A2C08` / `#F6E1A8` | Warning banners |
| `info` / `onInfo` | `#1F6FB2` / `#FFFFFF` | `#6BB6F2` / `#06233A` | In progress, scheduled, tips |
| `infoContainer` / `onInfoContainer` | `#DCEDFB` / `#0B3356` | `#12314A` / `#BBDEF7` | Info banners |
| `error` / `onError` | `#B3261E` / `#FFFFFF` | `#F2857C` / `#2A0603` | Errors, destructive actions |
| `errorContainer` / `onErrorContainer` | `#FCE4E2` / `#5F1712` | `#3D1512` / `#F8C9C4` | Error fields/banners |
| `objective` / `onObjective` | `#2F6F6B` / `#FFFFFF` | `#7CC7C0` / `#06201E` | Charts/data-viz only — never actions |

> `tertiary` in Flutter's `ColorScheme` maps to `objective`. It is reserved for charts and
> must not become a third brand accent.

### 3.4 Contrast audit (measured)

All text pairs below meet WCAG AA (≥ 4.5:1) except where marked "large".

| Pair | Ratio | Result |
|---|---|---|
| `onPrimary` / `primary` (light) | 5.02:1 | PASS |
| `onSecondary` / `secondary` (light) | 9.34:1 | PASS |
| `text` / `background` (light) | 16.03:1 | PASS |
| `textMuted` / `background` (light) | 5.40:1 | PASS |
| `textMuted` / `surface` (light) | 5.61:1 | PASS |
| `onSuccess` / `success` (light) | 5.35:1 | PASS |
| `onError` / `error` (light) | 6.54:1 | PASS |
| `onInfo` / `info` (light) | 5.28:1 | PASS |
| `primary` text on `background` (light) | 4.77:1 | PASS |
| `onPrimary` / `primary` (dark) | 10.07:1 | PASS |
| `text` / `background` (dark) | 16.16:1 | PASS |
| `textMuted` / `background` (dark) | 8.50:1 | PASS |
| `textMuted` / `surface` (dark) | 7.70:1 | PASS |
| `onSecondary` / `secondary` (dark) | 8.74:1 | PASS |
| `onSuccess` / `success` (dark) | 8.83:1 | PASS |
| `onError` / `error` (dark) | 7.48:1 | PASS |
| `onPrimaryContainer` / `primaryContainer` (light) | 7.49:1 | PASS |
| `onPrimaryContainer` / `primaryContainer` (dark) | 9.75:1 | PASS |
| `onSecondaryContainer` / `secondaryContainer` (light) | 7.00:1 | PASS |
| `onSecondaryContainer` / `secondaryContainer` (dark) | 9.76:1 | PASS |

Rule for the designer: **never put white text on yellow**. Use `onSecondary` (near-black).

### 3.5 Color usage rules

| Intent | Role | Example |
|---|---|---|
| Main action | `primary` | "Request installation", "Send request", "Continue" |
| Secondary action | `primaryContainer` + `onPrimaryContainer` | "Save", "Compare" |
| Attention / value | `secondary` + `onSecondary` | Rating stars, "Popular", "Save 15%", price emphasis |
| Verified | `success` + icon + "Verified" | Badge on ISP/technician cards |
| Availability | `success` dot **and** label | "Available today" |
| In progress | `info` + icon | "In progress", "Scheduled" |
| Waiting/expiring | `warning` + icon | "Quote expires in 6h" |
| Destructive | `error` | "Cancel request", "Delete account" |
| Everything else | neutrals | Layout, body copy, dividers |

**Density rule:** at most one filled `primary` element and one `secondary` highlight per viewport.
If two loud elements compete, remove one.

### 3.6 Theme switching — light, dark, system

One set of role names, two value maps. **Switching themes changes values, never layout.**

| Mode | Behavior |
|---|---|
| `system` (default) | Follows the OS; updates live when the user changes device theme |
| `light` | Always uses `color.light` |
| `dark` | Always uses `color.dark` |

Rules:
- Widgets read **only** `Theme.of(context).colorScheme` and theme extensions. Never
  `isDark ? colorA : colorB` inside a component, and never a raw hex.
- Persist the choice in local preferences (`themeMode`) and restore it **before the first
  frame** so there is no light flash on launch.
- The preference lives in Profile → Preferences → Theme (System / Light / Dark).
- Status bar icons, navigation bar, system UI overlays, and map tiles adapt per theme.
- Elevation changes with the theme (`elevation.light` vs `elevation.dark`); layout,
  spacing, and sizes do not.
- Logos and partner images: supply a dark-safe variant or place them on a neutral
  `surfaceVariant` tile. Never invert brand logos automatically.
- Charts and maps use the same status roles in both themes; no separate palettes.
- QA every screen in **both themes**, not just the home screen.

Implementation sketch:

```dart
MaterialApp(
  theme: AppTheme.light,      // built from tokens.color.light
  darkTheme: AppTheme.dark,   // built from tokens.color.dark
  themeMode: ref.watch(themeModeProvider), // system | light | dark
)
```

---

## 4. Typography

**Family:** Plus Jakarta Sans (fallback: Inter, system sans).
**Why:** friendly geometry, strong Kenyan-market legibility, good numerals for prices.
**Weights:** 400 regular, 500 medium, 600 semibold, 700 bold, 800 extrabold.
**Numbers:** tabular figures for prices and totals.

| Token | Size / line | Weight | Use |
|---|---|---|---|
| `displayLarge` | 32 / 40 | 800 | Onboarding headline, hero |
| `displayMedium` | 28 / 36 | 800 | Home greeting, section hero |
| `headlineLarge` | 24 / 32 | 700 | Screen titles, ISP name (detail) |
| `headlineMedium` | 22 / 30 | 700 | Section titles |
| `headlineSmall` | 20 / 28 | 700 | Sheet titles, card group titles |
| `titleLarge` | 18 / 26 | 600 | Card titles, list headers |
| `titleMedium` | 16 / 24 | 600 | Provider name, package name |
| `titleSmall` | 15 / 22 | 600 | Compact card titles |
| `bodyLarge` | 16 / 24 | 400 | Primary reading text |
| `bodyMedium` | 14 / 22 | 400 | Default body |
| `bodySmall` | 13 / 20 | 400 | Helper text, metadata |
| `labelLarge` | 14 / 20 | 600 | Buttons, tabs |
| `labelMedium` | 12 / 16 | 600 | Chips, badges |
| `labelSmall` | 12 / 16 | 500 | Captions — **never below 12** |
| `priceLarge` | 24 / 30 | 800 | Package price, total |
| `priceMedium` | 20 / 26 | 800 | Card price |
| `priceSmall` | 16 / 22 | 700 | Inline price |

Rules:
- Minimum readable size 12; body ≥ 14.
- Headings get tight letter-spacing (`-0.2` to `-0.5`), all-caps labels `+0.6`.
- Max body line length ~68 characters on tablets; not applicable on phones.
- Never center long paragraphs.

### 4.1 In-app text size — Small / Normal / Big

Users can change the app's reading size without changing the theme or layout structure.
Applied as a **global text multiplier** on top of the OS text scale; type tokens stay
unchanged.

| Preset | Multiplier | Use |
|---|---|---|
| Small | `0.92` | Dense lists, users who prefer compact text |
| Normal (default) | `1.00` | Standard |
| Big | `1.15` | Low-vision users, larger phones |

- Effective scale = `systemTextScale × preset`, clamped to `0.80–1.50`. Never go below 12px.
- Persist in local preferences and apply at the app root, before the first frame.
- UI: **Profile → Preferences → Text size** with a segmented control
  **Small · Normal · Big** and a live preview:
  > "Fibre installation · KES 2,500" + a two-line body sample.
- Icons and touch targets keep their size; text-only containers grow vertically.
- Layout rules under scaling:
  - Cards grow in height; never clip titles or meta lines.
  - Chips wrap to a second row instead of shrinking text.
  - Bottom bars and sticky CTAs expand for the safe area; labels stay on one line or wrap.
  - Navigation labels may hide at Big size, but icons keep semantic labels.
  - No fixed-height text boxes; use `minHeight`, not `height`.
  - Tables and steppers scroll horizontally rather than compress.
- QA matrix: 3 sizes × 2 themes × 2 languages = 12 checks per key screen.

Implementation sketch:

```dart
// app root
final preset = ref.watch(textScaleProvider); // 0.92 | 1.00 | 1.15
final system = MediaQuery.textScalerOf(context).scale(1.0);
final scale = (system * preset).clamp(0.80, 1.50).toDouble();
return MediaQuery(
  data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
  child: child,
);
```

---

## 5. Spacing, shape, elevation

### Spacing (8px grid, 4px half-step)

| Token | px |
|---|---|
| `space.0` | 0 |
| `space.1` | 4 |
| `space.2` | 8 |
| `space.3` | 12 |
| `space.4` | 16 |
| `space.5` | 20 |
| `space.6` | 24 |
| `space.8` | 32 |
| `space.10` | 40 |
| `space.12` | 48 |
| `space.16` | 64 |

Screen padding `16` (tablet `24`). Card padding `14–16`. Section gap `24`. List gap `12`. Grid gap `12`.

### Radius

| Token | px | Use |
|---|---|---|
| `radius.xs` | 8 | Small badges, tags |
| `radius.sm` | 12 | Images, thumbnails |
| `radius.md` | 16 | Cards, dialogs |
| `radius.lg` | 20 | Promo banners, hero cards |
| `radius.xl` | 24 | Bottom sheets |
| `radius.input` | 14 | Text fields |
| `radius.pill` | 999 | Buttons, chips, nav pill, avatars |

### Elevation

| Token | Light | Dark |
|---|---|---|
| `elevation.card` | `0 1px 2px rgba(20,32,15,.04), 0 4px 16px rgba(20,32,15,.06)` | border `outlineVariant` + `0 4px 16px rgba(0,0,0,.30)` |
| `elevation.raised` | `0 2px 6px rgba(20,32,15,.06), 0 12px 32px rgba(20,32,15,.10)` | border `outline` + `0 8px 24px rgba(0,0,0,.40)` |
| `elevation.nav` | `0 8px 24px rgba(20,32,15,.12)` | `0 8px 24px rgba(0,0,0,.45)` |
| `glow.primary` | `0 8px 24px rgba(74,124,15,.25)` | none (use `primaryContainer` fill instead) |

Depth strategy: **light** = soft shadow; **dark** = surface step + hairline border, not heavy shadow.
Never stack more than two elevation levels in one viewport.

---

## 6. Components

### 6.1 Buttons

| Variant | Height | Fill | Text | Use |
|---|---|---|---|---|
| Primary | 52 | `primary` | `onPrimary` | One per screen: Request / Send / Continue |
| Secondary (tonal) | 48 | `primaryContainer` | `onPrimaryContainer` | Save, Compare, Filter apply |
| Outline | 48 | transparent, 1.5 border `outline` | `onSurface` | Cancel, secondary navigation |
| Text | 44 | transparent | `primary` | "See all", inline links |
| Destructive | 52 | `error` | `onError` | Delete, cancel job |
| Icon | 44×44 | transparent / `surfaceVariant` | `onSurface` | Back, share, save, filter |

Radius `pill`. Padding `0 20`. Gap 8 between icon and label. Disabled: 38% opacity (dark: `onSurface` 38% + `surfaceVariant`).
Loading: keep the label, replace the leading icon with a 16px spinner; width does not jump.
Focus: 2px `primary` ring at 2px offset (keyboard/TV).

**Sticky action bar**
- Container `surface`, top border `outlineVariant`, safe-area bottom, padding 16.
- Layout: total/price on the left (`priceSmall` + caption), CTA on the right; or full-width CTA with price inside: **"Request installation · KES 2,500"**.
- Always visible on package detail, request summary, quotation detail, job action screens.

### 6.2 Fields

- Height 52, radius 14, fill `surface` on canvas, border 1px `outline`.
- Focus: 1.5px `primary` border + 3px `primary` 12% outer ring.
- Leading icon 20 `onSurfaceVariant`; trailing action 20.
- Label above (12/600 `textMuted`); helper 12; error 12 `error` with icon.
- Phone: fixed `+254` prefix chip, digits grouped `712 345 678`; E.164 under the hood.
- OTP: 6 boxes 48×56, radius 12, auto-advance, paste support, expiry countdown;
  30s resend cooldown only when a resend endpoint exists.
- Search: 52, radius pill or 16, leading search, trailing filter; placeholder "Search ISPs, packages, technicians".

### 6.3 Navigation

**Top app bar:** 56, transparent on scroll, title `titleLarge`, back 44×44, actions 44×44.
Large-title variant (28/800) on Home and profile screens.

**Bottom nav:** 5 tabs, 64 + safe area.
- Customer: Home · Search · Requests · Saved · Profile
- ISP: Dashboard · Requests · Packages · Team · Profile
- Technician: Jobs · Schedule · Portfolio · Earnings · Profile
- Admin: Dashboard · Users · Moderation · Settings
Active: filled icon + `labelMedium` in `primary`, with a `primaryContainer` pill behind the icon (optional).
Inactive: `onSurfaceVariant`, icon + label. Badge: `secondary` dot with count, `onSecondary` text.

**Floating pill nav (optional, Home only):** 56h, radius pill, `surface`, `elevation.nav`, 16 margin,
safe-area aware; hides on scroll-down, returns on scroll-up or after 1.5s idle.

### 6.4 The reusable `EntityCard` — ISP · customer · technician

**One component, three adapters.** ISP, customer, and technician cards use the same widget,
the same anatomy, the same spacing, and the same color roles. Only the data differs.

Anatomy (identical for all three):

```
┌──────────────────────────────────────────────────────┐
│ [avatar/logo]  Title  [✓ Verified]         [trailing]│
│                ★ 4.5 (120) · 2.1 km · ~15 min          │
│                From KES 2,500/mo · 15 min response     │
│                [Fibre] [20 Mbps] [+2]                  │
│                ● Available today            [action]  │
└──────────────────────────────────────────────────────┘
```

**Slot mapping**

| Slot | ISP | Technician | Customer |
|---|---|---|---|
| `leading` | Business logo | Profile photo | Profile photo |
| `title` | Business name | Full name | Display name |
| `badge` | Verified business | Verified identity | Verified identity |
| `rating` | Rating + review count | Rating + jobs completed | Rating + jobs posted |
| `meta` (max 2) | Coverage area · response time | Distance · trade | County · open requests |
| `price` | "From KES 2,500/mo" | Day rate or "Quote per job" | Budget range (optional) |
| `chips` (max 3) | Categories / speeds | Skills | Services needed |
| `availability` | "Accepting requests" | "Available today" | "Posted 2h ago" |
| `action` | View / Request | Book | View jobs |
| `trailing` | Favorite | Favorite | Save |

**Shared subcomponents** (build once, reuse everywhere):
`EntityAvatar` (logo/photo, initials fallback, optional verified overlay),
`VerifiedBadge` (icon + "Verified"), `RatingRow` (star + score + count),
`MetaRow` (dot-separated facts), `TagChip`, `AvailabilityBadge` (dot + label),
`PriceLabel`, `EntityActionButton`, `EntityCardSkeleton`.

**Rules**
- Build one `EntityCard`; never fork `IspCard`, `TechnicianCard`, `CustomerCard`.
  Feature layers map their DTOs to `EntityCardData`; the widget knows no endpoints.
- Same in: home rails, search results, map carousel, saved lists, ISP team list,
  and customers-with-jobs.
- Exactly **one** action per card; the whole card is also tappable.
- Card action uses `primaryContainer` / `onPrimaryContainer` (tonal) so the screen keeps
  a single filled `primary` CTA. Reserve filled `primary` for the sticky screen action.
- Max 2 meta facts and 3 chips (+N). Never truncate the title; allow 2 lines.
- Colors only from the scheme:
  `surface`, `onSurface`, `onSurfaceVariant`, `primary`, `primaryContainer`,
  `onPrimaryContainer`, `secondary` (stars), `successContainer` / `onSuccessContainer`
  (verified), `outlineVariant` (border), `error` only for destructive actions.
- Avatar fallback: initials on `primaryContainer`. Never auto-invert logos in dark mode.
- Light: `surface` + `elevation.card`. Dark: `surface` + 1px `outlineVariant`, soft shadow.
- Verified and availability are **icon/dot + text**, never color alone.
- Minimum height 96 at Normal text; grows vertically at Big text. Never clip.

**Data contract**

```dart
enum EntityKind { isp, technician, customer }

class EntityCardData {
  final EntityKind kind;
  final String id;
  final String title;
  final String? imageUrl;
  final bool verified;
  final RatingValue? rating;      // score + count
  final List<String> meta;        // max 2
  final List<String> chips;       // max 3
  final PriceValue? price;        // amount, prefix, suffix
  final Availability? availability; // status + label
  final EntityAction? action;     // label + callback
}

EntityCard(
  data: data,
  onTap: openEntity,
  trailing: FavoriteButton(entityId: data.id),
)
```

**Other cards** (same base tokens, not `EntityCard`):
- **Package card:** name, speed, billing, `priceLarge`, "Best value" badge, Request/Compare.
- **Job / request card:** status chip + service + location + date + quote count.
- **Review card:** avatar, name, stars, date, body, report.
- **Stat card (ISP dashboard):** label 12 muted, value `headlineMedium`, delta chip.

### 6.5 Chips, badges, status

- **Filter chip:** 40h, radius pill, unselected `surface` + `outline`; selected `primary` + `onPrimary`; optional check icon.
- **Category chip (horizontal):** 40h, icon 18 + label 12; active `primaryContainer` + `onPrimaryContainer`.
- **Status chip:** always icon + label. Tones: neutral (`surfaceVariant`), info, success, warning, error. Never color alone.
- **Verified badge:** `successContainer` fill, `onSuccessContainer` text, check icon, "Verified".
- **Promo badge:** `secondaryContainer` fill, `onSecondaryContainer` text, tag icon.
- **Availability:** `success` dot + "Available today" (or "Busy", "On leave" with neutral/warning).
- **Rating:** `secondary` star (filled) + `onSurface` score + `textMuted` count. Empty stars `outlineVariant`.

### 6.6 Category tiles

Grid 3 columns × 2 rows on phones; tile 96h, radius 16, `surface`, icon 26 in a `primaryContainer` circle 44,
label `labelMedium` `onSurface`. Entire tile tappable (min 48×48).
Categories: **Fibre, Fixed Wireless, Hotspot, Installation, Repairs, Business**.

### 6.7 Promo carousel

- Aspect 16:9, radius 20, image/gradient background, left-aligned text.
- Eyebrow: promo badge (yellow) e.g. "LIMITED OFFER".
- Headline `headlineSmall`/`headlineMedium`, max 2 lines.
- CTA: small `onPrimary`/`primary` button or white pill with dark text over imagery (check contrast).
- Dots: 6×6, active 18×6 pill, `onPrimary`/white at 90%, inactive 40%.
- Auto-advance 5s, pause on touch, swipeable, accessible labels.
- Example slides: "Fibre from KES 2,500/mo", "Free installation this week", "Verified technicians near you".

### 6.8 Bottom sheet

Radius 24 top, drag handle 36×4 `outline`, title `headlineSmall`, content scrollable, sticky action.
Use for: filters, customization (speed/billing/add-ons), request summary, QR scanner instructions, sort.

### 6.9 Progress tracker

Horizontal 5–6 steps: **Requested → Matched → Quoted → Scheduled → Installing → Verified**.
- Completed: `primary` filled node + check, connector `primary`.
- Current: `primary` ring + label semibold.
- Upcoming: `outlineVariant` node, `textMuted` label.
- Scroll horizontally if labels don't fit; always show text labels (not color alone).
- On the job screen, pair with an ETA and the technician card.

### 6.10 Feedback states

- **Skeleton:** `surfaceVariant` shimmer 1.2s; mirror the final layout (cards, lines, avatars).
- **Empty:** icon in a 64 `primaryContainer` circle, `titleLarge`, one sentence, primary CTA.
  - "No ISPs cover this area yet" → "Join the waitlist".
- **Error:** icon, human message ("We couldn't load providers"), Retry button, request ID in small text.
- **Offline banner:** `warningContainer` + icon + "You're offline. Showing saved results." + Retry.
- **Snackbar:** `inverseSurface`, 4s, icon + message + optional action.
- **Success:** green check + short confirmation; no confetti.

### 6.11 Maps

- `flutter_map` + OSM tiles, muted style in both themes.
- ISP pin: `primary` with network icon; Technician pin: `info` with tool icon; selected pin scales 1.15.
- Coverage polygon: `primary` at 12% fill, 1.5px `primary` border, label chip.
- Bottom card carousel follows the selected pin.
- Legend always visible: "Covered area" swatch + label.
- "Search this area" pill appears after panning.

### 6.12 Full-screen state component (`SystemStateView`)

One reusable layout for launch fallback, no internet, maintenance, generic error,
not-found, and no-access. Same structure, different tone and copy.

```
        [ state icon / brand mark in a 72 circle ]
                 [ status pill ]  (optional)
                   Title  (headlineSmall)
        Body  (bodyMedium, max 2 lines, centered)
              [ Primary action ]   (filled, 52)
              [ Secondary action ] (text/outline)
        Last updated · reference ID  (caption, muted)
```

Specs:
- Centered, 24 padding, content max width 360, safe area aware.
- Icon circle 72: `primaryContainer` (neutral), `warningContainer` (offline),
  `infoContainer` (maintenance), `errorContainer` (error), `surfaceVariant` (not found).
- Status pill: icon + label, never color alone.
- One filled primary action; secondary as text button.
- Background is `background`; no card container.
- Auto-retry shows a countdown: "Retrying in 10s".
- Screen readers announce the state and focus the primary action.

| Variant | Tone | Title | Body | Primary | Secondary |
|---|---|---|---|---|---|
| Offline | warning | "You're offline" | "Check your connection. Your saved data is still here." | Try again | View saved data |
| Maintenance | info | "We're doing a quick upgrade" | "Ispilo Lite will be back shortly. Your requests and quotes are safe." | Retry | Status page |
| Error | error | "Something went wrong" | "We couldn't load this screen. Please try again." | Try again | Go home |
| Not found | neutral | "We couldn't find that" | "It may have been removed or the link is wrong." | Go home | Go back |
| No access | neutral | "You don't have access" | "This area is for a different account type." | Go home | Switch account |

Rules:
- Always offer Retry. Auto-retry policy:
  - Transient errors: `5s → 10s → 20s → 30s`, stop after 5 attempts.
  - Offline and maintenance: `30s → 60s`, keep retrying while the screen is visible.
- Show "Last updated 12 min ago" when cached data exists.
- Never expose stack traces; show a short request reference for support only.
- Only real failures use `error`. Offline is `warning`; maintenance is `info`.

### 6.13 Skeleton boxes

Used on launch and every first load. Skeletons mirror the final layout — never a
centered spinner alone.

- Base: `surfaceVariant`, radius 8–12, shimmer 8% → 14% over 1.2s.
- Heights: 12 (text line), 16 (meta), 24 (chip), 48/56 (avatar/logo), 96 (card).
- Widths: 40 / 60 / 80 / 100%.
- Groups contain max 6 boxes; stagger by 40ms.
- Dark mode: `surfaceVariant` plus a 4% white overlay; no bright flashes.
- Reduce motion: static boxes (no shimmer).
- Launch skeleton mirrors Home: location bar 32 → search 52 → 3 category tiles 72 →
  2 provider card blocks 96.

---

## 7. Screen blueprints

> Journeys, status language, and failure recovery are specified in
> [`UX_FLOWS.md`](./UX_FLOWS.md). The blueprints below define the visual layer;
> when the two disagree on flow, the UX document wins.

### 7.1 Onboarding + auth
1. **Onboarding:** 3 slides — Discover providers · Compare quotes · Track installation.
   Skip top-right; dots; primary "Next"/"Get started". Illustration in brand colors.
2. **Phone login:** logo, "Let's get you connected", `+254` phone field, primary **Continue**,
   secondary **Staff sign in**, note "Providers are invited by Ispilo or their company",
   terms footnote.
3. **OTP:** "Enter the 6-digit code", masked phone, 6 boxes, expiry countdown, "Change number".
   Resend appears only when the API supports it; otherwise show **Contact support**.
4. **Staff login:** username + password, show/hide, primary **Sign in**, support link (no password-reset endpoint yet).

### 7.2 Customer home
```
[Service area · Westlands, Nairobi ⌄]      [🔔 3] [avatar]
Find internet that fits your area.
[🔍 Search ISPs, packages, technicians]         [filter]
[Fibre] [Fixed Wireless] [Hotspot]
[Installation] [Repairs] [Business]
[ Promo carousel — dots ]
ISPs near you                         See all
[ horizontal ISP cards ]
Top-rated technicians                 See all
[ horizontal technician cards ]
[ Active request card + progress ]
[ bottom nav ]
```
Service area opens a location picker (county/town/village) and "Use my location".

### 7.3 Search
Sticky search, filter button, recent searches, suggestions from `/search/suggest`,
segmented control **ISPs · Technicians · Packages**, result count, list of cards, skeletons while loading,
empty state with "Clear filters" and "Post a request instead".

Filter sheet: county, town, budget range, speed, rating, availability, sort (nearest / cheapest / top rated).

### 7.4 Map
Full-bleed map, search overlay, filter chips, coverage legend, bottom carousel of provider cards,
"Search this area" pill. Tap pin → card; tap card → detail.

### 7.5 ISP detail
Hero (logo + cover image or brand gradient), back/save/share, name + verified + rating + review count,
chips (coverage, response time), tabs **Overview · Packages · Technicians · Reviews**.
Sticky CTA **"Request installation"**. Reviews include rating distribution and "Write a review" for customers with a completed job.

### 7.6 Package detail
Hero with package icon/gradient, name, speed, price (`priceLarge` + "/mo"), billing cycle,
capacity, inclusions checklist, county availability, terms, FAQ.
Sticky CTA **"Request this package · KES 2,500"**. Secondary "Compare" adds to a local comparison tray (max 3).

### 7.7 Technician detail
Avatar + verified, trade/skills, rating, distance, availability.
Sections: About, Portfolio grid, Availability (next 7 days), Reviews.
Sticky CTA **"Book technician"** (customer) or **"Invite to team"** (ISP).

### 7.8 Request form
Sections: Service type (segmented) · Location (county/town/village + map pin) · Package (optional) ·
Budget · Preferred date/time · Description · Photos (Cloudflare R2) · Contact phone.
Sticky summary sheet: **"Send request"**, hint "Verified providers will send quotes."
Show the expected response time near the CTA.

### 7.9 Matches
Header "5 providers matched", summary chip (avg. response time), provider cards with match score,
price estimate, availability, and **Respond** / **Decline** for providers.
Customers see read-only matches with "View quotes".

### 7.10 Quotations
List: ISP, status chip, total, expiry countdown ("Expires in 6h" warning tone).
Detail: line items, subtotal, transport, tax, total, terms, payment method, Accept/Reject,
Download PDF, Share link. Accept → success state with `job_id` and next steps.

### 7.11 Job tracking
Status header + stepper, technician card (call/chat), ETA/live map, escrow card
(amount, status, "Release payment" when eligible), installation proof gallery,
"Confirm installation", "Scan handover QR", timeline of events, dispute entry point.
Customer and technician share the layout with role-specific actions.

### 7.12 Notifications
Grouped Today / Earlier, unread indicator (dot + bold title), icon per type
(job, quote, payment, review, system), "Mark all read", tap → deep link to the entity.

### 7.13 Profile
Header: avatar, name, role chip, verified badge, rating (provider roles).
Profile completion card: progress bar + missing fields + "Complete now".
Menu groups:
- Account: Personal info · Display name · Business profile
- Trust: Identity verification · Reviews
- Work: Subscriptions · Referrals · Speed test
- Support: Help · Disputes · Terms & privacy
- Preferences: Language (English/Swahili) · Theme (System/Light/Dark) · Text size (Small/Normal/Big)
- Danger: Log out · Request account deletion

**Appearance & text size sheet** (opened from Preferences): theme segmented control
(System · Light · Dark) and text size segmented control (Small · Normal · Big) with a
live preview card. Changes apply instantly, persist across launches, and never change
the layout structure — only values and scale.

### 7.14 ISP console
- **Dashboard:** KPI cards (new requests, active jobs, quotes pending, revenue this month),
  recent requests, coverage health, technician availability.
- **Requests:** filters, list, detail → respond with quote or assign technician.
- **Packages:** list, create/edit (name, category, speed, price, billing, capacity, county prices, archive).
- **Team:** technician list with status chips; invite/link, suspend/activate, end link.
- **Vacancies:** list, create, applications, decide.
- **Coverage:** areas list, polygon editor, recommendations, serviceability/waitlist.
- **Quotations:** create with line items, tax, share; list with statuses.
- **Subscriptions:** active list, usage recording.

### 7.15 Technician console
- **Jobs:** tabs Available · Applied · Active · Completed; cards with distance and price.
- **Job detail:** customer, map, schedule, status update, proof upload, QR, chat.
- **Schedule:** weekly availability editor + exception dates.
- **Portfolio:** profile + posts grid + create/edit.
- **Earnings:** period toggle (week/month/year), summary, payout list.
- **Skills:** add/remove skill chips.

### 7.16 Admin (thin, optional)
Dashboard, user search/status, review moderation, disputes, identity queue, flags,
promotions, audit export. Use a data-dense layout, not consumer cards.

### 7.17 App launch / bootstrap

The launch screen has two phases: a short **brand splash** and a **boot skeleton** made of
small container boxes. It never shows a bare spinner.

```
┌─────────────────────────────────────┐
│              [ logo 96 ]            │
│              Ispilo Lite            │
│      One platform. Better connectivity. │
│                                     │
│  [==============================]   │  location bar (32)
│  [================================] │  search (52)
│  [ box 72 ] [ box 72 ] [ box 72 ]   │  category tiles
│  [====== card 96 ======]            │
│  [====== card 96 ======]            │
│         [ small progress line ]     │
└─────────────────────────────────────┘
```

Behavior:
1. Restore theme mode and text size **before the first frame** (no light flash).
2. Read tokens from secure storage.
3. `GET /health` (2s timeout). If it returns `503`, go to **Maintenance** (7.19).
   Probe `/readyz` only when health is ambiguous.
4. If a token exists, `GET /my/profile` (5s). On `401`, try refresh once.
5. Route:
   - success → Home (customer) or role dashboard;
   - no token → Login;
   - `/readyz` `503` → **Maintenance** (7.19);
   - no connectivity → **No internet** (7.18), or read-only Home with banner if cache exists;
   - unexpected failure → **Error** (7.20).
6. Never block the UI for more than ~3s. If a non-critical call is slow, enter the app
   with skeletons and load in the background.

Rules:
- Small boxes use `surfaceVariant`, radius 8–12, shimmer per §6.13.
- Brand splash minimum 600ms, fade/scale 200ms, then cross-fade to the skeleton.
- Show the skeleton only while data is actually loading; swap each section as it resolves.
- Do not show maintenance because one endpoint failed; only `/readyz` or repeated `503`
  with `SYS_002` qualifies.
- No marketing pop-ups on launch.

### 7.18 No internet ("internet break")

**Full-screen** only on cold start or when nothing is cached. If cached content exists,
keep the content and show the inline offline banner (§8.4).

Layout (`SystemStateView`, warning tone):
- Icon: disconnected Wi-Fi / router, in `warningContainer`.
- Status pill: "Offline".
- Title: **"You're offline"**.
- Body: "Check your connection and try again. Your saved data is still here."
- Primary: **Try again**.
- Secondary: **View saved data** (only if cache exists) or **Open settings**.
- Caption: "Last updated 12 min ago" when cache exists.
- Optional: "Data may be out of date" note.

Behavior:
- Listen to connectivity. On regain: show "Back online" snackbar, auto-refresh the
  current screen, clear the banner.
- Manual retry runs a lightweight `GET /health`.
- "Open settings" opens the device Wi-Fi settings when the platform supports it;
  otherwise show a short instruction sheet.
- Never log the user out because of connectivity.
- Do not blame the user ("No internet" not "You broke the connection").

Distinguish the cases:
| Condition | Screen |
|---|---|
| No network / DNS failure | Offline (warning) |
| Network OK, API unreachable/timeout | Error — "Can't reach Ispilo" (error) |
| HTTP `503` / `/readyz` fails | Maintenance (info) |
| `401` after refresh fails | Login |

### 7.19 Maintenance

**Full-screen** on cold start; **inline banner + read-only** if it happens mid-session.

Layout (`SystemStateView`, info tone):
- Icon: tools/gear in `infoContainer`.
- Status pill: "Maintenance".
- Title: **"We're doing a quick upgrade"**.
- Body: "Ispilo Lite will be back shortly. Your requests and quotes are safe."
- Primary: **Retry** with countdown "Retrying in 10s".
- Secondary: **Status page** (opens status URL) and **Contact support**.
- Optional ETA line when the server/config provides one; otherwise "Back shortly".

Behavior:
- Auto-retry `GET /health` every 30s (backoff 30s → 60s), keep manual Retry.
- Mid-session: show a top `infoContainer` banner "Read-only while we upgrade",
  disable mutations (request, quote, pay, accept) but keep browsing cached content.
- Preserve forms and drafts; do not navigate away or log out.
- Never show internal service names, dependency details, or stack traces.
- Admin builds may show a "Status details" link; consumer builds do not.

### 7.20 Generic error

**Full-screen** when a screen cannot render and there is no cached fallback.

Layout (`SystemStateView`, error tone):
- Icon: alert in `errorContainer`.
- Status pill: "Error".
- Title: **"Something went wrong"**.
- Body: "We couldn't load this screen. Please try again."
- Primary: **Try again**.
- Secondary: **Go home**.
- Caption: "Reference: req_8f3a…" (copyable) + **Contact support**.

Behavior:
- Retry re-runs the failed provider/request only; it does not restart the app.
- After 3 failed retries in a row, replace the body with
  "Still not working? Send us the reference above and we'll check."
- 404 → Not-found variant; 403 → No-access variant (see §6.12).
- In release builds, `ErrorWidget.builder` renders this friendly fallback instead of
  the red/technical error box.
- Never display raw exceptions, URLs, or response bodies.

### 7.21 Settings page

A dedicated page (not just a profile menu) reachable from Profile → Settings and the
gear icon. Grouped list, 16px screen padding, 56px rows.

```
Settings
┌─ Appearance ─────────────────────────────┐
│ Theme        ( System | Light | Dark )   │
│ Text size    ( Small | Normal | Big )    │
│ [ live preview card ]                    │
│ Language     English              ›      │
└──────────────────────────────────────────┘
┌─ Notifications ──────────────────────────┐
│ Job updates                      [ on ]  │
│ Quote alerts                     [ on ]  │
│ Promotions                       [ off ] │
└──────────────────────────────────────────┘
┌─ Data & storage ─────────────────────────┐
│ Clear cache        48 MB          ›      │
│ Data saver (images)              [ off ] │
└──────────────────────────────────────────┘
┌─ Account ────────────────────────────────┐
│ Personal info                    ›       │
│ Display name                     ›       │
│ Business profile (ISP)           ›       │
│ Identity verification            ›       │
│ Sign out                                 │
└──────────────────────────────────────────┘
┌─ About & support ────────────────────────┐
│ Help center                      ›       │
│ Contact support (WhatsApp)       ›       │
│ Report a problem                 ›       │
│ Status page                      ›       │
│ Terms & privacy                  ›       │
│ App version 1.0.0 (build 1)              │
│ Open-source licenses             ›       │
└──────────────────────────────────────────┘
```

Row spec:
- Height 56, leading icon 20 in a 32 `primaryContainer` circle, title `titleMedium`,
  optional subtitle `bodySmall` `onSurfaceVariant`, trailing chevron / switch / segmented.
- Section header: `labelMedium` `onSurfaceVariant`, 12px top gap, 8px bottom.
- Dividers 1px `outlineVariant`, inset to text start.

Rules:
- **Appearance** applies instantly and persists (see §3.6 and §4.1). The live preview
  shows the selected theme and text size on a sample provider card.
- **Clear cache** shows the current size, asks for confirmation, clears the disk cache,
  and signs out to registration so the next person cannot resume the session.
- **Data saver** reduces image resolution and disables promo autoplay.
- Notification switches control in-app alerts now; push stays disabled until the backend
  adapter exists (show "Coming soon" instead of a dead toggle).
- Role-aware: hide Business profile for customers; hide Identity for admins.
- Destructive actions use a confirmation dialog with a destructive button:
  Sign out, Delete account.
- **Delete account** explains the KDPA retention window before submission.
- Settings is the same page for all roles; only the rows change.

---

## 8. Data states, caching, and refresh

### 8.1 Layers

| Layer | Holds | Lifetime |
|---|---|---|
| Memory | Riverpod provider state | Session |
| Disk | SQLite/Hive, versioned namespace, per-user scope | TTL-based |
| Network | Dio responses | Request |
| Images | `cached_network_image` | 7 days / LRU |

### 8.2 Policy per data type

| Data | Strategy | TTL | Refresh triggers |
|---|---|---|---|
| Discovery (ISPs, packages, categories) | Stale-while-revalidate | 15 min | Pull, app focus after 60s |
| Geo / coverage / nearby | Cache-first | 24h coverage, 6h nearby | Pull, location change |
| Profiles (self/public) | Stale-while-revalidate | 5 min | Pull, after edit |
| Jobs / quotations / notifications | Network-first | 30s | App focus, SSE, after mutation |
| Search results | Memory only | 2 min | On new query (never disk) |
| Media/images | Image cache | 7 days | LRU |
| Drafts (request, quotation) | Disk | No TTL | Until submit/clear |

### 8.3 Cache rules

- Cache key = `namespace + version + method + path + normalized query + user_id`.
  Never share authenticated cache between accounts.
- Clear all caches on logout, account switch, or role change.
- De-duplicate identical in-flight GETs (single-flight); the second caller joins the first.
- Mutations invalidate related keys immediately. Example: accepting a quotation
  invalidates quotations, the job, and notifications.
- Pagination: cache each page; pull-to-refresh resets to page 1 and replaces pages.
  Preserve the user's scroll position while refreshing.
- Store `fetchedAt` and show "Updated 2 min ago". If older than 2× TTL, show the
  warning banner and a Retry action.
- Evict with LRU: 50 MB cap, 7-day max. Never write tokens to the disk cache.
- Cache namespace is versioned so a schema change invalidates old entries safely.

### 8.4 Refresh UX

- **Pull-to-refresh** on every list and detail screen (`RefreshIndicator`, `primary` spinner).
- Detail screens also expose a refresh icon in the app bar.
- Keep existing content during refresh — never blank the screen.
  Show a 2px `primary` progress bar under the app bar.
- Enforce one refresh at a time; use a 600ms minimum indicator to avoid flicker.
- Triggers: pull, app resume after 60s, tab re-select, network regained, after a
  mutation, and on relevant SSE events.
- Offline: show cached content with a `warningContainer` banner and disable mutations
  (no offline write queue in v1). If nothing is cached, show the offline empty state.
- First load uses skeletons that mirror the final layout, not a centered spinner.
- After refresh, animate the "Updated just now" label and clear any stale badge.

### 8.5 State matrix

| State | UI |
|---|---|
| Boot / launch | Brand splash → skeleton boxes (§7.17) |
| First load | Skeleton cards/lines |
| Fresh | Content, no indicator |
| Refreshing | Content + thin top progress bar |
| Stale | Content + "Updated 12 min ago" |
| Offline + cache | Content + warning banner + Retry |
| Offline + no cache | Full-screen offline state (§7.18) |
| Maintenance (cold start) | Full-screen maintenance state (§7.19) |
| Maintenance (mid-session) | Info banner + read-only content |
| Error + cache | Content + banner/snackbar + Retry |
| Error + no cache | Full-screen error state (§7.20) |

### 8.6 Implementation notes

- Repositories return `CachedResult<T> { data, fetchedAt, source }` where source is
  `memory | disk | network`. The UI decides which state to render.
- Riverpod `AsyncNotifier` exposes `isRefreshing` and `isStale`; `refresh()` keeps the
  previous data when the network fails.
- SSE events mark related providers dirty and refresh in the background.
- Log cache hit/miss in dev builds only.

---

## 9. Motion

| Token | Duration | Use |
|---|---|---|
| `motion.fast` | 120ms | Press, chip select |
| `motion.base` | 200ms | Page transitions, sheets |
| `motion.slow` | 320ms | Hero, progress fill |
| `motion.toast` | 4000ms | Snackbar dwell |

Easing: `Cubic(0.2, 0, 0, 1)` (standard), `Cubic(0.05, 0.7, 0.1, 1)` (enter).
Respect `MediaQuery.disableAnimations`; never animate layout on scroll except nav hide/show.
No bouncy/spring on primary actions; a single subtle check-draw on success is allowed.

---

## 10. Accessibility

- Body text ≥ 4.5:1, large text/UI ≥ 3:1 (verified in §3.4).
- Touch targets ≥ 44×44 (`48×48` preferred), 8px separation.
- Every status has icon + text; every image has a semantic label.
- Support text scale to 200% without clipping; avoid fixed-height text containers.
- Focus order follows visual order; visible focus ring `primary`.
- Forms: label programmatically linked, error announced, no placeholder-only labels.
- Motion: honor reduced-motion; no flashing > 3 times/sec.
- Color-blind check: status chips remain distinguishable by icon and label in grayscale.
- Screen reader names: "Verified ISP", "Available today", "4.5 out of 5, 120 reviews".

---

## 11. Content and localization

- Languages: English (`en`) and Swahili (`sw`), catalogs from `GET /i18n/{locale}`.
- Tone: plain, active, local. "Request installation", not "Add to cart".
- Currency: `KES 2,500` (no decimals for whole shillings); tabular numerals.
- Phone: display `+254 712 345 678`, send E.164 `+254712345678`.
- Dates: `12 Jan 2026`, times `14:30`, timezone `Africa/Nairobi`.
- Counties and towns use official spellings from the API catalogs.
- Buttons are verbs: "Send request", "Accept quote", "Release payment".
- Errors say what to do next, never expose stack traces; include request ID for support.

---

## 12. Flutter implementation mapping

```dart
// Roles, not hexes, inside components.
Theme.of(context).colorScheme.primary
Theme.of(context).colorScheme.onSurfaceVariant
Theme.of(context).extension<AppStatusColors>()!.success
Theme.of(context).extension<AppTokens>()!.spacing.md
```

| Design role | Flutter |
|---|---|
| `primary` / `onPrimary` | `ColorScheme.primary` / `onPrimary` |
| `secondary` / `onSecondary` | `ColorScheme.secondary` / `onSecondary` |
| `background` | `Scaffold` background (`ColorScheme.surface` at container level) |
| `surface` | `ColorScheme.surface` |
| `surfaceVariant` | `ColorScheme.surfaceContainerHighest` |
| `textMuted` | `ColorScheme.onSurfaceVariant` |
| `outline` / `outlineVariant` | `ColorScheme.outline` / `outlineVariant` |
| `error` / `danger` | `ColorScheme.error` / `onError` |
| `success`, `warning`, `info`, `objective` | `ThemeExtension<AppStatusColors>` |
| `spacing.*`, `radius.*` | `ThemeExtension<AppTokens>` |
| `elevation.*` | `AppTokens.shadows` (light/dark variants) |

Notes:
- Build one `ThemeData` per brightness from the same token map; never branch layout on theme.
- `ColorScheme.fromSeed` is **not** used — it would override the brand values. Construct `ColorScheme(...)` explicitly.
- Keep `useMaterial3: true`; set `splashFactory` to `InkSparkle` only on Android, `InkRipple` elsewhere.
- Define `textTheme` from §4 once, then map component styles from it.

---

## 13. Craft standards — designed, not generated

Classy comes from **restraint and specificity**, not decoration. The app should feel
commissioned for Kenya's internet market — not assembled from a template.

### 13.1 Seven rules

1. **Restraint over decoration.** ~90% neutral, ~8% primary, ~2% secondary per screen.
2. **One type family, three weights per screen, two sizes per component.**
3. **One radius family and one elevation level.** Borders replace shadows in dark mode.
4. **One icon set at one stroke weight.** No emoji, no mixed filled/outline icons.
5. **Specific content.** Real counties, plausible prices, written copy — never lorem ipsum.
6. **One signature detail**, repeated with discipline (see §13.3).
7. **Motion explains, never performs.** If it doesn't clarify, remove it.

### 13.2 AI tells to remove

| Tell | Why it reads as generated | Fix |
|---|---|---|
| Purple/blue gradient hero | The default AI aesthetic | Brand green + neutral surface + real imagery |
| Glassmorphism cards | Trendy filler, poor contrast | Solid `surface` + hairline `outlineVariant` |
| Glowing orbs, blobs, mesh gradients | Decorative noise | Remove; let whitespace create depth |
| Every corner 24px / everything a pill | Sameness | Cards 16, inputs 14, pill only buttons/chips |
| Emoji as icons (🚀 ✨ 🔥) | Inconsistent and juvenile | One line-icon set, 1.5–1.75 stroke |
| Identical 3-column card grid | Template feel | Mix list rows, rails, full-bleed, 2-col only for packages |
| Gradient text | Unreadable and dated | Solid `onSurface` |
| A different accent per card | No hierarchy | One accent, status colors only when meaningful |
| Fake names, avatars, stats ("John Doe", 4.9 ★) | Untrustworthy | Real seed data or neutral placeholders |
| "Oops!", "Welcome!", exclamation marks | Chatbot copy | Calm, specific, sentence case |
| Shadows on everything | Muddy depth | One elevation level; hairline borders in dark |
| Centered everything | Generic | Left-aligned editorial layout |
| Stock Material defaults | Unbranded | Custom theme from tokens |
| Animation on every element | Showy | Purposeful motion only (§9) |
| AI images with artifacts | Uncanny | Real photography or custom vector |
| "AI-powered" badges | Hype | Remove |
| Lorem ipsum, placeholder URLs | Unfinished | Real content or a designed empty state |

### 13.3 Signature details — pick 2–3, repeat them

- **Coverage motif:** thin concentric arcs or a coverage polygon used in the map,
  empty states, and section markers. This is Ispilo's visual fingerprint.
- **Custom wordmark + monogram:** a real lockup and app icon, not text in a rounded box.
- **Editorial section header:** small index label (`01`, `02`) + title + hairline rule.
- **Price treatment:** tabular numerals, `KES` in small caps, consistent `/mo` suffix.
- **Category icon set:** one custom 24px line set for Fibre, Fixed Wireless, Hotspot,
  Installation, Repairs, Business. Do not mix Material icons with custom ones.
- **Photography grade:** natural light, green-neutral whites, real Kenyan contexts.

Do not stack all of them. Two or three, used consistently, read as a brand.

### 13.4 Layout and composition

- Strict 8px spacing rhythm; align text baselines, not just boxes.
- Vary density: full-bleed hero → editorial header → list rows → horizontal rail.
- Use whitespace instead of dividers; hairlines only where grouping is unclear.
- Left-align body and titles; center only state screens and onboarding.
- Max two levels of nesting; no card-inside-card.
- Edge-to-edge list rows with inset dividers.
- Optically align icons in a 24px box; never trust bounding boxes alone.
- Sticky CTA carries the price or the next-step expectation.
- Consumer screens are not dashboards: avoid rows of equal KPI cards.

### 13.5 Typography polish

- Clear scale jumps; never use every size on one screen.
- Tight tracking on headlines, relaxed line height on body.
- No all-caps body text; all-caps only for small labels.
- Tabular numerals for prices, totals, speeds, and counts.
- Titles wrap to 2 lines max; meta wraps instead of truncating mid-word.
- Never stretch, condense, or fake-bold a font.
- Ship the real font files; do not rely on a system default.
- Test Swahili — longer words need wrapping, not shrinking.

### 13.6 Color and surface polish

- Apply the 90/8/2 rule; a screen with three loud colors is wrong.
- No gradients except a neutral image scrim; if used, same hue, low contrast.
- One filled primary action per viewport.
- Status color always paired with icon + label.
- Dark mode: no pure black, no neon; step surfaces and use hairline borders.
- No colored shadows or glow except the single primary button glow in light mode.
- Run the grayscale test; if meaning disappears, the color is doing too much.

### 13.7 Iconography and imagery

- One family (e.g. Lucide or Phosphor), 1.5–1.75 stroke, 20/24px.
- Custom category icons for the six service types; same stroke and corner language.
- No emoji, no clip-art, no 3D blobs.
- Photography: real technicians and installations, natural light, consistent grade.
  Never fabricate partner logos; use a neutral tile with initials until assets arrive.
- Illustration: 2px line, two colors (primary + neutral), no gradients.
- Avoid AI-generated faces, hands, and text; artifacts destroy trust.

### 13.8 Content and data realism

- Use real counties/towns, plausible KES prices (e.g. 2,500–6,500/month),
  realistic speeds (10–100 Mbps), and response times (10–45 min).
- Seed with Kenyan names and specific reviews ("Installed in 40 minutes and cleaned
  up the cable") — not "Great service!".
- Every empty state is written for the situation and offers a next step.
- Sentence case. No exclamation marks, no hype, no "Oops", no "AI".
- Format every number: `KES 2,500`, `20 Mbps`, `4.5 (120)`, `12 Jan 2026`.
- A human reviews all seed content before a demo or release.

### 13.9 Motion and interaction

- 150–250ms, standard easing; no bounce except a single success check.
- Every tappable surface has a visible press state.
- Light haptics on selection, success, and destructive confirmation.
- Skeleton → content crossfade with no layout shift.
- Restore scroll position when returning to a list.
- Optimistic updates for favorites and read state.
- No parallax, no autoplay except the promo carousel (pause on touch).
- Honor reduced motion.

### 13.10 Performance is part of the look

- 60fps scrolling; no jank, no layout shift, no blank flashes.
- Reserve image space; use cached images and precache the next screen.
- Launch in under 3s; skeletons instead of blank screens.
- Fast, stable lists beat decorative animation every time.

### 13.11 The five review tests

1. **Squint test:** hierarchy still reads when blurred.
2. **Grayscale test:** status and meaning survive without color.
3. **320px test:** nothing clips or overlaps on the smallest phone.
4. **200% text test:** layout reflows cleanly at Big + OS scaling.
5. **Dark mode test:** no glare, no invisible borders, no pure black.

After each screen, remove one element. If it still works, it was decoration.

### 13.12 Anti-AI review checklist

- [ ] No purple/blue gradients, glass, blobs, or mesh backgrounds.
- [ ] One accent; 90/8/2 respected.
- [ ] One icon set; no emoji or mixed styles.
- [ ] One radius family; no random 24px corners.
- [ ] No lorem ipsum, "John Doe", fake logos, or invented stats.
- [ ] Real Kenyan seed data and specific review text.
- [ ] Calm copy; no "Oops", "Welcome!", or exclamation marks.
- [ ] Max one shadow level; borders in dark mode.
- [ ] Varied layout, not a uniform card grid.
- [ ] One signature detail used consistently.
- [ ] Motion purposeful and reduced-motion safe.
- [ ] Screenshots reviewed in light, dark, 320px, and 200% text.
- [ ] A human designer signs off the screen.

---

## 14. Handoff checklist

- [ ] Tokens imported from `design/tokens.json`; no raw hex in widgets.
- [ ] One `EntityCard` reused for ISP, customer, and technician; no role-specific card forks.
- [ ] All colors read from `ColorScheme`/theme extensions; `isDark` branches removed.
- [ ] Light and dark screenshots captured for every screen.
- [ ] Theme mode (System/Light/Dark) persisted and restored before the first frame (no flash).
- [ ] Text size (Small/Normal/Big) applied at the root, persisted, and tested at all 3 sizes.
- [ ] Contrast checked for all new text/background pairs.
- [ ] Every status has icon + label; grayscale test passes.
- [ ] Touch targets ≥ 44; OS text scale up to 200% tested.
- [ ] Loading, empty, error, offline, refreshing, and stale states designed for every list/detail.
- [ ] Launch (brand + skeleton boxes), no-internet, maintenance, and generic error screens implemented.
- [ ] Settings page: theme, text size with live preview, cache clear, role-aware rows.
- [ ] Cache TTLs implemented; pull-to-refresh and "Updated … ago" on all lists/details.
- [ ] Cache cleared on logout, account switch, and role change.
- [ ] Sticky CTA includes the price or the next-step expectation.
- [ ] No brand names, logos, or copyrighted images from references.
- [ ] English and Swahili strings externalized.
- [ ] Motion respects reduced-motion.
- [ ] Craft review passed: anti-AI checklist (§13.12), squint/grayscale/320px/200%/dark tests.
- [ ] Core journeys match [`UX_FLOWS.md`](./UX_FLOWS.md), including OTP expiry, assignment, proof/QR handover, and money confirmations.
- [ ] Security review passed against [`SECURITY.md`](./SECURITY.md): tokens only in secure storage, no PII in logs, parameterised local SQL, URL allowlist, OTP/KYC/payment screens protected, release builds HTTPS-only.
- [ ] Auth release blockers U1 (OTP resend) and U2 (refresh rotation) resolved or explicitly mitigated.

---

## 15. Open design decisions

1. **Name/brand mark:** need final logo lockup and app icon; palette is ready.
2. **Imagery:** licensed ISP/technician photography or illustrations? Avoid stock that implies food.
3. **Maps:** confirm `flutter_map` + OSM (recommended) vs Google Maps (billing/API key).
4. **Admin:** consumer-style app or separate web console?
5. **Dark mode default:** light for launch, dark available in settings (system-follow by default).
6. **Comparison tray:** local-only "compare up to 3 packages" — confirm it is wanted.
