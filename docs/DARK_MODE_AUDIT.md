# PhoneK dark-mode token and contrast audit

Dark mode uses the same semantic token names as light mode. Dark-specific values are centralized in `lib/theme/design_tokens.dart`; widgets must consume `Theme.of(context)` or `PhoneKColors`, not add screen-local color literals.

## Token inventory

| Token | Light value | Dark value | Main usage |
|---|---:|---:|---|
| navy | #142B3A | #8CA7B8 | Primary action / selected navigation |
| trustBlue | #23617A | #A4C1D0 | Secondary action / links / icons |
| gold | #D5A928 | #E0C16A | Brand accent |
| background | #F6F7F8 | #121417 | App and page background |
| surface | #FFFFFF | #1C1F24 | Cards, app bars, navigation |
| surfaceMuted | #EEF1F3 | #20252B | Inputs and subtle controls |
| surfaceRaised | — | #262A31 | Raised sheets and high-level containers |
| border | #DCE2E6 | #3B424B | Outlines and dividers |
| textPrimary | #17232D | #E6E8EB | Titles and primary body text |
| textSecondary | #52616B | #A0A6AE | Supporting text |
| textMuted | #65737D | #8B919A | Muted labels and secondary icons |
| success | #21845A | #65C995 | Success states |
| warning | #B7791F | #E4B96B | Warning states |
| danger | #C43D3D | #F28A8A | Error and destructive states |
| info | #236A9A | #8BBCE5 | Informational states |

The original light values remain unchanged. The dark palette avoids pure black backgrounds and pure white text. Elevation is removed from dark cards/navigation; surface steps create depth instead.

## Dark contrast pairs

Ratios use WCAG relative luminance. Body text and meaningful icons target at least 4.5:1.

| Foreground | Background | Ratio | Result |
|---|---|---:|---|
| #E6E8EB primary text | #121417 page | 15.03:1 | Pass |
| #A0A6AE secondary text | #121417 page | 7.52:1 | Pass |
| #8B919A muted text | #121417 page | 5.81:1 | Pass |
| #E6E8EB primary text | #1C1F24 card | 13.46:1 | Pass |
| #A0A6AE secondary text | #1C1F24 card | 6.74:1 | Pass |
| #8B919A muted text | #1C1F24 card | 5.20:1 | Pass |
| #E6E8EB primary text | #262A31 raised | 11.73:1 | Pass |
| #A0A6AE secondary text | #262A31 raised | 5.87:1 | Pass |
| #8B919A muted text | #262A31 raised | 4.54:1 | Pass |
| #121417 button text | #8CA7B8 primary button | 7.32:1 | Pass |
| #121417 button text | #A4C1D0 secondary button | 9.77:1 | Pass |
| #E0C16A accent | #121417 page | 10.55:1 | Pass |
| #65C995 success | #121417 page | 9.09:1 | Pass |
| #E4B96B warning | #121417 page | 10.06:1 | Pass |
| #F28A8A danger | #121417 page | 7.71:1 | Pass |
| #8BBCE5 info | #121417 page | 9.16:1 | Pass |

## Behavior and scope

- `ThemeMode.system` is the default for first-time installs.
- Existing saved light/dark preferences are migrated without changing the user's selection.
- Profile offers **فاتح / داكن / النظام** and remains available while signed out.
- Charts and illustrations must be reviewed per component; this app revision does not recolor user-uploaded listing photos.
- Screenshot capture for the home, listing details, and profile screens in both modes remains part of the visual QA gate before merge.
