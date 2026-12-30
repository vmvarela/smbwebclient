#!/usr/bin/env bash
# End-to-end suite against a disposable Samba container and a local server.
# Dependencies: bash, curl, docker, plus sha256sum/shasum.
# Synthetic credentials come from env vars (defaults are obvious test values).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP=""
CID=""
VOL=""
SERVER_PID=""
SERVER_BIN=""
BASE=""
PORT=""
TOKEN=""
SMB_PORT=""

cleanup() {
  set +e
  if [ -n "${SERVER_PID:-}" ]; then
    kill "$SERVER_PID" 2>/dev/null || true
    wait "$SERVER_PID" 2>/dev/null || true
  fi
  if [ -n "${CID:-}" ]; then
    docker rm -f "$CID" >/dev/null 2>&1 || true
  fi
  if [ -n "${VOL:-}" ]; then
    docker volume rm "$VOL" >/dev/null 2>&1 || true
  fi
  if [ -n "${TMP:-}" ] && [ -d "$TMP" ]; then
    rm -rf -- "$TMP" || true
  fi
}
trap cleanup EXIT
trap 'exit 130' INT TERM

PASS_COUNT=0
FAIL_COUNT=0
SKIP_COUNT=0

pass() {
  PASS_COUNT=$((PASS_COUNT + 1))
  if [ -n "${2:-}" ]; then
    echo "PASS $1 — $2"
  else
    echo "PASS $1"
  fi
}
fail() {
  FAIL_COUNT=$((FAIL_COUNT + 1))
  if [ -n "${2:-}" ]; then
    echo "FAIL $1 — $2"
  else
    echo "FAIL $1"
  fi
}
skip() {
  SKIP_COUNT=$((SKIP_COUNT + 1))
  if [ -n "${2:-}" ]; then
    echo "SKIP $1 — $2"
  else
    echo "SKIP $1"
  fi
}

fatal() {
  echo "FATAL: $*" >&2
  exit 2
}

sha256_file() {
  if command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$1" | cut -d' ' -f1
  else
    sha256sum "$1" | cut -d' ' -f1
  fi
}

json_escape() {
  printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'
}

json_string() {
  # $1 key, $2 json body (first match)
  printf '%s' "$2" | sed -n 's/.*"'"$1"'":"\([^"]*\)".*/\1/p' | head -n1
}

json_num() {
  # $1 key, $2 json body (first match)
  printf '%s' "$2" | sed -n 's/.*"'"$1"'":\([0-9][0-9]*\).*/\1/p' | head -n1
}

trash_entry() {
  # $1 body, $2 id -> the compact entry object containing that id
  printf '%s' "$1" | grep -o '{"id":"'"$2"'"[^}]*}' | head -n1
}

call() {
  # call METHOD PATH TOKEN [JSON_BODY] -> HTTP_CODE, HTTP_BODY
  local method=$1 path=$2 token=${3:-} data=${4:-}
  local args=(-sS --noproxy '*' -o "$TMP/http.body" -w '%{http_code}' -X "$method")
  if [ -n "$token" ]; then
    args+=(-H "Authorization: Bearer $token")
  fi
  if [ -n "$data" ]; then
    args+=(-H 'Content-Type: application/json' --data-binary "$data")
  fi
  HTTP_CODE=$(curl "${args[@]}" "$BASE$path" 2>"$TMP/curl.err") || HTTP_CODE="000"
  HTTP_BODY=$(cat "$TMP/http.body" 2>/dev/null || true)
}

upload() {
  # upload SHARE PATH NAME LOCAL_FILE -> HTTP_CODE, HTTP_BODY
  local share=$1 path=$2 name=$3 file=$4
  HTTP_CODE=$(curl -sS --noproxy '*' -o "$TMP/http.body" -w '%{http_code}' \
    -X POST -H "Authorization: Bearer $TOKEN" \
    --data-binary "@$file" \
    "$BASE/api/upload?share=$share&path=$path&name=$name" 2>"$TMP/curl.err") || HTTP_CODE="000"
  HTTP_BODY=$(cat "$TMP/http.body" 2>/dev/null || true)
}

download() {
  # download SHARE PATH LOCAL_OUT -> HTTP_CODE
  local share=$1 path=$2 out=$3
  HTTP_CODE=$(curl -sS --noproxy '*' -o "$out" -w '%{http_code}' \
    -H "Authorization: Bearer $TOKEN" \
    "$BASE/api/download?share=$share&path=$path" 2>"$TMP/curl.err") || HTTP_CODE="000"
}

do_login() {
  local u p body
  u=$(json_escape "$E2E_USER")
  p=$(json_escape "$E2E_PASS")
  body="{\"server\":\"$SMB_SERVER\",\"domain\":\"\",\"user\":\"$u\",\"password\":\"$p\"}"
  call POST /api/login "" "$body"
  if [ "$HTTP_CODE" != "200" ]; then
    return 1
  fi
  TOKEN=$(json_string token "$HTTP_BODY")
  [ -n "$TOKEN" ]
}

