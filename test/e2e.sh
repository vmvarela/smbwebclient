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
   map to guest = Bad User
   server signing = auto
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
   delete readonly = no
   follow symlinks = no
   guest ok = no
   valid users = alice, bob, carol
   create mask = 0666
   directory mask = 0777
   vfs objects = streams_xattr

[sealed]
   path = /shares/sealed
   read only = no
   guest ok = no
   valid users = alice, bob, carol
   smb encrypt = required
   create mask = 0666

[guest]
   path = /shares/guest
   read only = yes
   guest ok = yes
EOF

VOL="smbwebclient-e2e-vol-$$-$RANDOM"
CNAME="smbwebclient-e2e-$$-$RANDOM"
docker volume create "$VOL" >/dev/null || fatal "docker volume create fallo"
docker run --rm -v "$VOL:/shares" --entrypoint sh "$SMB_IMAGE" \
  -c 'mkdir -p /shares/src /shares/dst /shares/sealed /shares/guest && chmod 0777 /shares/src /shares/dst /shares/sealed && printf guest > /shares/guest/guest-proof.txt' \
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
SMBWEBCLIENT_PORT="$PORT" SMBWEBCLIENT_TRASH_DIR="$TMP/trash" SMBWEBCLIENT_LEGACY_SAFE_SHARES="$SMB_SERVER/dst" "$SERVER_BIN" serve >"$TMP/server.log" 2>&1 &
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
  # A late upload collision must remove only the owned temporary file.
  truncate -s 2M "$TMP/s0-collision.bin"
  local injector code
  container_sh 'for n in $(seq 1 300); do stage=$(find /shares/src -maxdepth 1 -type f -name ".smbwebclient-tmp-*" -print -quit); if [ -n "$stage" ]; then printf keep > /shares/src/s0-collision.bin; exit; fi; sleep 0.02; done; exit 1' &
  injector=$!
  code=$(curl -sS --noproxy '*' --max-time 30 --limit-rate 160k -o /dev/null -w '%{http_code}' -X POST -H "Authorization: Bearer $TOKEN" --data-binary "@$TMP/s0-collision.bin" "$BASE/api/upload?share=src&path=&name=s0-collision.bin")
  wait "$injector" && [ "$code" = 409 ] && container_sh 'test "$(cat /shares/src/s0-collision.bin)" = keep && test -z "$(find /shares/src -maxdepth 1 -name ".smbwebclient-tmp-*" -print -quit)"' || { fail S0 "upload conflict changed destination or left staging"; return; }
  container_sh 'printf keep > "/shares/src/valid-�.txt"' || { fail S0 "Unicode replacement fixture failed"; return; }
  call GET '/api/list?share=src&path=' "$TOKEN"
  [ "$HTTP_CODE" = 200 ] && api_list_has_name "$HTTP_BODY" "valid-�.txt" || { fail S0 "valid Unicode name not preserved"; return; }
  download src 'valid-%FF.txt' "$dl"
  [ "$HTTP_CODE" = 400 ] || { fail S0 "invalid UTF-8 path accepted"; return; }
  download src 'valid-%EF%BF%BD.txt' "$dl"
  [ "$HTTP_CODE" = 200 ] && [ "$(cat "$dl")" = keep ] || { fail S0 "valid replacement name inaccessible"; return; }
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
  # A single-file publication collision is rejected and its owned staging file removed.
  container_sh 'truncate -s 64M /shares/src/s1-large.bin' || { fail S1 "large conflict fixture failed"; return; }
  local injector
  container_sh 'for n in $(seq 1 300); do stage=$(find /shares/dst -maxdepth 1 -type f -name ".smbwebclient-copy-*" -print -quit); if [ -n "$stage" ]; then printf keep > /shares/dst/s1-collision.bin; exit; fi; sleep 0.02; done; exit 1' &
  injector=$!
  start_copy src s1-large.bin dst s1-collision.bin
  [ "$COPY_CODE" = "202" ] && wait "$injector" && wait_job "$TOKEN" "$COPY_ID" && [ "$JOB_STATE" = error ] && printf '%s' "$JOB_BODY" | grep -q '"error":"conflict"' && [ -z "$(container_staging dst)" ] && container_sh 'test "$(cat /shares/dst/s1-collision.bin)" = keep' || { fail S1 "file conflict changed destination or left staging"; return; }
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
  dd if=/dev/urandom of="$unit" bs=1024 count=8192 2>/dev/null || { fail S3 "dd fallo"; return; }
  src_hash=$(sha256_file "$unit")
  api_mkdir src s3-src
  if [ "$HTTP_CODE" != "200" ]; then fail S3 "mkdir s3-src HTTP $HTTP_CODE"; return; fi
  upload src s3-src f01.bin "$unit"
  if [ "$HTTP_CODE" != "200" ]; then fail S3 "upload f01.bin HTTP $HTTP_CODE"; return; fi
  if ! container_sh 'for i in 02 03 04 05 06 07 08 09 10 11 12 13 14 15 16; do cp /shares/src/s3-src/f01.bin /shares/src/s3-src/f$i.bin; done; chmod 644 /shares/src/s3-src/*.bin'; then
    fail S3 "no se pudo duplicar el fixture de 16x8MiB"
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
  # A second user may add unrelated content to the staging directory.
  # Cancellation may remove only the objects created by this copy.
  container_sh 'mkdir /shares/dst/s3-important && printf keep > /shares/dst/s3-important/keep && for n in $(seq 1 500); do touch "/shares/src/s3-src/extra-$n"; done' || { fail S3 "adversarial fixture failed"; return; }
  local injector mode
  for mode in cancel verify; do
    container_sh 'for n in $(seq 1 300); do stage=$(find /shares/dst -maxdepth 1 -type d -name ".smbwebclient-copy-*" -print -quit); if [ -n "$stage" ]; then printf foreign > "$stage/foreign.txt"; ln -s ../s3-important "$stage/foreign-link"; exit; fi; sleep 0.02; done; exit 1' &
    injector=$!
    start_copy src s3-src dst "s3-adversarial-$mode"
    [ "$COPY_CODE" = "202" ] && [ -n "$COPY_ID" ] && wait "$injector" || { fail S3 "adversarial copy or fixture failed"; return; }
    if [ "$mode" = cancel ]; then
      call POST /api/jobs/cancel "$TOKEN" "{\"id\":\"$COPY_ID\"}"
      [ "$HTTP_CODE" = "200" ] && wait_job "$TOKEN" "$COPY_ID" 60 && [ "$JOB_STATE" = "cancelled" ] || { fail S3 "adversarial cancellation failed"; return; }
    else
      wait_job "$TOKEN" "$COPY_ID" 60 && [ "$JOB_STATE" = "error" ] && printf '%s' "$JOB_BODY" | grep -q '"error":"conflict"' || { fail S3 "foreign tree was accepted"; return; }
    fi
    container_sh 'stage=$(find /shares/dst -maxdepth 1 -type d -name ".smbwebclient-copy-*" -print -quit); test ! -e /shares/dst/s3-adversarial-cancel && test ! -e /shares/dst/s3-adversarial-verify && test "$(cat /shares/dst/s3-important/keep)" = keep && test "$(cat "$stage/foreign.txt")" = foreign && test -L "$stage/foreign-link" && rm "$stage/foreign.txt" "$stage/foreign-link" && rmdir "$stage"' || { fail S3 "copy cleanup lost foreign content or retained owned files"; return; }
  done
  # A child added after rename must not be reported as a verified copy.
  container_sh 'for n in $(seq 1 2000); do if [ -d /shares/dst/s3-published ]; then printf foreign > /shares/dst/s3-published/foreign.txt; exit; fi; sleep 0.02; done; exit 1' &
  injector=$!
  start_copy src s3-src dst s3-published
  [ "$COPY_CODE" = "202" ] && [ -n "$COPY_ID" ] && wait "$injector" || { fail S3 "publication fixture failed"; return; }
  wait_job "$TOKEN" "$COPY_ID" 120 && [ "$JOB_STATE" = "error" ] && printf '%s' "$JOB_BODY" | grep -q 'copy publication could not be verified' || { fail S3 "unverified publication reported success"; return; }
  container_sh 'test "$(cat /shares/dst/s3-published/foreign.txt)" = foreign && cmp /shares/src/s3-src/f01.bin /shares/dst/s3-published/f01.bin' || { fail S3 "published or source content lost"; return; }
  # A destination created during copying is a definitive conflict, never overwritten.
  container_sh 'for n in $(seq 1 300); do stage=$(find /shares/dst -maxdepth 1 -type d -name ".smbwebclient-copy-*" -print -quit); if [ -n "$stage" ]; then mkdir /shares/dst/s3-collision && printf keep > /shares/dst/s3-collision/keep; exit; fi; sleep 0.02; done; exit 1' &
  injector=$!
  start_copy src s3-src dst s3-collision
  [ "$COPY_CODE" = "202" ] && [ -n "$COPY_ID" ] && wait "$injector" || { fail S3 "publication conflict fixture failed"; return; }
  wait_job "$TOKEN" "$COPY_ID" 120 && [ "$JOB_STATE" = "error" ] && printf '%s' "$JOB_BODY" | grep -q '"error":"conflict"' || { fail S3 "definitive publication conflict not reported"; return; }
  container_sh 'test "$(cat /shares/dst/s3-collision/keep)" = keep && test ! -e /shares/dst/s3-collision/f01.bin && test -f /shares/src/s3-src/f01.bin' && [ -z "$(container_staging dst)" ] || { fail S3 "conflict changed data or left staging"; return; }
  # The limit is checked before any staging object is created (root + 10,000 files).
  container_sh 'mkdir /shares/src/s3-limit && cd /shares/src/s3-limit && seq 1 10000 | xargs touch' || { fail S3 "directory limit fixture failed"; return; }
  start_copy src s3-limit dst s3-limit
  [ "$COPY_CODE" = "202" ] && [ -n "$COPY_ID" ] && wait_job "$TOKEN" "$COPY_ID" 120 && [ "$JOB_STATE" = "error" ] && printf '%s' "$JOB_BODY" | grep -q 'directory copy exceeds 10000 entries' || { fail S3 "directory limit not enforced"; return; }
  [ -z "$(container_staging dst)" ] && container_sh 'test ! -e /shares/dst/s3-limit' || { fail S3 "directory limit created a stage"; return; }
  container_sh 'cd /shares/src/s3-limit && seq 10001 20001 | xargs touch' || { fail S3 "listing limit fixture failed"; return; }
  call GET '/api/list?share=src&path=s3-limit' "$TOKEN"
  [ "$HTTP_CODE" = 409 ] && printf '%s' "$HTTP_BODY" | grep -q 'directory listing exceeds 20000' || { fail S3 "listing limit did not reject oversized directory"; return; }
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

