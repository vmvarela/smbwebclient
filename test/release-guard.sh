#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
guard="$root/.github/scripts/release-guard.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
mkdir .github
export GITHUB_OUTPUT="$tmp/output"
export REHEARSAL_VERSION=v4.0.0

check() {
  : > "$GITHUB_OUTPUT"
  GITHUB_EVENT_NAME="$1" GITHUB_REF="$2" TAG="$3" bash "$guard"
  [ "$(cat "$GITHUB_OUTPUT")" = "$4" ]
}

stable=$'skip=false\ntag=v4.0.0\nprerelease=false'
candidate=$'skip=false\ntag=v4.0.0-rc.2\nprerelease=true'
check workflow_dispatch refs/heads/master master "$stable"
printf '%s\n' v4.0.0-rc.2 > .github/prerelease-version
check pull_request refs/pull/42/merge merge "$stable"
check push refs/tags/v4.0.0 v4.0.0 "$stable"
check push refs/tags/v4.0.0-rc.2 v4.0.0-rc.2 "$candidate"
check push refs/heads/master master "$candidate"
for version in v4.0.0 'v4.0.0-rc.2; invalid' v04.0.0-rc.2 v4.0.0-rc.02; do
  printf '%s\n' "$version" > .github/prerelease-version
  if GITHUB_EVENT_NAME=push GITHUB_REF=refs/heads/master TAG=master bash "$guard"; then exit 1; fi
done
if REHEARSAL_VERSION=v4.0.0-rc.2 GITHUB_EVENT_NAME=workflow_dispatch GITHUB_REF=refs/heads/master bash "$guard"; then exit 1; fi
check push refs/tags/vinvalid vinvalid 'skip=true'
check push refs/tags/v04.0.0 v04.0.0 'skip=true'

# Exercise the CI gate without querying GitHub or waiting on wall time.
git init -q
git -c user.name=test -c user.email=test@example.invalid commit --allow-empty -qm initial
git update-ref refs/remotes/origin/master HEAD
export EXPECTED_SHA="$(git rev-parse HEAD)" GITHUB_REPOSITORY=vmvarela/smbwebclient
mkdir bin
cat > bin/gh <<'MOCK'
#!/usr/bin/env bash
set -eu
[[ "$*" == *"actions/workflows/ci.yml/runs"* ]]
[[ "$*" == *"head_sha=$EXPECTED_SHA"* ]]
[[ "$*" == *"branch=master"*"event=push"* ]]
echo "$CI_RESULT"
MOCK
printf '#!/bin/sh\nexit 0\n' > bin/sleep
chmod +x bin/*
export PATH="$tmp/bin:$PATH"
CI_RESULT=success bash "$root/.github/scripts/release-ci.sh"
for CI_RESULT in failure cancelled pending; do
  export CI_RESULT
  if bash "$root/.github/scripts/release-ci.sh"; then exit 1; fi
done
git -c user.name=test -c user.email=test@example.invalid commit --allow-empty -qm unmerged
if CI_RESULT=success bash "$root/.github/scripts/release-ci.sh"; then exit 1; fi
echo "Release guard tests PASS"