api_mkdir() {
  # api_mkdir SHARE PATH -> HTTP_CODE
  call POST /api/mkdir "$TOKEN" "{\"share\":\"$1\",\"path\":\"$2\"}"
}

start_copy() {
  # start_copy FROM_SHARE FROM_PATH TO_SHARE TO_PATH -> COPY_CODE, COPY_ID
  local body
  body=$(printf '{"from_share":"%s","from_path":"%s","to_share":"%s","to_path":"%s"}' "$1" "$2" "$3" "$4")
  call POST /api/copy "$TOKEN" "$body"
  COPY_CODE=$HTTP_CODE
  COPY_ID=$(json_string job_id "$HTTP_BODY")
}

wait_job() {
  # wait_job TOKEN ID TIMEOUT -> JOB_STATE (terminal) or return 1
  local tok=$1 id=$2 timeout=${3:-60} deadline now
  deadline=$(( $(date +%s) + timeout ))
  JOB_STATE=""
  while :; do
    call GET "/api/jobs?id=$id" "$tok"
    if [ "$HTTP_CODE" = "200" ]; then
      JOB_STATE=$(json_string state "$HTTP_BODY")
      case "$JOB_STATE" in
        done|error|cancelled)
          JOB_BODY=$HTTP_BODY
          return 0
          ;;
      esac
    elif [ "$HTTP_CODE" = "401" ] || [ "$HTTP_CODE" = "404" ]; then
      return 1
    fi
    now=$(date +%s)
    if [ "$now" -ge "$deadline" ]; then
      return 1
    fi
    sleep 0.1
  done
}

container_sh() {
  docker exec "$CID" sh -c "$1"
}

container_staging() {
  # container_staging SHARE -> any residual copy staging under that share
  docker exec "$CID" sh -c "find /shares/$1 -name '.smbwebclient-copy-*' -print -quit" 2>/dev/null || true
}

api_has_copy_name() {
  # $1 = /api/list body
  printf '%s' "$1" | grep -Fq '"name":".smbwebclient-copy-'
}

api_list_has_name() {
  # $1 = /api/list body, $2 = exact name
  printf '%s' "$1" | grep -Fq '"name":"'"$2"'"'
}

# ── Environment and fixtures ────────────────────────────────────────────────
if [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]; then
  echo "Usage: test/e2e.sh (SMBWEBCLIENT_E2E_SLOW=1 enables S8)"
  exit 0
fi

E2E_USER="${SMB_E2E_USER:-${E2E_USER:-alice}}"
E2E_PASS="${SMB_E2E_PASS:-${E2E_PASS:-testpass}}"
SMB_IMAGE="${SMB_E2E_IMAGE:-smbwebclient-test-samba:bookworm-local}"
if [ "$E2E_USER" != "alice" ] && [ "$E2E_USER" != "bob" ] && [ "$E2E_USER" != "carol" ]; then
  fatal "SMB_E2E_USER debe ser alice, bob o carol (usuarios del entrypoint de la imagen)"
fi

if ! docker image inspect "$SMB_IMAGE" >/dev/null 2>&1; then
  fatal "falta la imagen local '$SMB_IMAGE'"
fi
command -v curl >/dev/null 2>&1 || fatal "falta curl"

TMP="$(mktemp -d "${TMPDIR:-/tmp}/smbwebclient-e2e.XXXXXX")" || fatal "mktemp fallo"

# Build or reuse the local server binary.
if [ -n "${SMBWEBCLIENT_E2E_BIN:-}" ]; then
  SERVER_BIN="$SMBWEBCLIENT_E2E_BIN"
else
  (cd "$ROOT" && zig build) || fatal "zig build fallo"
  SERVER_BIN="$ROOT/zig-out/bin/smbwebclient"
fi
[ -x "$SERVER_BIN" ] || fatal "binario servidor no ejecutable: $SERVER_BIN"

# Disposable Samba container (synthetic users from env; no force user root).
smb_conf="$TMP/smb.conf"
cat >"$smb_conf" <<'EOF'
[global]
   workgroup = WORKGROUP
   server role = standalone server
   security = user
   map to guest = never
   smb ports = 445
   server min protocol = SMB2_10
   log file = /var/log/samba/log.%m
   max log size = 1000
   logging = file

[src]
   path = /shares/src
   browseable = yes
   read only = no
   guest ok = no
   valid users = alice, bob, carol
   create mask = 0666
   directory mask = 0777
   vfs objects =

[dst]
   path = /shares/dst
   browseable = yes
   read only = no
   guest ok = no
   valid users = alice, bob, carol
   create mask = 0666
   directory mask = 0777
   vfs objects =
EOF

VOL="smbwebclient-e2e-vol-$$-$RANDOM"
CNAME="smbwebclient-e2e-$$-$RANDOM"
docker volume create "$VOL" >/dev/null || fatal "docker volume create fallo"
docker run --rm -v "$VOL:/shares" --entrypoint sh "$SMB_IMAGE" \
  -c 'mkdir -p /shares/src /shares/dst && chmod 0777 /shares/src /shares/dst' \
  >/dev/null || fatal "no se pudieron preparar los shares"