s5_directory_capture() {
  local f="$TMP/s5-keep.txt" job archive
  do_login || { fail S5 "login failed"; return; }
  printf 's5 keep payload\n' >"$f"
  api_mkdir src s5-unsupported
  [ "$HTTP_CODE" = "200" ] || { fail S5 "mkdir unsupported failed"; return; }
  upload src s5-unsupported keep.txt "$f"
  [ "$HTTP_CODE" = "200" ] || { fail S5 "upload unsupported failed"; return; }
  call POST /api/delete "$TOKEN" '{"share":"src","path":"s5-unsupported","is_dir":true}'
  job=$(json_string job_id "$HTTP_BODY")
  [ "$HTTP_CODE" = "202" ] && wait_job "$TOKEN" "$job" && [ "$JOB_STATE" = "error" ] || { fail S5 "untrusted legacy directory not rejected"; return; }
  download src s5-unsupported%2Fkeep.txt "$TMP/s5-out"
  [ "$HTTP_CODE" = "200" ] && cmp -s "$f" "$TMP/s5-out" || { fail S5 "untrusted directory content lost"; return; }
  api_mkdir dst s5-tree
  [ "$HTTP_CODE" = "200" ] || { fail S5 "mkdir failed"; return; }
  api_mkdir dst s5-tree/empty
  [ "$HTTP_CODE" = "200" ] || { fail S5 "mkdir empty failed"; return; }
  container_sh 'mkdir /shares/dst/s5-tree/bulk && chmod 0777 /shares/dst/s5-tree/bulk && for n in $(seq 1 1000); do touch "/shares/dst/s5-tree/bulk/$n"; done && chmod 0666 /shares/dst/s5-tree/bulk/*' || { fail S5 "bulk directory fixture failed"; return; }
  container_sh 'printf unicode > /shares/dst/s5-tree/ñ-文件.txt && chmod 0666 /shares/dst/s5-tree/ñ-文件.txt' || { fail S5 "Unicode fixture failed"; return; }
  upload dst s5-tree keep.txt "$f"
  [ "$HTTP_CODE" = "200" ] || { fail S5 "upload failed"; return; }
  call POST /api/delete "$TOKEN" '{"share":"dst","path":"s5-tree","is_dir":true}'
  job=$(json_string job_id "$HTTP_BODY")
  [ "$HTTP_CODE" = "202" ] && wait_job "$TOKEN" "$job" 120 && [ "$JOB_STATE" = "done" ] || { fail S5 "directory capture failed: ${JOB_BODY:-$HTTP_BODY}"; return; }
  container_sh 'test ! -e /shares/dst/s5-tree' || { fail S5 "directory remains"; return; }
  archive=$(find "$TMP/trash" -type f -name 'x-s5-tree.tar' -print -quit)
  [ -n "$archive" ] && tar -xOf "$archive" keep.txt >"$TMP/s5-out" && cmp -s "$f" "$TMP/s5-out" || { fail S5 "archive content lost"; return; }
  tar -tvf "$archive" >"$TMP/s5-tar-list" && grep -Eq '^d.* empty/?$' "$TMP/s5-tar-list" || { fail S5 "empty directory lost"; return; }
  [ "$(tar -tf "$archive" | grep -Ec '^bulk/[0-9]+$')" = 1000 ] || { fail S5 "bulk archive entries lost"; return; }
  [ "$(tar -xOf "$archive" ñ-文件.txt)" = unicode ] || { fail S5 "Unicode name not preserved"; return; }
  call GET '/api/trash?share=dst' "$TOKEN"
  [ "$HTTP_CODE" = "200" ] && printf '%s' "$HTTP_BODY" | grep -q '"original_path":"s5-tree","is_dir":true' || { fail S5 "directory not listed in trash"; return; }
  local id
  id=$(basename "$(dirname "$archive")")
  local meta
  meta="$(dirname "$archive")/metadata.json"
  cp "$meta" "$TMP/s5-metadata.json" || { fail S5 "metadata backup failed"; return; }
  sed 's|"original_path":"s5-tree"|"original_path":"s5-tree:extra"|' "$TMP/s5-metadata.json" >"$meta"
  call POST /api/trash/restore "$TOKEN" "{\"share\":\"dst\",\"id\":\"$id\",\"is_dir\":true}"
  job=$(json_string job_id "$HTTP_BODY")
  [ "$HTTP_CODE" = "202" ] && wait_job "$TOKEN" "$job" && [ "$JOB_STATE" = "error" ] && [ -f "$archive" ] || { fail S5 "invalid directory metadata accepted"; return; }
  cp "$TMP/s5-metadata.json" "$meta" || { fail S5 "metadata recovery failed"; return; }
  # A destination created during restoration must not consume the archive or leave staging.
  local injector
  container_sh 'for n in $(seq 1 300); do stage=$(find /shares/dst -maxdepth 1 -type d -name ".smbwebclient-copy-*" -print -quit); if [ -n "$stage" ]; then mkdir /shares/dst/s5-tree; exit; fi; sleep 0.02; done; exit 1' &
  injector=$!
  call POST /api/trash/restore "$TOKEN" "{\"share\":\"dst\",\"id\":\"$id\",\"is_dir\":true}"
  job=$(json_string job_id "$HTTP_BODY")
  [ "$HTTP_CODE" = "202" ] && wait "$injector" && wait_job "$TOKEN" "$job" 120 && [ "$JOB_STATE" = "error" ] && printf '%s' "$JOB_BODY" | grep -q '"error":"conflict"' && [ -f "$archive" ] && [ -z "$(container_staging dst)" ] || { fail S5 "restore conflict consumed archive or left staging"; return; }
  container_sh 'rmdir /shares/dst/s5-tree' || { fail S5 "remove conflict fixture failed"; return; }
  # Inject an unexpected child while the large tree is being restored.
  container_sh 'for n in $(seq 1 300); do stage=$(find /shares/dst -maxdepth 1 -type d -name ".smbwebclient-copy-*" -print -quit); if [ -n "$stage" ]; then printf foreign > "$stage/foreign.txt"; exit; fi; sleep 0.02; done; exit 1' &
  injector=$!
  call POST /api/trash/restore "$TOKEN" "{\"share\":\"dst\",\"id\":\"$id\",\"is_dir\":true}"
  job=$(json_string job_id "$HTTP_BODY")
  [ "$HTTP_CODE" = "202" ] && wait_job "$TOKEN" "$job" 120 && [ "$JOB_STATE" = "error" ] && [ -f "$archive" ] || { fail S5 "unexpected child accepted during restore"; return; }
  wait "$injector" || { fail S5 "unexpected child fixture failed"; return; }
  container_sh 'stage=$(find /shares/dst -maxdepth 1 -type d -name ".smbwebclient-copy-*" -print -quit); test ! -e /shares/dst/s5-tree && test "$(cat "$stage/foreign.txt")" = foreign && rm "$stage/foreign.txt" && rmdir "$stage"' || { fail S5 "unexpected child was published or lost"; return; }
  call POST /api/trash/restore "$TOKEN" "{\"share\":\"dst\",\"id\":\"$id\",\"is_dir\":true,\"original_path\":\"s5-redirected\"}"
  job=$(json_string job_id "$HTTP_BODY")
  [ "$HTTP_CODE" = "202" ] && wait_job "$TOKEN" "$job" 120 && [ "$JOB_STATE" = "done" ] || { fail S5 "restore failed: ${JOB_BODY:-$HTTP_BODY}"; return; }
  container_sh 'test ! -e /shares/dst/s5-redirected' || { fail S5 "client redirected directory restore"; return; }
  download dst s5-tree%2Fkeep.txt "$TMP/s5-restore"
  [ "$HTTP_CODE" = "200" ] && cmp -s "$f" "$TMP/s5-restore" || { fail S5 "restored file differs"; return; }
  container_sh 'test -d /shares/dst/s5-tree/empty && test "$(find /shares/dst/s5-tree/bulk -type f | wc -l)" = 1000 && test "$(cat /shares/dst/s5-tree/ñ-文件.txt)" = unicode' && [ ! -e "$archive" ] || { fail S5 "restore lost empty folder or retained archive"; return; }
  # Retained hidden staging must block capture with an actionable error, without deletion.
  container_sh 'mkdir -p /shares/dst/s5-staging/.smbwebclient-copy-0123456789abcdef0123456789abcdef && chmod -R 0777 /shares/dst/s5-staging && printf keep > /shares/dst/s5-staging/.smbwebclient-copy-0123456789abcdef0123456789abcdef/keep' || { fail S5 "retained staging fixture failed"; return; }
  call POST /api/delete "$TOKEN" '{"share":"dst","path":"s5-staging","is_dir":true}'
  job=$(json_string job_id "$HTTP_BODY")
  [ "$HTTP_CODE" = "202" ] && wait_job "$TOKEN" "$job" && [ "$JOB_STATE" = error ] && printf '%s' "$JOB_BODY" | grep -q 'directory contains hidden staging' && container_sh 'test "$(cat /shares/dst/s5-staging/.smbwebclient-copy-0123456789abcdef0123456789abcdef/keep)" = keep && rm /shares/dst/s5-staging/.smbwebclient-copy-0123456789abcdef0123456789abcdef/keep && rmdir /shares/dst/s5-staging/.smbwebclient-copy-0123456789abcdef0123456789abcdef /shares/dst/s5-staging' || { fail S5 "retained staging not safely reported"; return; }
  # A server-side symlink may be hidden by follow symlinks=no; the target must survive.
  container_sh 'mkdir /shares/dst/s5-links /shares/dst/s5-important && chmod 0777 /shares/dst/s5-links /shares/dst/s5-important && printf keep > /shares/dst/s5-important/keep && ln -s ../s5-important /shares/dst/s5-links/link' || { fail S5 "directory symlink fixture failed"; return; }
  call POST /api/delete "$TOKEN" '{"share":"dst","path":"s5-links","is_dir":true}'
  job=$(json_string job_id "$HTTP_BODY")
  [ "$HTTP_CODE" = "202" ] && wait_job "$TOKEN" "$job" || { fail S5 "directory symlink job did not finish"; return; }
  container_sh 'test "$(cat /shares/dst/s5-important/keep)" = keep && test -L /shares/dst/s5-links/link' && [ "$JOB_STATE" = "error" ] || { fail S5 "directory symlink target or link lost"; return; }
  container_sh 'truncate -s 513M /shares/dst/s5-oversize.bin' || { fail S5 "oversize fixture failed"; return; }
  call POST /api/delete "$TOKEN" '{"share":"dst","path":"s5-oversize.bin"}'
  [ "$HTTP_CODE" != "200" ] && [ "$HTTP_CODE" != "000" ] || { fail S5 "oversize deletion must fail"; return; }
  container_sh 'test -f /shares/dst/s5-oversize.bin && test "$(stat -c %s /shares/dst/s5-oversize.bin)" = 537919488' || { fail S5 "oversize source lost"; return; }
  pass S5
}

