# Feature or security specification: [name]

## Problem
What user or security problem is being solved? Cite the observed behavior or source finding.

## Desired outcome
Describe the measurable result without prescribing implementation prematurely.

## Users and trust boundaries
List actors, roles, client/server boundaries, third-party providers and sensitive data.

## User stories and scenarios
- As a [role], I can [action] so that [outcome].

## Functional requirements
Number each requirement. Include normal, error, retry, timeout and concurrency behavior.

## Security requirements
- Authentication and authorization:
- Ownership / participant checks:
- Input validation:
- Rate limiting and abuse resistance:
- Secrets and data exposure:
- Audit logging and privacy:

## Data and API contract
List affected tables, columns, RPCs, Edge Functions, storage buckets and compatibility constraints.

## Acceptance tests
Include positive and negative tests, at least two-account cross-access tests where user data is involved, and concurrent/replay tests where relevant.

## Rollout and rollback
Specify staging sequence, production gate, monitoring, rollback and data-repair plan.

## Out of scope
List changes that are deliberately not included.