alice_pw="alice-testpass"
bob_pw="bob-testpass"
carol_pw="carol-testpass"
case "$E2E_USER" in
  alice) alice_pw="$E2E_PASS" ;;
  bob) bob_pw="$E2E_PASS" ;;
  carol) carol_pw="$E2E_PASS" ;;
esac
CID=$(docker run -d --name "$CNAME" \
  -e ALICE_PASSWORD="$alice_pw" \
  -e BOB_PASSWORD="$bob_pw" \
  -e CAROL_PASSWORD="$carol_pw" \
  -v "$smb_conf:/etc/samba/smb.conf:ro" \
  -v "$VOL:/shares" \
  -p 127.0.0.1::445 \
  "$SMB_IMAGE") || fatal "docker run samba fallo"
published=$(docker port "$CID" 445/tcp | head -n1)
SMB_PORT="${published##*:}"
[ -n "$SMB_PORT" ] || fatal "no se pudo obtener el puerto SMB publicado"
SMB_SERVER="127.0.0.1:$SMB_PORT"

ready=0
deadline=$(( $(date +%s) + 40 ))
while [ "$(date +%s)" -lt "$deadline" ]; do
  # Probe inside the container: the published port accepts TCP at the Docker
  # proxy before smbd is listening, which makes the first login fail.
  if docker exec "$CID" bash -c 'exec 3<>/dev/tcp/127.0.0.1/445' 2>/dev/null; then
    ready=1
    break
  fi
  sleep 0.2
done
[ "$ready" = "1" ] || fatal "Samba no arrancó a tiempo (logs: docker logs $CID)"
sleep 0.2

# Local server on an ephemeral loopback port.
PORT="${SMBWEBCLIENT_E2E_PORT:-}"
if [ -z "$PORT" ]; then
  i=0
  while [ "$i" -lt 20 ]; do
    candidate=$((20000 + RANDOM % 40000))
    if ! (exec 3<>"/dev/tcp/127.0.0.1/$candidate") 2>/dev/null; then
      PORT="$candidate"
      break
    fi
    i=$((i + 1))
  done
fi
[ -n "$PORT" ] || fatal "no hay puerto libre para el servidor"
BASE="http://127.0.0.1:$PORT"
SMBWEBCLIENT_PORT="$PORT" "$SERVER_BIN" serve >"$TMP/server.log" 2>&1 &
SERVER_PID=$!
server_ok=0
deadline=$(( $(date +%s) + 10 ))
while [ "$(date +%s)" -lt "$deadline" ]; do
  code=$(curl -sS --noproxy '*' -o /dev/null -w '%{http_code}' "$BASE/" 2>/dev/null || true)
  if [ "$code" = "200" ]; then
    server_ok=1
    break
  fi
  sleep 0.1
done
if [ "$server_ok" != "1" ]; then
  cat "$TMP/server.log" >&2 || true
  fatal "servidor zig no respondió en $BASE"
fi

# ── Scenarios ───────────────────────────────────────────────────────────────

s0_regression() {
  local local_f="$TMP/s0-file.txt" dl="$TMP/s0-download.txt" id id2
  if ! do_login; then
    fail S0 "login HTTP $HTTP_CODE"
    return
  fi
  if ! printf '%s' "$HTTP_BODY" | grep -Fq '"name":"src"' ||
     ! printf '%s' "$HTTP_BODY" | grep -Fq '"name":"dst"'; then
    fail S0 "login no enumera src/dst"
    return
  fi
  printf 's0 regression payload\n' >"$local_f"
  upload src "" s0-file.txt "$local_f"
  if [ "$HTTP_CODE" != "200" ]; then
    fail S0 "upload HTTP $HTTP_CODE"
    return
  fi
  download src s0-file.txt "$dl"
  if [ "$HTTP_CODE" != "200" ] || [ "$(sha256_file "$local_f")" != "$(sha256_file "$dl")" ]; then
    fail S0 "download HTTP $HTTP_CODE o hash distinto"
    return
  fi
  call POST /api/delete "$TOKEN" '{"share":"src","path":"s0-file.txt"}'
  if [ "$HTTP_CODE" != "200" ]; then
    fail S0 "delete HTTP $HTTP_CODE"
    return
  fi
  id=$(json_string id "$HTTP_BODY")
  [ -n "$id" ] || { fail S0 "delete sin id"; return; }

  call GET "/api/trash?share=src" "$TOKEN"
  if [ "$HTTP_CODE" != "200" ] || [ -z "$(trash_entry "$HTTP_BODY" "$id")" ]; then
    fail S0 "trash no contiene el id borrado"
    return
  fi
  call POST /api/trash/restore "$TOKEN" "{\"share\":\"src\",\"id\":\"$id\"}"
  if [ "$HTTP_CODE" != "200" ]; then
    fail S0 "restore HTTP $HTTP_CODE"
    return
  fi
  call GET "/api/list?share=src&path=" "$TOKEN"
  if [ "$HTTP_CODE" != "200" ] || ! api_list_has_name "$HTTP_BODY" "s0-file.txt"; then
    fail S0 "fichero no reaparece tras restore"
    return
  fi
  call POST /api/delete "$TOKEN" '{"share":"src","path":"s0-file.txt"}'
  id2=$(json_string id "$HTTP_BODY")
  if [ "$HTTP_CODE" != "200" ] || [ -z "$id2" ]; then
    fail S0 "segundo delete HTTP $HTTP_CODE"
    return
  fi
  call POST /api/trash/purge "$TOKEN" "{\"share\":\"src\",\"id\":\"$id2\"}"
  if [ "$HTTP_CODE" != "200" ]; then
    fail S0 "purge HTTP $HTTP_CODE"
    return
  fi
  call GET "/api/trash?share=src" "$TOKEN"
  if [ "$HTTP_CODE" != "200" ] || [ -n "$(trash_entry "$HTTP_BODY" "$id2")" ]; then
    fail S0 "entrada sigue en papelera tras purge"
    return
  fi
  call POST /api/logout "$TOKEN" '{}'
  if [ "$HTTP_CODE" != "200" ]; then
    fail S0 "logout HTTP $HTTP_CODE"
    return
  fi
  call GET "/api/list?share=src&path=" "$TOKEN"
  if [ "$HTTP_CODE" != "401" ]; then
    fail S0 "list tras logout HTTP $HTTP_CODE (esperado 401)"
    return
  fi
  pass S0
}