s6_trash_isolation() {
  local f="$TMP/s6-file.txt" id owner other other_pw
  do_login || { fail S6 "login failed"; return; }
  owner=$TOKEN
  printf 's6 private content\n' >"$f"
  upload dst "" s6-file.txt "$f"
  [ "$HTTP_CODE" = "200" ] || { fail S6 "upload failed"; return; }
  call POST /api/delete "$owner" '{"share":"dst","path":"s6-file.txt"}'
  [ "$HTTP_CODE" = "200" ] || { fail S6 "delete HTTP $HTTP_CODE"; return; }
  id=$(json_string id "$HTTP_BODY")
  other=bob; other_pw=$bob_pw
  if [ "$E2E_USER" = bob ]; then other=alice; other_pw=$alice_pw; fi
  call POST /api/login "" "{\"server\":\"$SMB_SERVER\",\"domain\":\"\",\"user\":\"$other\",\"password\":\"$(json_escape "$other_pw")\"}"
  [ "$HTTP_CODE" = "200" ] || { fail S6 "other account login failed"; return; }
  TOKEN=$(json_string token "$HTTP_BODY")
  call GET '/api/trash?share=dst' "$TOKEN"
  [ "$HTTP_CODE" = "200" ] && [ -z "$(trash_entry "$HTTP_BODY" "$id")" ] || { fail S6 "other account sees private trash"; return; }
  for op in restore purge; do
    call POST "/api/trash/$op" "$TOKEN" "{\"share\":\"dst\",\"id\":\"$id\"}"
    [ "$HTTP_CODE" = "404" ] || { fail S6 "other account $op HTTP $HTTP_CODE"; return; }
  done
  TOKEN=$owner
  call GET '/api/trash?share=src' "$TOKEN"
  [ "$HTTP_CODE" = "200" ] && [ -z "$(trash_entry "$HTTP_BODY" "$id")" ] || { fail S6 "cross-share access"; return; }
  local original_pw=$E2E_PASS rotated=rotation-test-password
  printf '%s\n%s\n' "$rotated" "$rotated" | docker exec -i "$CID" smbpasswd -s "$E2E_USER" >/dev/null || { fail S6 "password rotation failed"; return; }
  E2E_PASS=$rotated
  do_login || { fail S6 "login after rotation failed"; return; }
  owner=$TOKEN
  call GET '/api/trash?share=dst' "$owner"
  [ "$HTTP_CODE" = "200" ] && [ -n "$(trash_entry "$HTTP_BODY" "$id")" ] || { fail S6 "trash lost after password rotation"; return; }
  printf 'replacement\n' >"$TMP/s6-replacement"
  upload dst "" s6-file.txt "$TMP/s6-replacement"
  [ "$HTTP_CODE" = "200" ] || { fail S6 "replacement upload failed"; return; }
  call POST /api/trash/restore "$owner" "{\"share\":\"dst\",\"id\":\"$id\"}"
  [ "$HTTP_CODE" = "409" ] || { fail S6 "restore conflict HTTP $HTTP_CODE"; return; }
  download dst s6-file.txt "$TMP/s6-out"
  [ "$HTTP_CODE" = "200" ] && cmp -s "$TMP/s6-replacement" "$TMP/s6-out" || { fail S6 "replacement overwritten"; return; }
  container_sh 'rm /shares/dst/s6-file.txt' || { fail S6 "fixture cleanup failed"; return; }
  # Client-supplied original_path is not authoritative.
  call POST /api/trash/restore "$owner" "{\"share\":\"dst\",\"id\":\"$id\",\"original_path\":\"s6-redirected.txt\"}"
  [ "$HTTP_CODE" = "200" ] || { fail S6 "owner restore HTTP $HTTP_CODE"; return; }
  container_sh 'test ! -e /shares/dst/s6-redirected.txt' || { fail S6 "client redirected restore"; return; }
  download dst s6-file.txt "$TMP/s6-out"
  [ "$HTTP_CODE" = "200" ] && cmp -s "$f" "$TMP/s6-out" || { fail S6 "restored content mismatch"; return; }
  printf '%s\n%s\n' "$original_pw" "$original_pw" | docker exec -i "$CID" smbpasswd -s "$E2E_USER" >/dev/null || { fail S6 "password reset failed"; return; }
  E2E_PASS=$original_pw
  pass S6
}

