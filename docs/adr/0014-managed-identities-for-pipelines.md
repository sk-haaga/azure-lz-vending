# ADR-0014: User-assigned managed identities for pipeline sign-in

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

Pipelines must sign in to Azure without stored secrets. The demo subscription
lives in a directory where the operator has no Microsoft Entra admin role, so
creating app registrations or granting Microsoft Graph consent may be blocked.

## Options considered

1. **App registration with a client secret** – simple; a secret to store, rotate and leak.
2. **App registration with federated credentials** – no secret; needs rights to create app registrations.
3. **User-assigned managed identity with federated credentials** – no secret; needs only rights on the subscription.

## Decision

Use three user-assigned managed identities (`plan`, `apply`, `platform`),
each trusting only specific GitHub OIDC token subjects (pull requests or
`main` for plan; the protected `production` and `platform` environments for
the writers).

## Consequences

- No secrets anywhere; nothing to rotate.
- The identities live inside the subscription they manage; deleting the subscription deletes them.
- Microsoft Graph permissions (for example looking up group names) are not available, so request validation checks group object IDs by format only.
- Subjects use GitHub's immutable format, which includes the numeric owner and
  repository IDs. If the repository or account is deleted and the name reused,
  the new repository gets new IDs and cannot sign in with these identities.