s1_copy_file() {
  local src="$TMP/s1-src.bin" dst="$TMP/s1-dst.bin"
  if ! do_login; then
    fail S1 "login HTTP $HTTP_CODE"
    return
  fi
  dd if=/dev/urandom of="$src" bs=1024 count=64 2>/dev/null || { fail S1 "dd fallo"; return; }
  upload src "" s1-src.bin "$src"
  if [ "$HTTP_CODE" != "200" ]; then
    fail S1 "upload HTTP $HTTP_CODE"
    return
  fi
  start_copy src s1-src.bin dst s1-dst.bin
  if [ "$COPY_CODE" != "202" ] || [ -z "$COPY_ID" ]; then
    fail S1 "copy HTTP $COPY_CODE"
    return
  fi
  if ! wait_job "$TOKEN" "$COPY_ID" 30; then
    fail S1 "job timeout/consulta fallo"
    return
  fi
  if [ "$JOB_STATE" != "done" ]; then
    fail S1 "job estado $JOB_STATE"
    return
  fi
  download dst s1-dst.bin "$dst"
  if [ "$HTTP_CODE" != "200" ] || [ "$(sha256_file "$src")" != "$(sha256_file "$dst")" ]; then
    fail S1 "hash destino distinto o download HTTP $HTTP_CODE"
    return
  fi
  pass S1
}

s2_copy_dir() {
  local a="$TMP/s2-a.bin" b="$TMP/s2-b.txt" da="$TMP/s2-da.bin" db="$TMP/s2-db.txt"
  local residual api_res
  if ! do_login; then
    fail S2 "login HTTP $HTTP_CODE"
    return
  fi
  dd if=/dev/urandom of="$a" bs=1024 count=64 2>/dev/null || { fail S2 "dd fallo"; return; }
  printf 's2 second file\n' >"$b"
  api_mkdir src s2-src
  if [ "$HTTP_CODE" != "200" ]; then fail S2 "mkdir s2-src HTTP $HTTP_CODE"; return; fi
  api_mkdir src s2-src/sub
  if [ "$HTTP_CODE" != "200" ]; then fail S2 "mkdir s2-src/sub HTTP $HTTP_CODE"; return; fi
  upload src s2-src a.bin "$a"
  if [ "$HTTP_CODE" != "200" ]; then fail S2 "upload a.bin HTTP $HTTP_CODE"; return; fi
  upload src s2-src/sub b.txt "$b"
  if [ "$HTTP_CODE" != "200" ]; then fail S2 "upload b.txt HTTP $HTTP_CODE"; return; fi
  start_copy src s2-src dst s2-dst
  if [ "$COPY_CODE" != "202" ] || [ -z "$COPY_ID" ]; then
    fail S2 "copy HTTP $COPY_CODE"
    return
  fi
  if ! wait_job "$TOKEN" "$COPY_ID" 30; then
    fail S2 "job timeout/consulta fallo"
    return
  fi
  if [ "$JOB_STATE" != "done" ]; then
    fail S2 "job estado $JOB_STATE"
    return
  fi
  download dst s2-dst/a.bin "$da"
  if [ "$HTTP_CODE" != "200" ] || [ "$(sha256_file "$a")" != "$(sha256_file "$da")" ]; then
    fail S2 "hash s2-dst/a.bin distinto"
    return
  fi
  download dst s2-dst/sub/b.txt "$db"
  if [ "$HTTP_CODE" != "200" ] || [ "$(sha256_file "$b")" != "$(sha256_file "$db")" ]; then
    fail S2 "hash s2-dst/sub/b.txt distinto"
    return
  fi
  call GET "/api/list?share=dst&path=" "$TOKEN"
  api_res="$HTTP_BODY"
  if [ "$HTTP_CODE" != "200" ] || api_has_copy_name "$api_res"; then
    fail S2 "nombre .smbwebclient-copy-* visible en /api/list"
    return
  fi
  residual=$(container_staging dst)
  if [ -n "$residual" ]; then
    fail S2 "staging residual en destino: $residual"
    return
  fi
  pass S2
}