s7_legacy_trash_preserved() {
  do_login || { fail S7 "login failed"; return; }
  container_sh 'mkdir -p /shares/dst/.smbwebclient-trash && printf legacy > /shares/dst/.smbwebclient-trash/keep' || { fail S7 "legacy fixture failed"; return; }
  call GET '/api/trash?share=dst' "$TOKEN"
  [ "$HTTP_CODE" = "200" ] && ! printf '%s' "$HTTP_BODY" | grep -q 'keep' || { fail S7 "legacy contents exposed"; return; }
  container_sh 'test "$(cat /shares/dst/.smbwebclient-trash/keep)" = legacy' || { fail S7 "legacy contents modified"; return; }
  # Corrupt metadata must not hide other entries or prevent explicit purge.
  local f="$TMP/s7-file.txt" id entry_dir entry
  printf 'discardable test copy\n' >"$f"
  upload dst "" s7-corrupt.txt "$f"
  [ "$HTTP_CODE" = "200" ] || { fail S7 "upload failed"; return; }
  call POST /api/delete "$TOKEN" '{"share":"dst","path":"s7-corrupt.txt"}'
  [ "$HTTP_CODE" = "200" ] || { fail S7 "capture failed"; return; }
  id=$(json_string id "$HTTP_BODY")
  entry_dir=$(find "$TMP/trash" -type d -name "$id" -print -quit)
  [ -n "$entry_dir" ] || { fail S7 "entry directory missing"; return; }
  # A valid JSON document with an invalid destination must not be restored.
  cp "$entry_dir/metadata.json" "$TMP/s7-metadata.json" || { fail S7 "metadata backup failed"; return; }
  local bad_path digest
  for bad_path in "../outside" ".smbwebclient-trash/keep" "s7-corrupt.txt:extra" ""; do
    sed 's|"original_path":"s7-corrupt.txt"|"original_path":"'"$bad_path"'"|' "$TMP/s7-metadata.json" >"$entry_dir/metadata.json"
    call POST /api/trash/restore "$TOKEN" "{\"share\":\"dst\",\"id\":\"$id\"}"
    [ "$HTTP_CODE" = "400" ] && [ -f "$entry_dir/ready" ] || { fail S7 "invalid restore path HTTP $HTTP_CODE"; return; }
  done
  # A syntactically valid but incorrect digest must not publish the payload.
  digest=$(json_string sha256 "$(cat "$TMP/s7-metadata.json")")
  [ -n "$digest" ] || { fail S7 "missing digest"; return; }
  sed "s/$digest/$(printf '%064d' 0)/" "$TMP/s7-metadata.json" >"$entry_dir/metadata.json"
  call POST /api/trash/restore "$TOKEN" "{\"share\":\"dst\",\"id\":\"$id\"}"
  [ "$HTTP_CODE" = "502" ] && [ -f "$entry_dir/ready" ] || { fail S7 "incorrect digest accepted"; return; }
  container_sh 'test ! -e /shares/dst/s7-corrupt.txt && test ! -e /shares/outside && test "$(cat /shares/dst/.smbwebclient-trash/keep)" = legacy' || { fail S7 "invalid metadata modified remote data"; return; }
  printf '{broken' >"$entry_dir/metadata.json"
  call GET '/api/trash?share=dst' "$TOKEN"
  entry=$(trash_entry "$HTTP_BODY" "$id")
  [ "$HTTP_CODE" = "200" ] && printf '%s' "$entry" | grep -q '"incomplete":true' || { fail S7 "corrupt metadata poisoned list"; return; }
  call POST /api/trash/purge "$TOKEN" "{\"share\":\"dst\",\"id\":\"$id\"}"
  [ "$HTTP_CODE" = "200" ] || { fail S7 "corrupt entry purge failed"; return; }

  # SMB named streams must stay intact when capture cannot preserve them.
  upload dst "" s7-ads.txt "$f"
  [ "$HTTP_CODE" = "200" ] || { fail S7 "ADS base upload failed"; return; }
  container_sh 'printf alternate > /tmp/ads-fixture' || { fail S7 "ADS fixture failed"; return; }
  docker exec "$CID" smbclient //127.0.0.1/dst -U "$E2E_USER%$E2E_PASS" -c 'put /tmp/ads-fixture s7-ads.txt:extra' >/dev/null 2>&1 || { fail S7 "ADS creation failed"; return; }
  call POST /api/delete "$TOKEN" '{"share":"dst","path":"s7-ads.txt"}'
  [ "$HTTP_CODE" = "409" ] || { fail S7 "ADS deletion returned HTTP $HTTP_CODE"; return; }
  docker exec "$CID" smbclient //127.0.0.1/dst -U "$E2E_USER%$E2E_PASS" -c 'get s7-ads.txt:extra /tmp/ads-out' >/dev/null 2>&1 && container_sh 'cmp /tmp/ads-fixture /tmp/ads-out' || { fail S7 "ADS lost"; return; }
  # A server-side refusal must not consume the original or fill the local trash.
  upload dst "" s7-readonly.txt "$f"
  [ "$HTTP_CODE" = "200" ] || { fail S7 "read-only base upload failed"; return; }
  docker exec "$CID" smbclient //127.0.0.1/dst -U "$E2E_USER%$E2E_PASS" -c 'setmode s7-readonly.txt +r' >/dev/null 2>&1 || { fail S7 "read-only fixture failed"; return; }
  call POST /api/delete "$TOKEN" '{"share":"dst","path":"s7-readonly.txt"}'
  [ "$HTTP_CODE" != "200" ] && [ "$HTTP_CODE" != "000" ] || { fail S7 "read-only deletion not rejected"; return; }
  call GET '/api/trash?share=dst' "$TOKEN"
  [ "$HTTP_CODE" = "200" ] && ! printf '%s' "$HTTP_BODY" | grep -q 's7-readonly.txt' || { fail S7 "rejected deletion left a trash entry"; return; }
  download dst s7-readonly.txt "$TMP/s7-readonly-out"
  [ "$HTTP_CODE" = "200" ] && cmp -s "$f" "$TMP/s7-readonly-out" || { fail S7 "read-only source lost"; return; }
  # Samba may expose POSIX symlinks as ordinary files. The target must survive.
  upload src "" s7-link-target.txt "$f"
  [ "$HTTP_CODE" = "200" ] || { fail S7 "symlink target upload failed"; return; }
  container_sh 'ln -s s7-link-target.txt /shares/src/s7-link.txt' || { fail S7 "symlink fixture failed"; return; }
  call POST /api/delete "$TOKEN" '{"share":"src","path":"s7-link.txt"}'
  local link_delete_code=$HTTP_CODE
  download src s7-link-target.txt "$TMP/s7-link-out"
  [ "$HTTP_CODE" = "200" ] && cmp -s "$f" "$TMP/s7-link-out" || { fail S7 "symlink target lost (delete HTTP $link_delete_code)"; return; }
  [ "$link_delete_code" != "000" ] || { fail S7 "symlink request disconnected"; return; }
  if [ "$link_delete_code" = "200" ]; then
    container_sh 'test ! -L /shares/src/s7-link.txt' || { fail S7 "reported deleted symlink still exists"; return; }
  fi
  pass S7
}

