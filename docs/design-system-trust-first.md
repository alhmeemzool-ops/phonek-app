# PhoneK — Trust First Design System

Status: implemented across the primary marketplace, listing, messaging, profile, and merchant flows; final CI and release review required.

## Product principles
- Make listing condition, price, location, and seller context easy to evaluate.
- Use only real product data for views, completed sales, seller levels, and listing status.
- Never imply verification, popularity, or trust without a verifiable source.
- Mobile-first, RTL-first, and data-conscious.

## Color tokens

| Token | Light | Dark |
|---|---|---|
| Primary | #142B3A | #D5A928 |
| Secondary | #23617A | #78AFC4 |
| Accent | #D5A928 | #D5A928 |
| Background | #F6F7F8 | #101820 |
| Surface | #FFFFFF | #1B2933 |
| Muted surface | #EEF1F3 | #263641 |
| Border | #DCE2E6 | #354651 |
| Main text | #17232D | #F3F5F6 |
| Secondary text | #52616B | #B6C1C8 |
| Success | #21845A | #21845A |
| Warning | #B7791F | #B7791F |
| Danger | #C43D3D | #C43D3D |
| Info | #236A9A | #236A9A |

## Typography
Font family: Arial with Noto Sans Arabic, Tahoma, and sans-serif fallbacks.
- Page title: 24 px / 700
- Section title: 18 px / 700
- Card title: 16 px / 600
- Body: 14 px / 400
- Helper: 12 px / 400
- Price: 20 px / 700
- Button: 14 px / 600

## Spacing
4, 8, 12, 16, 24, 32, 40 px.

## Radius
8, 12, 16, 20 px; pill radius for chips and status labels.

## Controls
- Primary button height: 48 px.
- Input minimum height: 52 px.
- Icon tap target: at least 48 × 48 px where layout allows.
- Visible focus, disabled, error, loading, empty, and success states.

## Responsive targets
Validate at widths 360 px, 390 px, and 768 px. The tablet breakpoint is 600 px; listing grids use 2 columns below it and 3 columns from it upward. Grid aspect ratios are centralized in `PhoneKGridMetrics`. Avoid horizontal overflow and preserve readable content widths.

## Trust and social proof
Use actual backend values only. Seller badges must be backed by the merchant-level rules. Completed sales, views, and activity indicators must be sourced from real records. Hide unavailable metrics rather than fabricating them.

## Implementation note
The shared theme, tokens, and reusable components have been applied to the primary user journeys. Keep future screens on these semantic tokens; do not add one-off visual values. The CI suite and manual device review remain the release gate.


## Shared Flutter components
- `PhoneKPrimaryButton`: primary action with loading and disabled states.
- `PhoneKSecondaryButton`: outlined secondary action.
- `PhoneKSectionTitle`: consistent section heading with optional trailing content.
- `PhoneKStatusChip`: semantic status tones (success, warning, danger, info, neutral).
- `PhoneKEmptyState`: icon, clear explanation, and optional real action.

Import `lib/widgets/phonek_components.dart` rather than rebuilding these patterns per screen. Do not pass arbitrary brand colors to status chips; choose a semantic tone.