s3_cancel_dir() {
  local unit="$TMP/s3-unit.bin" dl="$TMP/s3-dl.bin" src_hash state bytes
  local saw_progress=0 saw_state="" n name residual api_res deadline now
  if ! do_login; then
    fail S3 "login HTTP $HTTP_CODE"
    return
  fi
  dd if=/dev/urandom of="$unit" bs=1024 count=1024 2>/dev/null || { fail S3 "dd fallo"; return; }
  src_hash=$(sha256_file "$unit")
  api_mkdir src s3-src
  if [ "$HTTP_CODE" != "200" ]; then fail S3 "mkdir s3-src HTTP $HTTP_CODE"; return; fi
  upload src s3-src f01.bin "$unit"
  if [ "$HTTP_CODE" != "200" ]; then fail S3 "upload f01.bin HTTP $HTTP_CODE"; return; fi
  if ! container_sh 'for i in 02 03 04 05 06 07 08 09 10 11 12 13 14 15 16; do cp /shares/src/s3-src/f01.bin /shares/src/s3-src/f$i.bin; done; chmod 644 /shares/src/s3-src/*.bin'; then
    fail S3 "no se pudo duplicar el fixture de 16x1MiB"
    return
  fi

  start_copy src s3-src dst s3-dst
  if [ "$COPY_CODE" != "202" ] || [ -z "$COPY_ID" ]; then
    fail S3 "copy inicial HTTP $COPY_CODE"
    return
  fi
  deadline=$(( $(date +%s) + 15 ))
  while [ "$(date +%s)" -lt "$deadline" ]; do
    call GET "/api/jobs?id=$COPY_ID" "$TOKEN"
    if [ "$HTTP_CODE" != "200" ]; then break; fi
    state=$(json_string state "$HTTP_BODY")
    bytes=$(json_num bytes_done "$HTTP_BODY")
    saw_state="$state"
    if [ -n "$bytes" ] && [ "$bytes" -gt 0 ] 2>/dev/null; then
      saw_progress=1
      break
    fi
    case "$state" in
      done|error|cancelled) break ;;
    esac
    sleep 0.05
  done
  if [ "$saw_progress" != "1" ]; then
    fail S3 "no se observó bytes_done>0 (estado $saw_state)"
    return
  fi
  case "$saw_state" in
    done|error|cancelled)
      fail S3 "copia terminó antes de poder cancelar ($saw_state)"
      return
      ;;
  esac

  call POST /api/jobs/cancel "$TOKEN" "{\"id\":\"$COPY_ID\"}"
  if [ "$HTTP_CODE" != "200" ]; then
    fail S3 "cancel HTTP $HTTP_CODE"
    return
  fi
  if ! wait_job "$TOKEN" "$COPY_ID" 30; then
    fail S3 "job timeout tras cancel"
    return
  fi
  if [ "$JOB_STATE" != "cancelled" ]; then
    fail S3 "estado terminal $JOB_STATE (esperado cancelled)"
    return
  fi

  call GET "/api/list?share=dst&path=" "$TOKEN"
  api_res="$HTTP_BODY"
  if [ "$HTTP_CODE" != "200" ] || api_list_has_name "$api_res" "s3-dst"; then
    fail S3 "destino final presente tras cancel"
    return
  fi
  deadline=$(( $(date +%s) + 5 ))
  while :; do
    residual=$(container_staging dst)
    if [ -z "$residual" ] && ! api_has_copy_name "$api_res"; then
      break
    fi
    now=$(date +%s)
    if [ "$now" -ge "$deadline" ]; then
      fail S3 "staging residual tras cancel: ${residual:-visible-en-api}"
      return
    fi
    sleep 0.1
    call GET "/api/list?share=dst&path=" "$TOKEN"
    api_res="$HTTP_BODY"
  done

  start_copy src s3-src dst s3-dst
  if [ "$COPY_CODE" != "202" ] || [ -z "$COPY_ID" ]; then
    fail S3 "reintento mismo destino HTTP $COPY_CODE (esperado 202, sin 409)"
    return
  fi
  if ! wait_job "$TOKEN" "$COPY_ID" 60; then
    fail S3 "reintento timeout"
    return
  fi
  if [ "$JOB_STATE" != "done" ]; then
    fail S3 "reintento estado $JOB_STATE"
    return
  fi
  n=1
  while [ "$n" -le 16 ]; do
    name=$(printf 'f%02d.bin' "$n")
    download dst "s3-dst/$name" "$dl"
    if [ "$HTTP_CODE" != "200" ] || [ "$(sha256_file "$dl")" != "$src_hash" ]; then
      fail S3 "hash destino distinto en $name (HTTP $HTTP_CODE)"
      return
    fi
    n=$((n + 1))
  done
  pass S3
}

