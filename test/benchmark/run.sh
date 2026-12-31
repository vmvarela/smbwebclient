#!/usr/bin/env bash
# Standalone experiment; not a production pipeline.
set -euo pipefail
export LC_ALL=C
ROOT="$PWD"
WORK="$RUNNER_TEMP/smbbench"
mkdir -p "$WORK"/{v2,v3,share,trash,out}
test "$(git rev-parse v2.9.1^{})" = bdef6b9f7c7aeb7701f05fc0abfdfdcde74e395e
test "$(git rev-parse v3.0.0^{})" = 925fcbd61f926d40ed663361e18e5fa1ad85907a
git archive v2.9.1 | tar -x -C "$WORK/v2"
git archive v3.0.0 | tar -x -C "$WORK/v3"
# Source changes on this branch are profiling instrumentation only.
# Same source and optimization, varying only the negotiated write chunk cap.
cp src/libsmb2/client.zig "$WORK/client.original.zig"
for size in 1 2 4; do
  sed "s/MAX_WRITE_CHUNK: usize = 1024 \* 1024;/MAX_WRITE_CHUNK: usize = $size * 1024 * 1024;/" "$WORK/client.original.zig" > src/libsmb2/client.zig
  grep -F "MAX_WRITE_CHUNK: usize = $size * 1024 * 1024;" src/libsmb2/client.zig
  zig build -Dtarget=x86_64-linux-musl -Doptimize=ReleaseSafe -Dversion=4.0.0-bench
  cp zig-out/bin/smbwebclient "$WORK/smbwebclient-$size"
