#!/bin/sh
# Test-image entrypoint: create the e2e users, set their SMB passwords from
# the environment, then run smbd in the foreground. The e2e readiness probe
# is a plain TCP connect to port 445.
set -eu

for user in alice bob carol; do
  id "$user" >/dev/null 2>&1 || useradd -M -s /usr/sbin/nologin "$user"
done

printf '%s\n%s\n' "${ALICE_PASSWORD:-alice-testpass}" "${ALICE_PASSWORD:-alice-testpass}" \
  | smbpasswd -s -a alice >/dev/null
printf '%s\n%s\n' "${BOB_PASSWORD:-bob-testpass}" "${BOB_PASSWORD:-bob-testpass}" \
  | smbpasswd -s -a bob >/dev/null
printf '%s\n%s\n' "${CAROL_PASSWORD:-carol-testpass}" "${CAROL_PASSWORD:-carol-testpass}" \
  | smbpasswd -s -a carol >/dev/null

# smbd -F cannot be PID 1 (its setsid call fails), and smbd -i serves a
# single connection then exits. Keep this shell as PID 1 and wait on smbd.
smbd -F &
wait $!
