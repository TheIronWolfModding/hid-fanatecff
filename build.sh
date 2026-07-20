#!/bin/bash
# Build + install the hid-fanatecff kernel driver (Fanatec Podium DD1 FFB) via DKMS.
#
# DD1 (0EB7:0006) is "experimental" in hid-fanatecff but provides real FFB + sysfs
# tuning, replacing hid-generic (which only gives raw axes and spams "Invalid code").
# The base MUST be set to PC/Compatibility mode for the driver to bind.
#
# SecureBoot is ON here, but DKMS auto-signs with the enrolled MOK (same path nvidia
# uses), so the module loads without extra steps.
#
# Usage:
#   sudo ./build.sh            # install (DKMS), debug logging on (helps experimental DD1)
#   sudo ./build.sh --release  # install without -DDEBUG
#   sudo ./build.sh reinstall  # remove existing DKMS build first, then install
#
# Must run as root (DKMS + apt + udev).

set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
PKG=hid-fanatec
GAME_USER="${SUDO_USER:-vl}"

if [ "$(id -u)" -ne 0 ]; then
    echo "!! run as root: sudo $0 $*" >&2
    exit 1
fi

# evdev-joystick (from 'joystick') is required by fanatec.rules; add missing build deps too.
echo "==> Ensuring prerequisites (joystick, dkms, headers, gcc, make)"
MISSING=()
command -v evdev-joystick >/dev/null || MISSING+=(joystick)
command -v dkms >/dev/null           || MISSING+=(dkms)
command -v gcc  >/dev/null           || MISSING+=(gcc)
command -v make >/dev/null           || MISSING+=(make)
[ -d "/lib/modules/$(uname -r)/build" ] || MISSING+=("linux-headers-$(uname -r)")
if [ "${#MISSING[@]}" -gt 0 ]; then
    echo "   installing: ${MISSING[*]}"
    apt-get update -qq && apt-get install -y "${MISSING[@]}"
fi

# The udev rules grant device access to the 'games' group; make sure the user is in it.
if ! id -nG "$GAME_USER" | tr ' ' '\n' | grep -qx games; then
    echo "==> Adding $GAME_USER to 'games' group (re-login needed for it to take effect)"
    usermod -aG games "$GAME_USER"
fi

# Handle reinstall: install.sh refuses if ANY DKMS build already exists.
# Purge every installed hid-fanatec version (not just the current git-describe one),
# so a version mismatch from an earlier install can't block reinstallation.
# Args may be given in any order (e.g. "reinstall --release" or "--release reinstall");
# pull out "reinstall" wherever it is and pass the rest (e.g. --release) to install.sh.
REINSTALL=0
INSTALL_ARGS=()
for arg in "$@"; do
    if [ "$arg" = "reinstall" ]; then
        REINSTALL=1
    else
        INSTALL_ARGS+=("$arg")
    fi
done

if [ "$REINSTALL" = 1 ]; then
    for VER in $(dkms status "$PKG" | sed -n "s#^$PKG/\([^,]*\),.*#\1#p" | sort -u); do
        echo "==> Removing existing DKMS $PKG ($VER)"
        dkms remove -m "$PKG" -v "$VER" --all 2>/dev/null || true
        rm -rf "/usr/src/$PKG-$VER"
    done
fi

echo "==> Installing driver via DKMS"
cd "$ROOT"
./install.sh "${INSTALL_ARGS[@]}"

echo "==> Reloading udev rules"
udevadm control --reload-rules && udevadm trigger

echo "==> Loading module"
modprobe -r hid_fanatec 2>/dev/null || true
modprobe hid_fanatec

echo
echo "Done. Verify with:  lsmod | grep fanatec   and   dmesg | tail"
echo "If the DD1 is still on hid-generic, set the base to PC mode and replug."
