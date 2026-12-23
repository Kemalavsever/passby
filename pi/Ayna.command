#!/bin/zsh
set -eu
cd "$(dirname "$0")"
export PYTHONPATH="$PWD/../../open-vton"
export HF_HUB_OFFLINE=1 TRANSFORMERS_OFFLINE=1
socket_dir=$(mktemp -d)
trap 'ssh -S "$socket_dir/control" -O exit vitrin@passby.local 2>/dev/null || true; rmdir "$socket_dir"' EXIT
options=()
if [[ -f .pi-hosts ]]; then
  options=(-o "UserKnownHostsFile=$PWD/.pi-hosts" -o StrictHostKeyChecking=yes)
fi
ssh "${options[@]}" -M -S "$socket_dir/control" -fN -o ExitOnForwardFailure=yes -o ServerAliveInterval=15 -L 127.0.0.1:18787:127.0.0.1:8787 vitrin@passby.local
"$PYTHONPATH/.venv/bin/python" -u tryon_worker.py
