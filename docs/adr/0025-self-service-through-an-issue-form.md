# ADR-0025: Self-service requests through an issue form that drafts the request file

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

Teams know what they need but not the request format. Writing YAML by hand
leads to rejected pull requests over details the platform could fill in. The
request file must stay the single source of truth, reviewed in a pull request.

## Options considered

1. **YAML only** – one path; hard for teams that rarely request a landing zone.
2. **A portal or service catalogue** – friendliest; another system to run, and a second source of truth unless it writes to Git.
3. **A GitHub issue form that drafts the file** – structured questions, no new system; the result is an ordinary request file on a branch.
4. **An AI assistant that drafts the file** – flexible input; its output still has to pass the same checks, and it adds a component that has to be trusted.

## Decision

Option 3. The "Landing zone request" form asks for the values; the
`lz-request-from-issue` workflow turns them into `requests/<name>.yaml` with
`tools/request_from_issue.py` (network size and region are filled in by the
platform), runs the same validation as a pull request, and either comments the
problems on the issue or pushes a branch and comments a link to open the pull
request. The pull request runs the usual checks, plan and approvals.

## Consequences

- Teams don't need to know YAML; reviewers still review a file.
- The issue body is untrusted: values pass through the environment, are checked for their shape before they become a file name, and are written as quoted YAML. Only people with write access to the repository trigger the workflow.
- The bot pushes a branch but doesn't open the pull request: GitHub would hold the checks of a pull request opened with the workflow's token until someone approves them (ADR-0018). A person opens it instead, which also makes that person the submitter.
- An AI drafter (option 4) could later fill the same form from free text; the checks would stay the same.
