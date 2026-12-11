#!/usr/bin/env bash
set -euo pipefail

fail() { echo "::error::$1"; exit 1; }

[ -f /etc/apt/apt.conf.d/99github-actions-hacks ] || fail "the apt settings were not written"
[ "$(apt-config dump --format '%v%n' Acquire::Languages)" = none ] || fail "apt still downloads translations"
echo "ok: apt picks up the settings"

skipped=$(find /var/lib/apt/lists -name '*Translation-*' -o -name '*dep11*' -o -name '*cnf*' | wc -l)
[ "$skipped" = 0 ] || fail "apt-get update still downloaded $skipped translation, AppStream or command-not-found indexes"
echo "ok: apt-get update skipped translations, AppStream and command-not-found indexes"

if [ "$UBUNTU_SOURCES_ONLY" = true ]; then
  others=$(find /etc/apt/sources.list.d -mindepth 1 ! -name ubuntu.sources | wc -l)
  [ "$others" = 0 ] || fail "$others other package sources are still on"
  echo "ok: only Ubuntu's package sources are on"
fi

sudo apt-get install -y -qq hello > /dev/null
hello > /dev/null || fail "a package installed after the action doesn't run"
echo "ok: installing a package still works"
