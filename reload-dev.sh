#!/bin/bash
# Fast iteration: build the module in-tree (with -DDEBUG) and hot-swap it via
# insmod, skipping the slow DKMS reinstall. Works here because the running kernel
# has CONFIG_MODULE_SIG_FORCE unset and lockdown=none (unsigned insmod allowed),
# even with SecureBoot on. Use build.sh for the permanent DKMS install.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"

echo "==> Building (debug)"
make -C "/lib/modules/$(uname -r)/build" M="$ROOT" \
     KCFLAGS=-DDEBUG modules >/dev/null

echo "==> Reloading hid_fanatec"
sudo modprobe -r hid_fanatec 2>/dev/null || true
sudo insmod "$ROOT/hid-fanatec.ko"

echo "==> Loaded: $(sudo modinfo -F srcversion "$ROOT/hid-fanatec.ko")"
lsmod | grep -q hid_fanatec && echo "OK (in-tree .ko live; DKMS copy untouched)"