done
cp "$WORK/client.original.zig" src/libsmb2/client.zig
sha256sum "$WORK"/smbwebclient-{1,2,4} | tee "$WORK/out/zig-binary.sha256"
# The original direct-to-browser get returns zero bytes. Use its documented
# subclass configuration for a separate, cold-cache download comparison only.
cat > "$WORK/v2/benchmark-download.php" <<'PHP'
<?php
$SMBWEBCLIENT_CLASS = 'benchmark_download';
require __DIR__ . '/smbwebclient.php';
class benchmark_download extends smbwebclient {
    var $cfgCachePath = '/tmp/swc-benchmark-cache/';
}
$swc = new benchmark_download;
$swc->Run();
PHP
cat > "$WORK/v2/Dockerfile" <<'DOCKER'
# PHP 5 is required by the legacy script's pre-PHP-7 variable semantics.
FROM php:5.6-apache@sha256:0a40fd273961b99d8afe69a61a68c73c04bc0caa9de384d3b2dd9e7986eec86d
# Stretch archives are also signed by newer Debian keys absent from the old image.
COPY --from=debian:bookworm-slim /usr/share/keyrings/debian-archive-keyring.gpg /etc/apt/trusted.gpg.d/benchmark-current.gpg
# Main archive has a valid signature with this keyring; do not use expired security archive keys.
# This obsolete client is used only in the isolated benchmark namespace.
RUN rm -f /etc/apt/sources.list.d/* \
 && printf '%s\n' 'deb [check-valid-until=no] http://archive.debian.org/debian stretch main' > /etc/apt/sources.list \
 && apt-get update && apt-get install -y --no-install-recommends smbclient && rm -rf /var/lib/apt/lists/*
RUN sed -i 's/Listen 80/Listen 18079/' /etc/apache2/ports.conf && sed -i 's/:80>/:18079>/' /etc/apache2/sites-available/000-default.conf
RUN printf '[global]\nclient min protocol = SMB2\nclient max protocol = SMB3\n' > /etc/samba/smb.conf
RUN mkdir -p /tmp/swc-benchmark-cache && chown www-data:www-data /tmp/swc-benchmark-cache
COPY smbwebclient.php benchmark-download.php /var/www/html/
DOCKER
# Prefer the exact historical published image only if its revision is verified.
if docker pull ghcr.io/vmvarela/smbwebclient:3.0.0 && [ "$(docker inspect -f '{{index .Config.Labels "org.opencontainers.image.revision"}}' ghcr.io/vmvarela/smbwebclient:3.0.0)" = 925fcbd61f926d40ed663361e18e5fa1ad85907a ]; then
  docker tag ghcr.io/vmvarela/smbwebclient:3.0.0 smbbench-v3
  echo 'v3 published image with exact revision' | tee "$WORK/out/v3-build.txt"
else
  docker build -t smbbench-v3 "$WORK/v3"
  echo 'v3.0.0 source rebuild; runtime and Composer versions recorded, no historical lock file' | tee "$WORK/out/v3-build.txt"
fi
# A failed legacy image is reported separately; don't prevent v3-v4 results.
V2=0 # historical setup is not needed for this experiment
docker build -t smbbench-samba -f test/Dockerfile.samba test/
cat > "$WORK/smb.conf" <<'CONF'
[global]
workgroup = WORKGROUP
server role = standalone server
security = user
map to guest = Never
server min protocol = SMB2_02
server max protocol = SMB3_11
server signing = mandatory
load printers = no
printing = bsd
disable spoolss = yes
[bench]
path = /shares/bench
read only = no
valid users = alice
follow symlinks = no
CONF
cat > "$WORK/benchmark.ini" <<'INI'
display_errors=Off
log_errors=On
upload_max_filesize=128M
post_max_size=140M
memory_limit=256M
max_execution_time=120
INI
sed 's/^:80 {/:18080 {/' "$WORK/v3/Caddyfile" > "$WORK/Caddyfile"
chmod 0777 "$WORK/share"
chmod 0700 "$WORK/trash"
docker network create --internal smbbench-isolated
cleanup() {
  set +e
  for c in smbbench-2 smbbench-3 smbbench-4-1 smbbench-4-2 smbbench-4-4 smbbench-smb; do
    docker logs --tail 1000 "$c" > "$WORK/out/$c.log" 2>&1 || true
    docker rm -f "$c" >/dev/null 2>&1 || true
  done
  docker network rm smbbench-isolated >/dev/null 2>&1 || true
  sudo chown -R "$(id -u):$(id -g)" "$WORK/out"
}
trap cleanup EXIT
# All servers use one isolated network namespace and the same loopback Samba.
docker run -d --name smbbench-smb --network smbbench-isolated -v "$WORK/share:/shares/bench" -v "$WORK/smb.conf:/etc/samba/smb.conf:ro" smbbench-samba
if [ "$V2" = 1 ]; then
  docker run -d --name smbbench-2 --network container:smbbench-smb -v "$WORK/benchmark.ini:/usr/local/etc/php/conf.d/zz-benchmark.ini:ro" -e LANG=C smbbench-v2
fi
docker run -d --name smbbench-3 --network container:smbbench-smb -v "$WORK/Caddyfile:/app/Caddyfile:ro" -v "$WORK/benchmark.ini:/usr/local/etc/php/conf.d/zz-benchmark.ini:ro" -e SERVER_NAME=:18080 -e SMB_DEFAULT_SERVER=127.0.0.1 -e SMB_SERVER_LIST=127.0.0.1 -e APP_DEFAULT_LANGUAGE=en smbbench-v3
for spec in 1:18081 2:18082 4:18083; do
  size=${spec%:*}; port=${spec#*:}
  mkdir -m 0700 "$WORK/trash-$size"
  docker run -d --name "smbbench-4-$size" --user "$(id -u):$(id -g)" --network container:smbbench-smb -v "$WORK/smbwebclient-$size:/smbwebclient:ro" -v "$WORK/trash-$size:/trash" -e SMBWEBCLIENT_PORT="$port" -e SMBWEBCLIENT_TRASH_DIR=/trash --entrypoint /smbwebclient debian:bookworm-slim serve
done
{
  date -u
  uname -a
  lscpu
  free -m
  zig version
  docker version --format '{{.Server.Version}}'
  docker exec smbbench-smb smbd --version
  docker exec smbbench-smb testparm -s
  docker exec smbbench-3 php -v
  docker exec smbbench-3 php --ri smbclient
  docker exec smbbench-3 composer show icewind/smb --format=json
  docker exec smbbench-3 frankenphp version
  if [ "$V2" = 1 ]; then
    docker exec smbbench-2 php -v
    docker exec smbbench-2 smbclient --version
  fi
  docker inspect --format '{{.Name}} {{.Image}}' smbbench-smb smbbench-3 smbbench-4-1 smbbench-4-2 smbbench-4-4
  if [ "$V2" = 1 ]; then docker inspect --format '{{.Name}} {{.Image}}' smbbench-2; fi
} > "$WORK/out/environment.txt" 2>&1 || true
cat "$WORK/out/environment.txt"
sudo nsenter --net --target "$(docker inspect -f '{{.State.Pid}}' smbbench-smb)" python3 "$ROOT/test/benchmark/study.py" "$WORK" "$V2"
