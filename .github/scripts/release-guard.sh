#!/usr/bin/env bash
set -euo pipefail

stable='^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'
candidate="${stable%$}-rc\\.(0|[1-9][0-9]*)$"
case "$GITHUB_EVENT_NAME" in
  pull_request) TAG="$(cat .github/prerelease-version)"; TAG="${TAG%-rc.*}" ;;
  workflow_dispatch) TAG="${REHEARSAL_VERSION:?A stable rehearsal version is required}" ;;
  push)
    if [ "$GITHUB_REF" = refs/heads/master ]; then
      TAG="$(cat .github/prerelease-version)"
      [[ "$TAG" =~ $candidate ]] || { echo "::error::Only release candidates may be triggered on master"; exit 1; }
    fi
    ;;
  *) exit 1 ;;
esac
if [[ "$TAG" =~ $stable ]]; then
  prerelease=false
elif [[ "$GITHUB_EVENT_NAME" = push && "$TAG" =~ $candidate ]]; then
  prerelease=true
else
  if [ "$GITHUB_EVENT_NAME" != push ]; then
    echo "::error::Expected a stable rehearsal version"; exit 1
  fi
  echo "skip=true" >> "$GITHUB_OUTPUT"
  exit 0
fi
printf 'skip=false\ntag=%s\nprerelease=%s\n' "$TAG" "$prerelease" >> "$GITHUB_OUTPUT"
