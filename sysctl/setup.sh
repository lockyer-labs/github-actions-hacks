#!/usr/bin/env bash
set -euo pipefail

if [ "$(uname -s)" != Linux ]; then
  echo "::notice::sysctl only applies to Linux runners, so it did nothing here."
  exit 0
fi

expire_cs=$((INPUT_DIRTY_EXPIRE_SECONDS * 100))
writeback_cs=$((INPUT_DIRTY_WRITEBACK_SECONDS * 100))

# Setting the ratio keys clears dirty_bytes/dirty_background_bytes automatically;
# writing 0 to the *_bytes keys directly returns EINVAL when ratio mode is already active.
sudo sysctl -w \
  "vm.dirty_background_ratio=$INPUT_DIRTY_BACKGROUND_RATIO" \
  "vm.dirty_ratio=$INPUT_DIRTY_RATIO" \
  "vm.dirty_expire_centisecs=$expire_cs" \
  "vm.dirty_writeback_centisecs=$writeback_cs"
