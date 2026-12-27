# PhoneK private owner update gateway — implementation notes

Status: **implementation in PR; not production-enabled or merged**.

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
- The Edge Function uses Supabase's platform-provided `SUPABASE_SERVICE_ROLE_KEY` environment variable; do not create a custom secret with the reserved `SUPABASE_` prefix. It must never enter Flutter, GitHub artifacts, or logs.
- Configure the GitHub Actions repository secret `SUPABASE_SERVICE_ROLE_KEY`; it is used only in server-side workflow steps and must never be added to Flutter, committed files, or build artifacts.
- A one-time `workflow_dispatch` input `owner_bootstrap=true` is required after merge to publish the bridge APK through the existing owner-only manifest path. It does not advance public `update.json`; it publishes the bridge APK to the legacy owner manifest for one upgrade only, and also seeds the private bucket with the same APK, patches, and manifest. Run it only while the database policy is `private` and after configuring the GitHub secret. After the owner phone installs that bridge build, use normal runs (`owner_bootstrap=false`) so new APKs/patches go only to private Storage.
- Flutter's private update path now invokes the JWT-protected Edge Function with the signed-in session and locally stored device ID; public update handling remains unchanged. A parser test covers allowed private signed URLs and rejects wrong hosts/public bucket URLs.
- The release workflow now has separate public/private paths: normal private runs upload the APK, patches, and manifest to the private bucket without creating public GitHub releases or committing the owner manifest. The patch builder can retrieve private base APKs for subsequent deltas.
- Deploy the migration and function to a staging Supabase environment, test owner/device/non-owner/anonymous/private-disabled cases, and verify signed URL expiry before production rollout.
- Run the new PR CI workflow, fix all failures, then execute the bootstrap release and validate the owner phone before enabling private-only releases.

## Important
This PR does not deploy anything to Supabase, change production secrets/policies, merge itself, or publish an APK. The existing 1.0.111 owner manifest and historical GitHub release assets remain public until the bridge is installed and a separately approved cleanup is performed. This PR alone does **not** make the currently installed app's update channel private.
