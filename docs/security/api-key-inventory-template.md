# PhoneK API key and secret inventory

Never put secret values in this file. Record references to the secret manager only.

| Secret / key name | Environment | Consumer | Privilege | Stored in | Owner | Last rotated | Rotation / revoke procedure |
|---|---|---|---|---|---|---|---|
| SUPABASE_URL | staging / production | Flutter client and Edge Functions | public project endpoint | build config / Supabase | TBD | TBD | verify project endpoint |
| SUPABASE_PUBLISHABLE_KEY | staging / production | Flutter client | publishable client key; RLS required | client build config | TBD | TBD | rotate through Supabase key management |
| SUPABASE_SERVICE_ROLE_KEY | staging / production | trusted Edge Functions only | privileged database access | Supabase Edge Function secrets | TBD | TBD | rotate/revoke in Supabase; redeploy consumers |
| PHONE_OTP_SECRET | staging / production | phone-otp Edge Function | HMAC-style keyed hashing secret | Supabase Edge Function secrets | TBD | TBD | replace secret and invalidate old quota hashes as planned |
| WHATSAPP_ACCESS_TOKEN | staging / production | phone-otp Edge Function | WhatsApp message send | Supabase Edge Function secrets | TBD | TBD | revoke and issue a new provider token |
| FIREBASE_PRIVATE_KEY | staging / production | push Edge Function only | FCM service account | Supabase Edge Function secrets | TBD | TBD | rotate service account key and redeploy |
| ANDROID_KEYSTORE_BASE64 | release | GitHub Actions release jobs | APK signing | GitHub Actions secrets | TBD | TBD | replace only with a coordinated signing-key migration |

## Rules
- Do not paste secret values into issues, PR descriptions, chat, logs or this inventory.
- A value found in Git history is considered compromised until proven otherwise; rotate it even if the file was later deleted.
- Client publishable keys are not secrets, but they must never be treated as authorization.
- Never expose service-role keys, secret keys, Firebase private keys, WhatsApp tokens or signing credentials in the APK or web bundle.
