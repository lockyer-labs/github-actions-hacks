#!/usr/bin/env bash
set -euo pipefail

if [ "$(uname -s)" != Linux ] || ! command -v docker > /dev/null || ! systemctl list-unit-files docker.service > /dev/null 2>&1; then
  echo "::notice::This runner has no Docker service to configure, so the action did nothing."
  exit 0
fi

ram_dir=/mnt/docker-ram

# Both settings only take effect when Docker starts, and metacopy only applies to overlay mounts made after it is set.
sudo systemctl stop docker.socket docker containerd 2>/dev/null || true

if [ "$INPUT_METACOPY" = true ]; then
  sudo modprobe overlay
  echo Y | sudo tee /sys/module/overlay/parameters/metacopy > /dev/null
fi

if [ "$INPUT_RAM_DISK" = true ]; then
  sudo mkdir -p "$ram_dir"
  mountpoint -q "$ram_dir" || sudo mount -t tmpfs -o "size=$INPUT_RAM_DISK_SIZE,mode=0711" tmpfs "$ram_dir"
  config=/etc/docker/daemon.json
  current=$(sudo cat "$config" 2>/dev/null || true)
  sudo mkdir -p /etc/docker
  jq --arg root "$ram_dir" '. + {"data-root": $root}' <<< "${current:-"{}"}" | sudo tee "$config" > /dev/null
fi

sudo systemctl start containerd docker

root=$(docker info --format '{{.DockerRootDir}}')
status=$(docker info --format '{{range .DriverStatus}}{{index . 0}}: {{index . 1}}{{"\n"}}{{end}}')
echo "Docker data directory: $root"
echo "$status"
if [ "$INPUT_RAM_DISK" = true ] && [ "$root" != "$ram_dir" ]; then
  echo "::warning::Docker did not move its data directory to the RAM disk; it is using $root."
fi
if [ "$INPUT_METACOPY" = true ] && ! grep -qx 'Using metacopy: true' <<< "$status"; then
  echo "::warning::Docker is not using overlay metacopy. Its storage driver may not be overlay2."
fi
echo "data-root=$root" >> "$GITHUB_OUTPUT"
