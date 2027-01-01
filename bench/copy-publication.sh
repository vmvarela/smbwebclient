# Append to the disposable Samba setup from test/e2e.sh.
# Use synthetic fixtures only. Benchmark branch; never merge this harness.
set -e
container_sh 'dd if=/dev/urandom of=/shares/src/bench-big.bin bs=1M count=64 status=none; mkdir /shares/src/bench-tree; for n in $(seq 1 1000); do printf small > "/shares/src/bench-tree/$n"; done'
restart_server() {
  kill "$SERVER_PID"
  wait "$SERVER_PID" || true
  for _ in {1..20}; do
    PORT=$((20000 + RANDOM % 40000))
    if ! (exec 3<>"/dev/tcp/127.0.0.1/$PORT") 2>/dev/null; then break; fi
  done
  BASE="http://127.0.0.1:$PORT"
  SMBWEBCLIENT_PORT="$PORT" SMBWEBCLIENT_TRASH_DIR="$TMP/trash" SMBWEBCLIENT_LEGACY_SAFE_SHARES="$SMB_SERVER/dst" "$1" serve >"$TMP/server.log" 2>&1 &
  SERVER_PID=$!
  for _ in {1..100}; do
    if curl -fsS --noproxy '*' "$BASE/" >/dev/null 2>&1; then
      do_login || fatal "benchmark login failed"
      return
    fi
    sleep 0.05
  done
  cat "$TMP/server.log" >&2
  fatal "benchmark server failed"
}
measure() {
  local variant=$1 round=$2 fixture=$3 start end
  start=$(date +%s%N)
  start_copy src "$fixture" dst "$fixture"
  [ "$COPY_CODE" = 202 ] && wait_job "$TOKEN" "$COPY_ID" 120 && [ "$JOB_STATE" = done ] || fatal "copy failed: $variant $fixture ${JOB_BODY:-}"
  end=$(date +%s%N)
  container_sh "diff -r /shares/src/$fixture /shares/dst/$fixture && rm -rf /shares/dst/$fixture"
  printf 'BENCH %s %s %s %s\n' "$variant" "$round" "$fixture" "$(( (end-start)/1000000 ))"
}
for round in {1..5}; do
  if (( round % 2 )); then order="baseline candidate"; else order="candidate baseline"; fi
  for variant in $order; do
    if [ "$variant" = baseline ]; then bin="$SMBWEBCLIENT_E2E_BIN"; else bin="$COPY_BENCH_CANDIDATE"; fi
    restart_server "$bin"
    measure "$variant" "$round" bench-big.bin
    measure "$variant" "$round" bench-tree
  done
done