s12_trash_contention() {
  local job state op body code
  do_login || { fail S12 "login failed"; return; }
  container_sh 'mkdir /shares/dst/s12-tree && chmod 0777 /shares/dst/s12-tree && printf keep > /shares/dst/s12-tree/keep && printf keep > /shares/dst/s12-file && chmod 0666 /shares/dst/s12-tree/keep /shares/dst/s12-file' || { fail S12 "fixture failed"; return; }
  if (
    docker pause "$CID" >/dev/null || exit 1
    trap 'docker unpause "$CID" >/dev/null' EXIT
    call POST /api/delete "$TOKEN" '{"share":"dst","path":"s12-tree","is_dir":true}'
    job=$(json_string job_id "$HTTP_BODY")
    [ "$HTTP_CODE" = 202 ] && [ -n "$job" ] || exit 1
    for _ in {1..50}; do
      call GET "/api/jobs?id=$job" "$TOKEN"
      state=$(json_string state "$HTTP_BODY")
      [ "$state" = running ] && break
      sleep 0.1
    done
    [ "$state" = running ] || exit 1
    sleep 0.2
    for op in delete trash/restore trash/purge; do
      body='{"share":"dst","id":"x-file.txt-0123456789abcdef0123456789abcdef"}'
      [ "$op" != delete ] || body='{"share":"dst","path":"s12-file","is_dir":false}'
      code=$(curl -sS --noproxy '*' --max-time 2 -o /dev/null -w '%{http_code}' -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' --data-binary "$body" "$BASE/api/$op") || exit 1
      [ "$code" = 409 ] || exit 1
    done
    call GET "/api/jobs?id=$job" "$TOKEN"
    [ "$HTTP_CODE" = 200 ] && [ "$(json_string state "$HTTP_BODY")" = running ] || exit 1
    call POST /api/jobs/cancel "$TOKEN" "{\"id\":\"$job\"}"
    [ "$HTTP_CODE" = 200 ] || exit 1
    docker unpause "$CID" >/dev/null || exit 1
    trap - EXIT
    wait_job "$TOKEN" "$job" && [ "$JOB_STATE" = cancelled ] &&
      container_sh 'test "$(cat /shares/dst/s12-tree/keep)" = keep && test "$(cat /shares/dst/s12-file)" = keep'
  ); then pass S12 "contending trash mutations rejected; cancellation and sources preserved"
  else fail S12 "trash contention or cancellation failed"; fi
}

s9_transport() {
  local f="$TMP/s9-file.txt" out="$TMP/s9-download.txt" n
  # Prove Samba really accepts a guest mapping with unsigned client protection.
  docker exec "$CID" smbclient //127.0.0.1/guest -U unknown-s9%wrong --option='client signing=disabled' -c ls >"$TMP/s9-guest.log" 2>&1 &&
    grep -q 'guest-proof.txt' "$TMP/s9-guest.log" || { fail S9 "guest control failed"; return; }
  call POST /api/login "" "{\"server\":\"$SMB_SERVER\",\"user\":\"unknown-s9\",\"password\":\"wrong\"}"
  [ "$HTTP_CODE" = "403" ] && printf '%s' "$HTTP_BODY" | grep -q 'SMB signing required' || { fail S9 "guest login not rejected with signing error ($HTTP_CODE)"; return; }
  do_login || { fail S9 "authenticated login failed"; return; }
  printf 'encrypted share payload\n' >"$f"
  upload sealed "" s9-file.txt "$f"
  [ "$HTTP_CODE" = "200" ] || { fail S9 "encrypted upload HTTP $HTTP_CODE"; return; }
  download sealed s9-file.txt "$out"
  [ "$HTTP_CODE" = "200" ] && cmp -s "$f" "$out" || { fail S9 "encrypted download failed"; return; }
  # Verify the same credentials can use SMB2 but not the encrypted share.
  docker exec "$CID" smbclient //127.0.0.1/src -U "$E2E_USER%$E2E_PASS" -m SMB2_10 -c ls >"$TMP/s9-smb2.log" 2>&1 ||
    { fail S9 "SMB2 control failed"; return; }
  if docker exec "$CID" smbclient //127.0.0.1/sealed -U "$E2E_USER%$E2E_PASS" -m SMB2_10 -c ls >"$TMP/s9-sealed-smb2.log" 2>&1; then
    fail S9 "encrypted share accepted SMB2 without encryption"; return
  fi
  # One failure is already counted. Hold Samba so only four concurrent
  # attempts can enter it; the other eight must return 429 before unpausing.
  if (
    docker pause "$CID" >/dev/null || exit 1
    trap 'docker unpause "$CID" >/dev/null' EXIT
    for n in {1..12}; do
      curl -sS --noproxy '*' --max-time 20 -o /dev/null -w '%{http_code}\n' -H 'Content-Type: application/json' --data-binary "{\"server\":\"$SMB_SERVER\",\"user\":\"unknown-s9\",\"password\":\"wrong\"}" "$BASE/api/login" >"$TMP/s9-login-$n" &
    done
    for _ in {1..50}; do
      [ "$(grep -l '^429
  if do_login || [ "$HTTP_CODE" != "429" ]; then
    fail S9 "five guest failures did not trigger login lockout"; return
  fi
  pass S9 "unsigned guest rejected; encrypted share verified; lockout enforced"
}

s10_discover_intent() {
  local args=(-sS --noproxy '*' --max-time 10 -w '%{http_code}' "$BASE/api/discover")
  local intent=(-H 'X-SMBWebClient-Discover: 1')
  [ "$(curl "${args[@]}" -o /dev/null)" = 403 ] &&
    [ "$(curl "${args[@]}" -o /dev/null -H 'X-SMBWebClient-Discover: 0')" = 403 ] &&
    [ "$(curl "${args[@]}" -o /dev/null "${intent[@]}" -H 'Origin: https://example.invalid')" = 403 ] &&
    [ "$(curl "${args[@]}" -o /dev/null "${intent[@]}" -H 'Host: example.invalid')" = 403 ] &&
    [ "$(curl "${args[@]}" -o /dev/null -X OPTIONS -H 'Origin: https://example.invalid' -H 'Access-Control-Request-Method: GET' -H 'Access-Control-Request-Headers: x-smbwebclient-discover')" = 403 ] ||
    { fail S10 "discovery request without local intent accepted"; return; }
  # Both requests start inside the cooldown; exactly one may discover.
  curl "${args[@]}" "${intent[@]}" -o "$TMP/discover-a" >"$TMP/discover-code-a" &
  local first=$! second
  curl "${args[@]}" "${intent[@]}" -o "$TMP/discover-b" >"$TMP/discover-code-b" &
  second=$!
  wait "$first" && wait "$second" || { fail S10 "local discovery failed"; return; }
  case "$(cat "$TMP/discover-code-a") $(cat "$TMP/discover-code-b")" in
    "200 429") grep -q '"servers":\[' "$TMP/discover-a" || { fail S10 "invalid discovery result"; return; } ;;
    "429 200") grep -q '"servers":\[' "$TMP/discover-b" || { fail S10 "invalid discovery result"; return; } ;;
    *) fail S10 "local discovery or cooldown failed"; return ;;
  esac
  pass S10 "discovery intent, origin, host and cooldown"
}

