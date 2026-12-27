# PhoneK private owner update gateway — implementation notes

Status: **groundwork only; not production-enabled**.

## What this change adds
- A private Storage bucket named `phonek-owner-updates`.
- An Edge Function named `phonek-owner-update` with JWT verification enabled.
- Server-side checks against the existing `app_update_policy` row: authenticated owner account, private mode, and exact registered device ID.
- The function reads `manifest.json` from the private bucket and returns short-lived (15-minute) signed URLs for the APK and patch assets.
- No direct Storage read policy is granted to `anon` or `authenticated`.

## Required release object layout
Upload the owner manifest to `manifest.json`. Upload each release asset to:
`releases/<release-tag>/<asset-filename>`

The manifest's `apkUrl`, `patchUrl`, and `patches[].url` are currently used as asset references; they must retain the GitHub release URL shape so the function can map them to the private object path. The actual downloads returned to the app are signed Supabase Storage URLs.

## Required secrets and remaining integration
- Configure `SUPABASE_SERVICE_ROLE_KEY` as an Edge Function secret. It must never enter Flutter, GitHub artifacts, or logs.
- Configure a narrowly scoped GitHub Actions secret/credential for uploading release assets to the private bucket.
- Flutter's private update path now invokes the JWT-protected Edge Function with the signed-in session and locally stored device ID; public update handling remains unchanged. A parser test covers allowed private signed URLs and rejects wrong hosts/public bucket URLs.
- Update the release workflow to upload `manifest.json`, APK, and patches to the private bucket and stop committing the owner manifest to the public repository.
- Deploy the migration and function to a staging Supabase environment, test owner/device/non-owner/anonymous/private-disabled cases, and verify signed URL expiry before production rollout.

## Important
This PR intentionally does not deploy anything to Supabase production, change the current app update client, change the existing public manifests, or publish a new APK. Until the remaining integration is complete and verified, the existing owner manifest/release assets remain publicly accessible and this PR does **not** make the current update channel private by itself.
