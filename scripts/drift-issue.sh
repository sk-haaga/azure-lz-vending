#!/usr/bin/env bash
# Opens, updates or closes the GitHub issue "Drift: <target>" from a
# Terraform plan (JSON). Used by the nightly lz-lifecycle workflow.
#   Drift   = the plan would change resources: Azure no longer matches Git,
#             or a merged change was never applied.
#   No drift = an open issue for the target is closed.
# Usage: scripts/drift-issue.sh <target> <plan.json> <run url>
set -euo pipefail

target="$1"; plan_json="$2"; run_url="$3"
title="Drift: $target"
today="$(date -u +%F)"

jq -r '.resource_changes[]? | select(.change.actions != ["no-op"] and .change.actions != ["read"])
       | "\(.change.actions | join("+"))  \(.address)"' "$plan_json" > drift.txt
count=$(wc -l < drift.txt | tr -d ' ')

gh label create drift --color B60205 --description "Azure differs from Git" --force >/dev/null
existing=$(gh issue list --label drift --state open --limit 100 --json number,title \
  --jq ".[] | select(.title == \"$title\") | .number" | head -1)

if [ "$count" -gt 0 ]; then
  {
    echo "The nightly plan of \`$target\` would change $count resource(s), so Azure no longer matches Git."
    echo
    echo '```'
    cat drift.txt
    echo '```'
    echo
    echo "Last checked $today: [plan]($run_url)."
    echo
    echo "**What to do:** if the change in Azure was a mistake, run the apply pipeline for \`$target\` to put"
    echo "Git's version back. If it should stay, change the code or request in a pull request so Git says the same."
    echo "This issue closes itself after the first night without drift."
  } > drift.md
  if [ -n "$existing" ]; then
    gh issue edit "$existing" --body-file drift.md >/dev/null
    echo "Drift on $target: updated issue #$existing"
  else
    gh issue create --title "$title" --label drift --body-file drift.md
  fi
  echo "::warning title=Drift::$target: $count resource(s) differ from Git"
else
  if [ -n "$existing" ]; then
    gh issue close "$existing" --comment "No drift on $today: Azure matches Git again ([plan]($run_url))."
  fi
  echo "No drift on $target"
fi