s11_browser_download() {
  if [ "${SMBWEBCLIENT_E2E_BROWSER:-0}" != "1" ]; then
    skip S11 "set SMBWEBCLIENT_E2E_BROWSER=1 to run native Chrome downloads"
    return
  fi
  local hash
  docker exec "$CID" sh -c 'truncate -s 256M /shares/src/browser-large.bin && touch /shares/src/browser-empty.txt && sha256sum /shares/src/browser-large.bin' >"$TMP/browser-hash" ||
    { fail S11 "browser fixtures failed"; return; }
  hash=$(cut -d' ' -f1 "$TMP/browser-hash")
  do_login || { fail S11 "login failed"; return; }
  local url="$BASE/api/download" form="token=$TOKEN&share=src&path=browser-empty.txt"
  local args=(-sS --noproxy '*' -o /dev/null -w '%{http_code}' -H 'Content-Type: application/x-www-form-urlencoded')
  [ "$(curl "${args[@]}" --data "$form" -H 'Origin: https://example.invalid' "$url")" = 403 ] &&
    [ "$(curl "${args[@]}" --data 'share=src&path=browser-empty.txt' "$url")" = 401 ] &&
    [ "$(curl "${args[@]}" --data 'share=src&path=browser-empty.txt' "$url?token=$TOKEN")" = 401 ] &&
    [ "$(curl "${args[@]}" --data "$form" "$url")" = 200 ] ||
    { fail S11 "form authentication or origin guard failed"; return; }
  node "$ROOT/test/browser-download.mjs" "$BASE" "$SMB_SERVER" "$E2E_USER" "$E2E_PASS" "$hash" ||
    { fail S11 "native browser download failed"; return; }
  pass S11 "native downloads and form authentication"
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
s5_directory_capture
s6_trash_isolation
s7_legacy_trash_preserved
s12_trash_contention
s8_slow_idle
s11_browser_download
s9_transport
s10_discover_intent

echo "SUMMARY: PASS=$PASS_COUNT FAIL=$FAIL_COUNT SKIP=$SKIP_COUNT"
if [ "$FAIL_COUNT" != "0" ]; then
  tail -n 40 "$TMP/server.log" >&2 || true
  docker exec "$CID" sh -c 'tail -n 40 /var/log/samba/log.*' >&2 || true
  exit 1
fi
exit 0
 "$TMP"/s9-login-* | wc -l)" = 8 ] && break
      sleep 0.1
    done
    [ "$(grep -l '^429
  if do_login || [ "$HTTP_CODE" != "429" ]; then
    fail S9 "five guest failures did not trigger login lockout"; return
  fi
  pass S9 "unsigned guest rejected; encrypted share verified; lockout enforced"
}

