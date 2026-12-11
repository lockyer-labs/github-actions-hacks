#!/usr/bin/env bash
set -euo pipefail

if [ "$(uname -s)" != Linux ]; then
  echo "::notice::Parallel checkout is only measured on Linux runners, so the action did nothing."
  exit 0
fi

# The system config, because actions/checkout runs git with HOME pointed at a temporary directory.
sudo git config --system checkout.workers "$INPUT_WORKERS"
echo "Set checkout.workers to $INPUT_WORKERS in $(git config --system --show-origin checkout.workers | cut -f1)"
