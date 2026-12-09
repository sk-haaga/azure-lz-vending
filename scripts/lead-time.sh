#!/usr/bin/env bash
# Lead time of each landing zone, from GitHub's own records: the pull request
# that added its request (opened, merged) and the first successful apply job
# for it after the merge.
#   review        = opened -> merged
#   provisioning  = merged -> applied (includes waiting for the approval)
#   lead time     = opened -> applied
# Run in an up-to-date clone of the repository, with gh signed in.
# Usage: scripts/lead-time.sh
set -euo pipefail

repo=$(gh repo view --json nameWithOwner --jq .nameWithOwner)
secs() { date -d "$1" +%s; }
span() { local s=$(( $2 - $1 )); printf '%dh %02dm' $(( s / 3600 )) $(( (s % 3600) / 60 )); }

runs=$(gh run list --repo "$repo" --workflow lz-apply.yml --status success --limit 200 \
  --json databaseId,createdAt --jq 'sort_by(.createdAt)')

echo "| Landing zone | Pull request | Opened | Review | Provisioning | Lead time |"
echo "| --- | --- | --- | --- | --- | --- |"
for file in requests/*.y*ml requests/archive/*.y*ml; do
  [ -e "$file" ] || continue
  name=$(basename "$file"); name="${name%.yaml}"; name="${name%.yml}"
  sha=$(git log --diff-filter=A --format=%H --reverse -- "requests/$name.yaml" "requests/$name.yml" | head -1)
  [ -n "$sha" ] || continue
  pr=$(gh api "repos/$repo/commits/$sha/pulls" --jq '.[0] // empty | "\(.number) \(.created_at) \(.merged_at)"')
  [ -n "$pr" ] || { echo "| \`$name\` | (no pull request) | | | | |"; continue; }
  read -r number opened merged <<<"$pr"

  applied=""
  # jq.exe on Windows ends lines with CRLF; the CR would end up in the URL.
  for id in $(jq -r --arg m "$merged" '.[] | select(.createdAt >= $m) | .databaseId' <<<"$runs" | tr -d '\r'); do
    applied=$(gh run view "$id" --repo "$repo" --json jobs \
      --jq ".jobs[] | select(.name == \"apply ($name)\" and .conclusion == \"success\") | .completedAt" | head -1)
    [ -n "$applied" ] && break
  done

  o=$(secs "$opened"); m=$(secs "$merged")
  if [ -n "$applied" ]; then
    a=$(secs "$applied")
    echo "| \`$name\` | #$number | ${opened%T*} | $(span "$o" "$m") | $(span "$m" "$a") | **$(span "$o" "$a")** |"
  else
    echo "| \`$name\` | #$number | ${opened%T*} | $(span "$o" "$m") | not applied yet | |"
  fi
done