s10_discover_intent() {
  local args=(-sS --noproxy '*' --max-time 10 -w '%{http_code}' "$BASE/api/discover")
  local intent=(-H 'X-SMBWebClient-Discover: 1')
  [ "$(curl "${args[@]}" -o /dev/null)" = 403 ] &&
    [ "$(curl "${args[@]}" -o /dev/null -H 'X-SMBWebClient-Discover: 0')" = 403 ] &&
    [ "$(curl "${args[@]}" -o /dev/null "${intent[@]}" -H 'Origin: https://example.invalid')" = 403 ] &&
    [ "$(curl "${args[@]}" -o /dev/null "${intent[@]}" -H 'Host: example.invalid')" = 403 ] &&
    [ "$(curl "${args[@]}" -o /dev/null -X OPTIONS -H 'Origin: https://example.invalid' -H 'Access-Control-Request-Method: GET' -H 'Access-Control-Request-Headers: x-smbwebclient-discover')" = 403 ] ||
    { fail S10 "discovery request without local intent accepted"; return; }
  # Both requests start inside the cooldown; exactly one may discover.
  curl "${args[@]}" "${intent[@]}" -o "$TMP/discover-a" >"$TMP/discover-code-a" &
  local first=$! second
  curl "${args[@]}" "${intent[@]}" -o "$TMP/discover-b" >"$TMP/discover-code-b" &
  second=$!
  wait "$first" && wait "$second" || { fail S10 "local discovery failed"; return; }
  case "$(cat "$TMP/discover-code-a") $(cat "$TMP/discover-code-b")" in
    "200 429") grep -q '"servers":\[' "$TMP/discover-a" || { fail S10 "invalid discovery result"; return; } ;;
    "429 200") grep -q '"servers":\[' "$TMP/discover-b" || { fail S10 "invalid discovery result"; return; } ;;
    *) fail S10 "local discovery or cooldown failed"; return ;;
  esac
  pass S10 "discovery intent, origin, host and cooldown"
}

s11_browser_download() {
  if [ "${SMBWEBCLIENT_E2E_BROWSER:-0}" != "1" ]; then
    skip S11 "set SMBWEBCLIENT_E2E_BROWSER=1 to run native Chrome downloads"
    return
  fi
  local hash
  docker exec "$CID" sh -c 'truncate -s 256M /shares/src/browser-large.bin && touch /shares/src/browser-empty.txt && sha256sum /shares/src/browser-large.bin' >"$TMP/browser-hash" ||
    { fail S11 "browser fixtures failed"; return; }
  hash=$(cut -d' ' -f1 "$TMP/browser-hash")
  do_login || { fail S11 "login failed"; return; }
  local url="$BASE/api/download" form="token=$TOKEN&share=src&path=browser-empty.txt"
  local args=(-sS --noproxy '*' -o /dev/null -w '%{http_code}' -H 'Content-Type: application/x-www-form-urlencoded')
  [ "$(curl "${args[@]}" --data "$form" -H 'Origin: https://example.invalid' "$url")" = 403 ] &&
    [ "$(curl "${args[@]}" --data 'share=src&path=browser-empty.txt' "$url")" = 401 ] &&
    [ "$(curl "${args[@]}" --data 'share=src&path=browser-empty.txt' "$url?token=$TOKEN")" = 401 ] &&
    [ "$(curl "${args[@]}" --data "$form" "$url")" = 200 ] ||
    { fail S11 "form authentication or origin guard failed"; return; }
  node "$ROOT/test/browser-download.mjs" "$BASE" "$SMB_SERVER" "$E2E_USER" "$E2E_PASS" "$hash" ||
    { fail S11 "native browser download failed"; return; }
  pass S11 "native downloads and form authentication"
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
s5_directory_capture
s6_trash_isolation
s7_legacy_trash_preserved
s12_trash_contention
s8_slow_idle
s11_browser_download
s9_transport
s10_discover_intent

echo "SUMMARY: PASS=$PASS_COUNT FAIL=$FAIL_COUNT SKIP=$SKIP_COUNT"
if [ "$FAIL_COUNT" != "0" ]; then
  tail -n 40 "$TMP/server.log" >&2 || true
  docker exec "$CID" sh -c 'tail -n 40 /var/log/samba/log.*' >&2 || true
  exit 1
fi
exit 0
 "$TMP"/s9-login-* | wc -l)" = 8 ] || exit 1
    docker unpause "$CID" >/dev/null || exit 1
    trap - EXIT
    wait
    [ "$(grep -l '^403
  if do_login || [ "$HTTP_CODE" != "429" ]; then
    fail S9 "five guest failures did not trigger login lockout"; return
  fi
  pass S9 "unsigned guest rejected; encrypted share verified; lockout enforced"
}

s10_discover_intent() {
  local args=(-sS --noproxy '*' --max-time 10 -w '%{http_code}' "$BASE/api/discover")
  local intent=(-H 'X-SMBWebClient-Discover: 1')
  [ "$(curl "${args[@]}" -o /dev/null)" = 403 ] &&
    [ "$(curl "${args[@]}" -o /dev/null -H 'X-SMBWebClient-Discover: 0')" = 403 ] &&
    [ "$(curl "${args[@]}" -o /dev/null "${intent[@]}" -H 'Origin: https://example.invalid')" = 403 ] &&
    [ "$(curl "${args[@]}" -o /dev/null "${intent[@]}" -H 'Host: example.invalid')" = 403 ] &&
    [ "$(curl "${args[@]}" -o /dev/null -X OPTIONS -H 'Origin: https://example.invalid' -H 'Access-Control-Request-Method: GET' -H 'Access-Control-Request-Headers: x-smbwebclient-discover')" = 403 ] ||
    { fail S10 "discovery request without local intent accepted"; return; }
  # Both requests start inside the cooldown; exactly one may discover.
  curl "${args[@]}" "${intent[@]}" -o "$TMP/discover-a" >"$TMP/discover-code-a" &
  local first=$! second
  curl "${args[@]}" "${intent[@]}" -o "$TMP/discover-b" >"$TMP/discover-code-b" &
  second=$!
  wait "$first" && wait "$second" || { fail S10 "local discovery failed"; return; }
  case "$(cat "$TMP/discover-code-a") $(cat "$TMP/discover-code-b")" in
    "200 429") grep -q '"servers":\[' "$TMP/discover-a" || { fail S10 "invalid discovery result"; return; } ;;
    "429 200") grep -q '"servers":\[' "$TMP/discover-b" || { fail S10 "invalid discovery result"; return; } ;;
    *) fail S10 "local discovery or cooldown failed"; return ;;
  esac
  pass S10 "discovery intent, origin, host and cooldown"
}

