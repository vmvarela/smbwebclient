#!/usr/bin/env bash
set -euo pipefail

commit="$(git rev-parse HEAD)"
git merge-base --is-ancestor "$commit" origin/master || {
  echo "::error::Release commit must be in master"; exit 1
}
for attempt in {1..30}; do
  result="$(gh api --method GET "repos/$GITHUB_REPOSITORY/actions/workflows/ci.yml/runs" \
    -f head_sha="$commit" -f branch=master -f event=push -F per_page=1 \
    --jq '.workflow_runs[0] | if .status == "completed" then .conclusion else "pending" end')"
  case "$result" in
    success) echo "CI passed for $commit"; exit 0 ;;
    pending) sleep 20 ;;
    *) echo "::error::CI for $commit concluded: $result"; exit 1 ;;
  esac
done
echo "::error::No successful master CI for $commit"
exit 1
