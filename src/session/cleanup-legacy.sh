#!/bin/sh
# Removes leftover system files from older mavernix and standalone TJ (darwin-*)
# installations without touching user configs or TJ app data in /home.
set -eu

# When packaging into a staging directory (e.g. makepkg's $pkgdir), skip host cleanup;
# pacman runs the same cleanup via darwinism.install on target install/upgrade.
if [ -n "${DESTDIR:-}" ]; then
    exit 0
fi

prefix="${MESON_INSTALL_PREFIX:-/usr}"

rm -rf \
    "$prefix/lib/mavernix" \
    "$prefix/share/mavernix" \
    "$prefix/share/mavernix-apps" \
    "$prefix/share/mavernix-classic-desktop" \
    "$prefix/share/mavernix-finder" \
    "$prefix/share/mavernix-upstream" \
    "$prefix/share/darwin-apps" \
    "$prefix/share/darwin-finder"

rm -f \
    "$prefix"/bin/mavernix-* \
    "$prefix"/bin/darwin-* \
    "$prefix"/share/applications/mavernix-*.desktop \
    "$prefix"/share/applications/darwin-*.desktop \
    "$prefix"/share/wayland-sessions/mavernix*.desktop \
    "$prefix/share/xdg-desktop-portal/portals/mavernix.portal" \
    "$prefix"/lib/systemd/user/mavernix-* \
    "$prefix"/lib/systemd/user/darwin-* \
    /etc/xdg/autostart/mavernix-*.desktop \
    /etc/xdg/autostart/darwin-*.desktop