s11_browser_download() {
  if [ "${SMBWEBCLIENT_E2E_BROWSER:-0}" != "1" ]; then
    skip S11 "set SMBWEBCLIENT_E2E_BROWSER=1 to run native Chrome downloads"
    return
  fi
  local hash
  docker exec "$CID" sh -c 'truncate -s 256M /shares/src/browser-large.bin && touch /shares/src/browser-empty.txt && sha256sum /shares/src/browser-large.bin' >"$TMP/browser-hash" ||
    { fail S11 "browser fixtures failed"; return; }
  hash=$(cut -d' ' -f1 "$TMP/browser-hash")
  do_login || { fail S11 "login failed"; return; }
  local url="$BASE/api/download" form="token=$TOKEN&share=src&path=browser-empty.txt"
  local args=(-sS --noproxy '*' -o /dev/null -w '%{http_code}' -H 'Content-Type: application/x-www-form-urlencoded')
  [ "$(curl "${args[@]}" --data "$form" -H 'Origin: https://example.invalid' "$url")" = 403 ] &&
    [ "$(curl "${args[@]}" --data 'share=src&path=browser-empty.txt' "$url")" = 401 ] &&
    [ "$(curl "${args[@]}" --data 'share=src&path=browser-empty.txt' "$url?token=$TOKEN")" = 401 ] &&
    [ "$(curl "${args[@]}" --data "$form" "$url")" = 200 ] ||
    { fail S11 "form authentication or origin guard failed"; return; }
  node "$ROOT/test/browser-download.mjs" "$BASE" "$SMB_SERVER" "$E2E_USER" "$E2E_PASS" "$hash" ||
    { fail S11 "native browser download failed"; return; }
  pass S11 "native downloads and form authentication"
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
s5_directory_capture
s6_trash_isolation
s7_legacy_trash_preserved
s12_trash_contention
s8_slow_idle
s11_browser_download
s9_transport
s10_discover_intent

echo "SUMMARY: PASS=$PASS_COUNT FAIL=$FAIL_COUNT SKIP=$SKIP_COUNT"
if [ "$FAIL_COUNT" != "0" ]; then
  tail -n 40 "$TMP/server.log" >&2 || true
  docker exec "$CID" sh -c 'tail -n 40 /var/log/samba/log.*' >&2 || true
  exit 1
fi
exit 0
 "$TMP"/s9-login-* | wc -l)" = 4 ]
  ); then :; else fail S9 "concurrent guest failure budget exceeded"; return; fi
  if do_login || [ "$HTTP_CODE" != "429" ]; then
    fail S9 "five guest failures did not trigger login lockout"; return
  fi
  pass S9 "unsigned guest rejected; encrypted share verified; lockout enforced"
}

s10_discover_intent() {
  local args=(-sS --noproxy '*' --max-time 10 -w '%{http_code}' "$BASE/api/discover")
  local intent=(-H 'X-SMBWebClient-Discover: 1')
  [ "$(curl "${args[@]}" -o /dev/null)" = 403 ] &&
    [ "$(curl "${args[@]}" -o /dev/null -H 'X-SMBWebClient-Discover: 0')" = 403 ] &&
    [ "$(curl "${args[@]}" -o /dev/null "${intent[@]}" -H 'Origin: https://example.invalid')" = 403 ] &&
    [ "$(curl "${args[@]}" -o /dev/null "${intent[@]}" -H 'Host: example.invalid')" = 403 ] &&
    [ "$(curl "${args[@]}" -o /dev/null -X OPTIONS -H 'Origin: https://example.invalid' -H 'Access-Control-Request-Method: GET' -H 'Access-Control-Request-Headers: x-smbwebclient-discover')" = 403 ] ||
    { fail S10 "discovery request without local intent accepted"; return; }
  # Both requests start inside the cooldown; exactly one may discover.
  curl "${args[@]}" "${intent[@]}" -o "$TMP/discover-a" >"$TMP/discover-code-a" &
  local first=$! second
  curl "${args[@]}" "${intent[@]}" -o "$TMP/discover-b" >"$TMP/discover-code-b" &
  second=$!
  wait "$first" && wait "$second" || { fail S10 "local discovery failed"; return; }
  case "$(cat "$TMP/discover-code-a") $(cat "$TMP/discover-code-b")" in
    "200 429") grep -q '"servers":\[' "$TMP/discover-a" || { fail S10 "invalid discovery result"; return; } ;;
    "429 200") grep -q '"servers":\[' "$TMP/discover-b" || { fail S10 "invalid discovery result"; return; } ;;
    *) fail S10 "local discovery or cooldown failed"; return ;;
  esac
  pass S10 "discovery intent, origin, host and cooldown"
}

s11_browser_download() {
  if [ "${SMBWEBCLIENT_E2E_BROWSER:-0}" != "1" ]; then
    skip S11 "set SMBWEBCLIENT_E2E_BROWSER=1 to run native Chrome downloads"
    return
  fi
  local hash
  docker exec "$CID" sh -c 'truncate -s 256M /shares/src/browser-large.bin && touch /shares/src/browser-empty.txt && sha256sum /shares/src/browser-large.bin' >"$TMP/browser-hash" ||
    { fail S11 "browser fixtures failed"; return; }
  hash=$(cut -d' ' -f1 "$TMP/browser-hash")
  do_login || { fail S11 "login failed"; return; }
  local url="$BASE/api/download" form="token=$TOKEN&share=src&path=browser-empty.txt"
  local args=(-sS --noproxy '*' -o /dev/null -w '%{http_code}' -H 'Content-Type: application/x-www-form-urlencoded')
  [ "$(curl "${args[@]}" --data "$form" -H 'Origin: https://example.invalid' "$url")" = 403 ] &&
    [ "$(curl "${args[@]}" --data 'share=src&path=browser-empty.txt' "$url")" = 401 ] &&
    [ "$(curl "${args[@]}" --data 'share=src&path=browser-empty.txt' "$url?token=$TOKEN")" = 401 ] &&
    [ "$(curl "${args[@]}" --data "$form" "$url")" = 200 ] ||
    { fail S11 "form authentication or origin guard failed"; return; }
  node "$ROOT/test/browser-download.mjs" "$BASE" "$SMB_SERVER" "$E2E_USER" "$E2E_PASS" "$hash" ||
    { fail S11 "native browser download failed"; return; }
  pass S11 "native downloads and form authentication"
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
s5_directory_capture
s6_trash_isolation
s7_legacy_trash_preserved
s12_trash_contention
s8_slow_idle
s11_browser_download
s9_transport
s10_discover_intent

echo "SUMMARY: PASS=$PASS_COUNT FAIL=$FAIL_COUNT SKIP=$SKIP_COUNT"
if [ "$FAIL_COUNT" != "0" ]; then
  tail -n 40 "$TMP/server.log" >&2 || true
  docker exec "$CID" sh -c 'tail -n 40 /var/log/samba/log.*' >&2 || true
  exit 1
fi
exit 0
