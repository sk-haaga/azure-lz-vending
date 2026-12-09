# ADR-0021: Images are scanned before they reach the registry and deployed by digest

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

Every customer installation runs the same image. A vulnerable or untested
image in the registry would spread to all of them, and a mutable tag can
point at a different image tomorrow than the one that was reviewed today.

## Options considered

1. **Push, then scan in the registry** (Defender for Containers) – continuous findings for images already stored; nothing stops a bad image from being pulled first.
2. **Scan in the pipeline, push only what passed** – the registry holds only scanned images; findings published after the push need a second control.
3. **Deploy by tag** – readable; the tag can be moved, so what runs isn't provably what was scanned.
4. **Deploy by digest** – immutable; less readable, so the tag is kept alongside for people.

## Decision

The team pipeline tests, builds and scans the image with Trivy and fails on
fixable HIGH or CRITICAL vulnerabilities and on HIGH or CRITICAL
misconfigurations in the rendered Helm chart. Only on `main`, a second job
loads that same image (it never rebuilds) and pushes it with the landing
zone's deployment identity. Installations reference the image by digest.

## Consequences

- The registry contains only images that passed the gate when they were built.
- Vulnerabilities published later are not caught by this gate; production adds
  registry scanning (Defender for Containers) and a scheduled rescan.
- The push needs only AcrPush: the identity exchanges its Entra ID token for a
  registry token and never reads the registry's Azure resource.
- The pipeline signs in through the GitHub environment `lz-legacy-dev`, which
  the identity's federated credential trusts; deployments from `main` only.
- Promotion is a pull request: after the push, the pipeline proposes the new
  digest for an installation in `gitops/`, and merging it is the deployment.
  Pull requests opened with the pipeline's token don't start other workflows,
  so these carry no checks of their own; the image was checked before push.
- Unsigned images: production adds signing (Notation or cosign) and an
  admission check, so the cluster can verify provenance, not only the registry.
