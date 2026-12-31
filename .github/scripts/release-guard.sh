#!/usr/bin/env bash
set -euo pipefail

if [ "${GITHUB_EVENT_NAME}" != "push" ]; then
  echo "skip=false" >> "$GITHUB_OUTPUT"
  exit 0
fi
if [ "$GITHUB_REF" = "refs/heads/master" ]; then
  TAG="$(cat .github/prerelease-version)"
  if ! [[ "$TAG" =~ ^v[0-9]+\.[0-9]+\.[0-9]+-rc\.[0-9]+$ ]]; then
    echo "::error::Only release candidate tags are allowed in .github/prerelease-version"
    exit 1
  fi
fi
if ! [[ "$TAG" =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-rc\.[0-9]+)?$ ]]; then
  echo "::notice::Tag '$TAG' is not a release tag (^v\\d+\\.\\d+\\.\\d+(-rc\\.\\d+)?$); skipping"
  echo "skip=true" >> "$GITHUB_OUTPUT"
  exit 0
fi
echo "skip=false" >> "$GITHUB_OUTPUT"
echo "tag=$TAG" >> "$GITHUB_OUTPUT"
if [[ "$TAG" == *"-rc."* ]]; then
  echo "prerelease=true" >> "$GITHUB_OUTPUT"
else
  echo "prerelease=false" >> "$GITHUB_OUTPUT"
fi
