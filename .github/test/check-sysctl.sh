#!/usr/bin/env bash
set -euo pipefail

fail() { echo "::error::$1"; exit 1; }

check() {
  local key=$1 expected=$2 actual
  actual=$(sysctl -n "$key")
  [ "$actual" = "$expected" ] || fail "$key is $actual, expected $expected"
  echo "ok: $key = $actual"
}

check vm.dirty_background_ratio "${EXPECTED_DIRTY_BACKGROUND_RATIO:-50}"
check vm.dirty_ratio "${EXPECTED_DIRTY_RATIO:-80}"
check vm.dirty_expire_centisecs "${EXPECTED_DIRTY_EXPIRE_CENTISECS:-60000}"
check vm.dirty_writeback_centisecs "${EXPECTED_DIRTY_WRITEBACK_CENTISECS:-60000}"
