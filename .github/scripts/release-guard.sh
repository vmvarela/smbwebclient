#!/usr/bin/env bash
set -euo pipefail

if [ "$GITHUB_EVENT_NAME" = push ] && [ "$GITHUB_REF" = refs/heads/master ]; then
  TAG="$(cat .github/release-version)"
elif [ "$GITHUB_EVENT_NAME" = pull_request ] && [ -f .github/release-version ]; then
  TAG="$(cat .github/release-version)"
elif [ "$GITHUB_EVENT_NAME" != push ]; then
  TAG="$REHEARSAL_VERSION"
fi
if ! [[ "$TAG" =~ ^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(-rc\.(0|[1-9][0-9]*))?$ ]]; then
  if [ "$GITHUB_EVENT_NAME" = push ] && [[ "$GITHUB_REF" == refs/tags/* ]]; then
    echo "::notice::Not a release tag: $TAG"
    echo "skip=true" >> "$GITHUB_OUTPUT"
    exit 0
  fi
  echo "::error::Invalid release version: $TAG"
  exit 1
fi
echo "skip=false" >> "$GITHUB_OUTPUT"
echo "tag=$TAG" >> "$GITHUB_OUTPUT"
if [[ "$TAG" == *"-rc."* ]]; then
  echo "prerelease=true" >> "$GITHUB_OUTPUT"
else
  echo "prerelease=false" >> "$GITHUB_OUTPUT"
fi
