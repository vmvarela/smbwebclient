#!/usr/bin/env bash
set -euo pipefail

guard="$(cd "$(dirname "$0")/.." && pwd)/.github/scripts/release-guard.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
mkdir .github
export GITHUB_OUTPUT="$tmp/output"

check() {
  : > "$GITHUB_OUTPUT"
  REHEARSAL_VERSION="$3" GITHUB_EVENT_NAME="$1" GITHUB_REF="$2" TAG="$3" bash "$guard"
  [ "$(cat "$GITHUB_OUTPUT")" = "$4" ]
}

check workflow_dispatch refs/heads/master v4.0.0 $'skip=false\ntag=v4.0.0\nprerelease=false'
check pull_request refs/pull/42/merge v4.0.0-rc.3 $'skip=false\ntag=v4.0.0-rc.3\nprerelease=true'
check push refs/tags/v4.0.0 v4.0.0 $'skip=false\ntag=v4.0.0\nprerelease=false'
check push refs/tags/v4.0.0-rc.2 v4.0.0-rc.2 $'skip=false\ntag=v4.0.0-rc.2\nprerelease=true'
printf '%s\n' v4.0.0-rc.2 > .github/release-version
check push refs/heads/master master $'skip=false\ntag=v4.0.0-rc.2\nprerelease=true'
check pull_request refs/pull/42/merge v4.0.0 $'skip=false\ntag=v4.0.0-rc.2\nprerelease=true'
printf '%s\n' v4.0.0 > .github/release-version
check push refs/heads/master master $'skip=false\ntag=v4.0.0\nprerelease=false'
printf '%s\n' 'v4.0.0-rc.2; invalid' > .github/release-version
if GITHUB_EVENT_NAME=push GITHUB_REF=refs/heads/master TAG=master bash "$guard"; then
  exit 1
fi
check push refs/tags/vinvalid vinvalid 'skip=true'
check push refs/tags/v04.0.0 v04.0.0 'skip=true'
if REHEARSAL_VERSION=invalid GITHUB_EVENT_NAME=workflow_dispatch GITHUB_REF=refs/heads/master bash "$guard"; then
  exit 1
fi
