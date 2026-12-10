# PhoneK engineering constitution

## Product invariants
- PhoneK remains a Flutter Android application with package ID com.phonek.phonek_app.
- Arabic RTL user experience and existing buyer, seller, chat, swap and merchant workflows must remain functional.
- Preserve release signing, key.properties handling, Quick APK, Full Release and the incremental updater.
- A security fix must not silently change product behavior or user-visible data contracts.

## Security principles
- Authorization is enforced by Postgres RLS or trusted server-side code, never by UI visibility alone.
- The verified authenticated identity is the source of actor identity. Never trust a caller-supplied user ID or editable user metadata for authorization.
- No service-role key, secret key, private key, provider token or signing credential may enter client code, assets, build artifacts or Git history.
- Validate all untrusted inputs at the server boundary and rate-limit abuse-sensitive operations atomically.
- Treat private contact data, verification documents, private chat media and account sessions as sensitive.

## Engineering principles
- Write a feature/security specification and threat model before implementation.
- Prefer the smallest reversible change that closes the verified risk.
- Do not add microservices, sharding, replicas or custom infrastructure without measured need.
- Keep database migrations additive, uniquely named and safe for the already-running project; never rename historical migrations.
- Pin tool and dependency versions, commit lockfiles when adding a package ecosystem, and review supply-chain changes.
- Every change needs automated tests, negative authorization tests where applicable, and a rollback note.

## Release and operations
- Do not claim production deployment based on CI or an isolated database fixture.
- Staging must be tested before production.
- A production database change requires migration-history inspection, backup/restore plan, advisor review and a verified post-deploy query.
- A production release requires monotonically increasing version metadata and verified APK signature/update manifest.
