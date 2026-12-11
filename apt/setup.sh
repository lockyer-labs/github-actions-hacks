#!/usr/bin/env bash
set -euo pipefail

if [ "$(uname -s)" != Linux ] || ! command -v apt-get > /dev/null; then
  echo "::notice::This runner has no apt, so the action did nothing."
  exit 0
fi

sudo tee /etc/apt/apt.conf.d/99github-actions-hacks > /dev/null <<'EOF'
// Written by lockyer-labs/github-actions-hacks/apt: CI jobs never read these, so apt-get update skips them.
Acquire::Languages "none";
Acquire::PDiffs "false";
Acquire::IndexTargets::deb::DEP-11::DefaultEnabled "false";
Acquire::IndexTargets::deb::DEP-11-icons::DefaultEnabled "false";
Acquire::IndexTargets::deb::DEP-11-icons-small::DefaultEnabled "false";
Acquire::IndexTargets::deb::DEP-11-icons-hidpi::DefaultEnabled "false";
Acquire::IndexTargets::deb::CNF::DefaultEnabled "false";
EOF
echo "Wrote /etc/apt/apt.conf.d/99github-actions-hacks"

if [ "$INPUT_UBUNTU_SOURCES_ONLY" = true ]; then
  disabled=/etc/apt/sources.list.d.disabled
  sudo mkdir -p "$disabled"
  for source in /etc/apt/sources.list.d/*; do
    [ -e "$source" ] || continue
    # ubuntu.sources holds Ubuntu's own archive on 24.04 and later; 22.04 keeps it in /etc/apt/sources.list.
    [ "$(basename "$source")" = ubuntu.sources ] && continue
    sudo mv "$source" "$disabled/"
    echo "Turned off $(basename "$source"), moved to $disabled"
  done
fi

if [ "$INPUT_UPDATE" = true ]; then
  sudo apt-get update
fi