s4_logout_in_progress() {
  local unit="$TMP/s4-unit.bin" state deadline now outcome="" stable_start=""
  local saw_staging=0 list_res staging count full
  if ! do_login; then
    fail S4 "login HTTP $HTTP_CODE"
    return
  fi
  dd if=/dev/urandom of="$unit" bs=1024 count=1024 2>/dev/null || { fail S4 "dd fallo"; return; }
  api_mkdir src s4-src
  if [ "$HTTP_CODE" != "200" ]; then fail S4 "mkdir s4-src HTTP $HTTP_CODE"; return; fi
  upload src s4-src f01.bin "$unit"
  if [ "$HTTP_CODE" != "200" ]; then fail S4 "upload f01.bin HTTP $HTTP_CODE"; return; fi
  if ! container_sh 'i=02; while [ $i -le 64 ]; do cp /shares/src/s4-src/f01.bin /shares/src/s4-src/f$(printf %02d $i).bin; i=$((i+1)); done; chmod 644 /shares/src/s4-src/*.bin'; then
    fail S4 "no se pudo duplicar el fixture de 64x1MiB"
    return
  fi

  start_copy src s4-src dst s4-dst
  if [ "$COPY_CODE" != "202" ] || [ -z "$COPY_ID" ]; then
    fail S4 "copy HTTP $COPY_CODE"
    return
  fi
  deadline=$(( $(date +%s) + 20 ))
  state=""
  while [ "$(date +%s)" -lt "$deadline" ]; do
    call GET "/api/jobs?id=$COPY_ID" "$TOKEN"
    if [ "$HTTP_CODE" != "200" ]; then break; fi
    state=$(json_string state "$HTTP_BODY")
    if [ "$state" = "running" ]; then
      break
    fi
    case "$state" in
      done|error|cancelled) break ;;
    esac
    sleep 0.05
  done
  if [ "$state" != "running" ]; then
    fail S4 "no se observó job running (estado $state)"
    return
  fi

  call POST /api/logout "$TOKEN" '{}'
  if [ "$HTTP_CODE" != "200" ]; then
    fail S4 "logout HTTP $HTTP_CODE"
    return
  fi
  if ! do_login; then
    fail S4 "relogin HTTP $HTTP_CODE"
    return
  fi

  deadline=$(( $(date +%s) + 30 ))
  while :; do
    call GET "/api/list?share=dst&path=" "$TOKEN"
    list_res="$HTTP_BODY"
    if [ "$HTTP_CODE" = "200" ] && api_list_has_name "$list_res" "s4-dst"; then
      call GET "/api/list?share=dst&path=s4-dst" "$TOKEN"
      if [ "$HTTP_CODE" = "200" ]; then
        count=$(printf '%s' "$HTTP_BODY" | grep -o '"name":"' | wc -l | tr -d ' ')
        full=$(printf '%s' "$HTTP_BODY" | grep -o '"size":1048576' | wc -l | tr -d ' ')
        if [ "$count" = "64" ] && [ "$full" = "64" ]; then
          outcome="complete"
        else
          outcome="partial"
        fi
      else
        outcome="partial"
      fi
      break
    else
      staging=$(container_staging dst)
      if [ -n "$staging" ]; then
        saw_staging=1
        stable_start=""
      else
        if [ "$saw_staging" = "1" ]; then
          outcome="absent"
          break
        fi
        now=$(date +%s)
        if [ -z "$stable_start" ]; then
          stable_start="$now"
        elif [ $((now - stable_start)) -ge 2 ]; then
          outcome="absent"
          break
        fi
      fi
    fi
    now=$(date +%s)
    if [ "$now" -ge "$deadline" ]; then
      outcome="timeout"
      break
    fi
    sleep 0.2
  done

  call GET "/api/list?share=dst&path=" "$TOKEN"
  if [ "$HTTP_CODE" = "200" ] && api_has_copy_name "$HTTP_BODY"; then
    fail S4 "staging visible en /api/list"
    return
  fi
  case "$outcome" in
    complete) pass S4 "destino completo tras logout" ;;
    absent) pass S4 "destino ausente y sin staging tras logout" ;;
    partial) fail S4 "destino final parcial" ;;
    *) fail S4 "timeout esperando estado final (staging=${staging:-none})" ;;
  esac
}

