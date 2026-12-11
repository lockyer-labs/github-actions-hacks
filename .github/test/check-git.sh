#!/usr/bin/env bash
set -euo pipefail

fail() { echo "::error::$1"; exit 1; }

[ "$(git config --system checkout.workers)" = 0 ] || fail "checkout.workers is not set in the system config"
echo "ok: checkout.workers is set in the system config"

workers=$(grep -c 'checkout--worker' "$TRACE" || true)
[ "$workers" -gt 0 ] || fail "actions/checkout did not start any parallel checkout workers"
echo "ok: actions/checkout started parallel checkout workers ($workers trace lines)"

files=$(git -C "$CHECKOUT" ls-files | wc -l)
missing=$(git -C "$CHECKOUT" status --porcelain | wc -l)
[ "$missing" = 0 ] || fail "$missing of $files files differ from the commit after checkout"
echo "ok: all $files files match the commit"
