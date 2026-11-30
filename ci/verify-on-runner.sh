#!/usr/bin/env bash
set -euo pipefail

if jq -e 'any(.[]; .name == "vicinae" or .name == "onlinefix-linux-launcher" or .name == "codex-chatgpt-web")' "$1" >/dev/null; then
  sudo apparmor_parser -r <<'EOF'
abi <abi/4.0>,
include <tunables/global>
/nix/store/*-bubblewrap-*/bin/bwrap flags=(unconfined) {
  userns,
}
EOF
fi

if jq -e 'any(.[]; .name == "vicinae" or .name == "strata" or .name == "faf-client-bin" or .name == "onlinefix-linux-launcher" or .name == "codex-chatgpt-web")' "$1" >/dev/null; then
  exec nix shell --inputs-from . nixpkgs#xvfb-run nixpkgs#dbus --command python3 ci/verify.py "$@"
fi
exec python3 ci/verify.py "$@"