s5_partial_purge() {
  local f="$TMP/s5-keep.txt" id purge_code entry halive
  if ! do_login; then
    fail S5 "login HTTP $HTTP_CODE"
    return
  fi
  printf 's5 keep payload\n' >"$f"
  api_mkdir dst s5-tree
  if [ "$HTTP_CODE" != "200" ]; then fail S5 "mkdir s5-tree HTTP $HTTP_CODE"; return; fi
  api_mkdir dst s5-tree/s5-sub
  if [ "$HTTP_CODE" != "200" ]; then fail S5 "mkdir s5-sub HTTP $HTTP_CODE"; return; fi
  upload dst s5-tree/s5-sub keep.txt "$f"
  if [ "$HTTP_CODE" != "200" ]; then fail S5 "upload keep.txt HTTP $HTTP_CODE"; return; fi

  call POST /api/delete "$TOKEN" '{"share":"dst","path":"s5-tree"}'
  if [ "$HTTP_CODE" != "200" ]; then
    fail S5 "delete s5-tree HTTP $HTTP_CODE"
    return
  fi
  id=$(json_string id "$HTTP_BODY")
  [ -n "$id" ] || { fail S5 "delete sin id"; return; }

  if ! container_sh "chmod 0555 '/shares/dst/.smbwebclient-trash/$id/s5-sub'"; then
    fail S5 "no se pudo aplicar chmod 0555 al payload"
    return
  fi
  call POST /api/trash/purge "$TOKEN" "{\"share\":\"dst\",\"id\":\"$id\"}"
  purge_code=$HTTP_CODE
  if [ "$purge_code" = "200" ]; then
    # Fixture ignores chmod (e.g. force user root): explicit skip, no false PASS.
    skip S5 "chmod 0555 no muerde en el fixture (purge devolvió 200); config Samba/FS efectiva como root"
    return
  fi
  if [ "$purge_code" = "000" ]; then
    fail S5 "purge sin respuesta HTTP"
    return
  fi

  call GET "/api/trash?share=dst" "$TOKEN"
  entry=$(trash_entry "$HTTP_BODY" "$id")
  if [ "$HTTP_CODE" != "200" ] || [ -z "$entry" ]; then
    fail S5 "entrada ausente en trashList tras purga parcial"
    return
  fi
  if ! printf '%s' "$entry" | grep -Fq '"incomplete":true'; then
    fail S5 "trashList no marca incomplete:true tras purga parcial"
    return
  fi

  call POST /api/trash/restore "$TOKEN" "{\"share\":\"dst\",\"id\":\"$id\"}"
  if [ "$HTTP_CODE" != "502" ]; then
    fail S5 "restore de entrada incompleta HTTP $HTTP_CODE (esperado 502)"
    return
  fi
  call GET "/api/list?share=dst&path=" "$TOKEN"
  if [ "$HTTP_CODE" = "200" ] && api_list_has_name "$HTTP_BODY" "s5-tree"; then
    fail S5 "restore incompleto dejó s5-tree visible"
    return
  fi

  if ! container_sh "chmod 0755 '/shares/dst/.smbwebclient-trash/$id/s5-sub'"; then
    fail S5 "no se pudo restaurar chmod del payload"
    return
  fi
  call POST /api/trash/purge "$TOKEN" "{\"share\":\"dst\",\"id\":\"$id\"}"
  if [ "$HTTP_CODE" != "200" ]; then
    fail S5 "purge tras restaurar permisos HTTP $HTTP_CODE"
    return
  fi
  call GET "/api/trash?share=dst" "$TOKEN"
  halive=$(trash_entry "$HTTP_BODY" "$id")
  if [ "$HTTP_CODE" != "200" ] || [ -n "$halive" ]; then
    fail S5 "entrada sigue en papelera tras purge final"
    return
  fi
  pass S5
}

s6_trashlist_honest() {
  local f="$TMP/s6-file.txt" id sidecar
  if ! do_login; then
    fail S6 "login HTTP $HTTP_CODE"
    return
  fi
  printf 's6 sidecar fixture\n' >"$f"
  upload dst "" s6-file.txt "$f"
  if [ "$HTTP_CODE" != "200" ]; then fail S6 "upload HTTP $HTTP_CODE"; return; fi
  call POST /api/delete "$TOKEN" '{"share":"dst","path":"s6-file.txt"}'
  if [ "$HTTP_CODE" != "200" ]; then fail S6 "delete HTTP $HTTP_CODE"; return; fi
  id=$(json_string id "$HTTP_BODY")
  sidecar="/shares/dst/.smbwebclient-trash/$id.json"
  if ! container_sh "chmod 0000 '$sidecar'"; then
    fail S6 "chmod 0000 sidecar fallo"
    return
  fi
  call GET "/api/trash?share=dst" "$TOKEN"
  if [ "$HTTP_CODE" = "200" ]; then
    fail S6 "trashList con sidecar ilegible HTTP $HTTP_CODE (esperado error, no 200 vacío)"
    return
  fi
  if ! container_sh "chmod 0644 '$sidecar'"; then
    fail S6 "restaurar permisos sidecar fallo"
    return
  fi
  call GET "/api/trash?share=dst" "$TOKEN"
  if [ "$HTTP_CODE" != "200" ] || [ -z "$(trash_entry "$HTTP_BODY" "$id")" ]; then
    fail S6 "trashList tras restaurar permisos no devuelve la entrada"
    return
  fi
  call POST /api/trash/purge "$TOKEN" "{\"share\":\"dst\",\"id\":\"$id\"}"
  if [ "$HTTP_CODE" != "200" ]; then
    fail S6 "purge de limpieza HTTP $HTTP_CODE"
    return
  fi
  pass S6
}

