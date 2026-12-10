# ADR-0003: A request file in Git is the source of truth for each landing zone

- **Status:** Accepted
- **Date:** 2026-12-10

## Context

A landing zone is asked for by a team, checked by the platform team, approved
by someone accountable, built, changed over the years and finally retired.
Each step needs a record: who asked for what, who approved it, what was built,
and what it looks like now. Whatever holds that record drives the vending
pipeline.

## Options considered

1. **A portal or ITSM form that calls the pipeline directly** – familiar to teams; the request lives in the ticket, the result in Azure, and nothing ties a later change to the original request.
2. **A database or vending API** – easy to query and to build a portal on; another service to run, secure and back up, and its own change history to build.
3. **One YAML file per landing zone in Git** – reviewed in a pull request, versioned, and the same input to every plan; teams need to work with Git.

## Decision

Option 3. Each landing zone is `requests/<name>.yaml`, checked against
`tools/schema/request.schema.json` and the platform's rules in
`tools/validate.py`. Every change, including retirement (ADR-0023), is a pull
request, and the apply pipeline only builds what is merged to `main`.

## Consequences

- The record is `git log`: who asked, who reviewed, which plan was approved, when it was applied.
- Rolling back a change is reverting a commit; the drift check (ADR-0024) compares Azure with these files every night.
- The file name is the landing zone's name and its state key (ADR-0004), so names are unique by construction.
- Teams that don't know YAML use the issue form, which drafts the file (ADR-0025). An ITSM tool can do the same through the GitHub API, so the file stays the single source of truth whichever front end is used.
- Reporting across landing zones means reading files: `docs/inventory.md` is generated from them (`tools/inventory.py`).
