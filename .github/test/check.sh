#!/usr/bin/env bash
set -euo pipefail

fail() { echo "::error::$1"; exit 1; }

if findmnt -no OPTIONS / | tr ',' '\n' | grep -qx discard; then
  fail "/ is still mounted with discard"
fi
echo "ok: / is mounted without discard"

[ "$DATA_ROOT" = /mnt/docker-ram ] || fail "the data-root output is $DATA_ROOT"
[ "$(docker info --format '{{.DockerRootDir}}')" = /mnt/docker-ram ] || fail "Docker is not using the RAM disk"
[ "$(findmnt -no FSTYPE /mnt/docker-ram)" = tmpfs ] || fail "/mnt/docker-ram is not a tmpfs"
echo "ok: Docker keeps its data on the RAM disk"

docker info --format '{{range .DriverStatus}}{{index . 0}}: {{index . 1}}{{"\n"}}{{end}}' | grep -qx 'Using metacopy: true' \
  || fail "Docker is not using overlay metacopy"
echo "ok: Docker uses overlay metacopy"

context=$(mktemp -d)
cat > "$context/Dockerfile" <<'EOF'
FROM mirror.gcr.io/library/node:24-slim
RUN chown -R node:node /usr/local && test "$(stat -c %U /usr/local/bin/node)" = node
EOF
docker build --no-cache -q -t hacks-check "$context" > /dev/null
[ "$(docker run --rm hacks-check stat -c %U /usr/local/bin/node)" = node ] || fail "the chown layer did not keep its owner"
echo "ok: a build with a chown -R layer works"