s7_sidecar_v1_compat() {
  local f="$TMP/s7-file.txt" id sidecar_json entry
  if ! do_login; then
    fail S7 "login HTTP $HTTP_CODE"
    return
  fi
  printf 's7 v1 sidecar without marker\n' >"$f"
  upload dst "" s7-file.txt "$f"
  if [ "$HTTP_CODE" != "200" ]; then fail S7 "upload HTTP $HTTP_CODE"; return; fi
  call POST /api/delete "$TOKEN" '{"share":"dst","path":"s7-file.txt"}'
  if [ "$HTTP_CODE" != "200" ]; then fail S7 "delete HTTP $HTTP_CODE"; return; fi
  id=$(json_string id "$HTTP_BODY")
  if ! container_sh "test -f '/shares/dst/.smbwebclient-trash/$id.json' && test ! -e '/shares/dst/.smbwebclient-trash/$id.incomplete'"; then
    fail S7 "sidecar v1 sin marcador no presente o marcador inesperado"
    return
  fi
  sidecar_json=$(docker exec "$CID" cat "/shares/dst/.smbwebclient-trash/$id.json" 2>/dev/null || true)
  if ! printf '%s' "$sidecar_json" | grep -Fq '"version":1'; then
    fail S7 "sidecar v1 ausente o version distinta"
    return
  fi
  call GET "/api/trash?share=dst" "$TOKEN"
  entry=$(trash_entry "$HTTP_BODY" "$id")
  if [ "$HTTP_CODE" != "200" ] || [ -z "$entry" ] ||
     ! printf '%s' "$entry" | grep -Fq '"incomplete":false'; then
    fail S7 "trashList no devuelve incomplete:false para sidecar v1 sin marcador"
    return
  fi
  call POST /api/trash/restore "$TOKEN" "{\"share\":\"dst\",\"id\":\"$id\"}"
  if [ "$HTTP_CODE" != "200" ]; then
    fail S7 "restore de sidecar v1 HTTP $HTTP_CODE"
    return
  fi
  call GET "/api/list?share=dst&path=" "$TOKEN"
  if [ "$HTTP_CODE" != "200" ] || ! api_list_has_name "$HTTP_BODY" "s7-file.txt"; then
    fail S7 "s7-file.txt no reaparece tras restore"
    return
  fi
  pass S7
}

s8_slow_idle() {
  if [ "${SMBWEBCLIENT_E2E_SLOW:-0}" != "1" ]; then
    skip S8 "definir SMBWEBCLIENT_E2E_SLOW=1 para ejecutar"
    return
  fi
  local start elapsed closed rc
  exec 3<>"/dev/tcp/127.0.0.1/$PORT" || { fail S8 "no se pudo abrir /dev/tcp (bash sin net redirections?)"; return; }
  printf 'POST /api/login HTTP/1.1\r\nHost: 127.0.0.1:%s\r\nContent-Type: application/json\r\nContent-Length: 64\r\nConnection: close\r\n\r\n' "$PORT" >&3
  start=$(date +%s)
  closed=0
  while :; do
    if IFS= read -r -t 1 -u 3 _line; then
      :
    else
      rc=$?
      if [ "$rc" -le 128 ]; then
        closed=1
        break
      fi
    fi
    elapsed=$(( $(date +%s) - start ))
    if [ "$elapsed" -ge 85 ]; then
      break
    fi
  done
  exec 3>&- 2>/dev/null || true
  exec 3<&- 2>/dev/null || true
  elapsed=$(( $(date +%s) - start ))
  if [ "$closed" = "1" ] && [ "$elapsed" -le 75 ]; then
    pass S8 "conexión cerrada en ${elapsed}s tras dejar de enviar"
  else
    fail S8 "conexión no cerrada a tiempo (${elapsed}s, closed=$closed)"
  fi
}

s0_regression
s1_copy_file
s2_copy_dir
s3_cancel_dir
s4_logout_in_progress
s5_partial_purge
s6_trashlist_honest
s7_sidecar_v1_compat
s8_slow_idle

echo "SUMMARY: PASS=$PASS_COUNT FAIL=$FAIL_COUNT SKIP=$SKIP_COUNT"
if [ "$FAIL_COUNT" != "0" ]; then
  exit 1
fi
exit 0
