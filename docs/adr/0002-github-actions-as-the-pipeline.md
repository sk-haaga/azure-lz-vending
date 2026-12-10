# ADR-0002: GitHub Actions runs the pipelines; Azure DevOps is not built

- **Status:** Accepted
- **Date:** 2026-12-10

## Context

Many Azure customers run their pipelines in Azure DevOps, others in GitHub.
The demo has to run free of charge from day one, with approvals and without
secrets, and its logic should not be locked into one CI tool. The original
plan was to keep an Azure DevOps version of every pipeline in step.

## Options considered

1. **GitHub Actions only** – free for a public repository; environments with required reviewers, OpenID Connect to Azure, issue forms for self-service; one definition to maintain.
2. **Azure DevOps only** – what many enterprise customers use; the free tier needs a parallelism request that takes days; no issue forms.
3. **Both, kept in step** – shows both tools; every change is made twice, and the second copy is only as good as its testing.

## Decision

Option 1. The pipelines stay thin: the logic is in `tools/` (Python, with
tests) and in Terraform, and the workflows call them. The Azure DevOps version
was planned and cut for time; it is not in the repository.

## Consequences

- Moving to Azure DevOps is a rewrite of the YAML, not of the logic: the same commands run in the same order.
- The concepts map one to one: GitHub environments with required reviewers become Azure DevOps environments with approvals and a branch control check; each managed identity trusts an Azure Resource Manager service connection that uses workload identity federation, instead of GitHub token subjects (ADR-0014); repository variables become a variable group.
- Self-service is GitHub-specific (issue form, ADR-0025). In Azure DevOps, or from an ITSM tool such as ServiceNow, the same result comes from a form that opens the pull request through the API.
- The demo relies on some GitHub behaviour that has no direct equivalent: checks held for approval on commits the bot pushes (ADR-0018), and labels set by the pipeline.
