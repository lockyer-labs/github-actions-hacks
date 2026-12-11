#!/usr/bin/env bash
set -euo pipefail

if [ "$(uname -s)" != Linux ]; then
  echo "::notice::nodiscard only applies to Linux runners, so it did nothing here."
  exit 0
fi

for mount in $INPUT_MOUNTS; do
  if ! options=$(findmnt -no OPTIONS "$mount"); then
    echo "::warning::$mount is not a mount point, so it was skipped."
    continue
  fi
  if tr ',' '\n' <<< "$options" | grep -qx discard; then
    sudo mount -o remount,nodiscard "$mount"
    echo "Turned off online discard on $mount"
  else
    echo "$mount is not mounted with discard, so there is nothing to do."
  fi
done
