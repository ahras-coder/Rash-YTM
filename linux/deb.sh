#!/bin/sh
# Build the .deb: the app in /usr/lib/rashytm, a `rashytm` command, and a menu entry with
# its icon. Beside the app goes deb.txt, which has it tell you when a new version is out
# instead of updating itself (apt owns the files). A new .deb installs over the old one.
#
#   linux/deb.sh <binary> <version> <out dir>
#
# Needs dpkg-deb and dpkg-shlibdeps (dpkg-dev), which work out the libraries it depends on.
set -e

bin=$1
version=$2
out=$3
[ -f "$bin" ] && [ -n "$version" ] && [ -n "$out" ] || { echo "usage: $0 <binary> <version> <out dir>"; exit 1; }
root=$(cd "$(dirname "$0")/.." && pwd)

# A nightly is named after the version it leads up to (0.4.1-nightly.20261126): `~` puts
# it before that version and after the one before, as in the app's own updater. The
# file keeps the name copies before 0.4.1 look for, with `+` (0.4.1+nightly.20261126):
# dpkg and apt go by the Version inside.
debver=$(echo "$version" | sed 's/-nightly\./~nightly./')
filever=$(echo "$version" | sed 's/-nightly\./+nightly./')
# 2.0.x was a joke: from 0.4.0 on, an epoch (1:) puts a version after it,
# as the app's updater does. The file's name leaves it out.
case $version in
    2.0.*) epoch= ;;
    *) epoch=1: ;;
esac
case $(uname -m) in
    x86_64) arch=amd64 ;;
    aarch64) arch=arm64 ;;
    *) arch=$(uname -m) ;;
esac

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
pkg=$work/pkg

install -Dm755 "$bin" "$pkg/usr/lib/rashytm/rashytm"
echo "Installed from the .deb. This file has rashytm tell you about new versions instead of updating itself." > "$pkg/usr/lib/rashytm/deb.txt"
mkdir -p "$pkg/usr/bin"
ln -s ../lib/rashytm/rashytm "$pkg/usr/bin/rashytm"
install -Dm644 "$root/linux/rashytm.desktop" "$pkg/usr/share/applications/rashytm.desktop"
install -Dm644 "$root/assets/icon/icon.png" "$pkg/usr/share/icons/hicolor/256x256/apps/rashytm.png"
install -Dm644 "$root/LICENSE" "$pkg/usr/share/doc/rashytm/copyright"
chmod 644 "$pkg/usr/lib/rashytm/deb.txt"

# The libraries it links, at the versions it was built against. The tray's
# appindicator is loaded at run time, so it's added by hand. desktop-file-utils
# builds the MIME cache that `rashytm://` links are found through. Recognize song
# records with pulseaudio-utils' parec (no library linked: it's only recommended).
mkdir -p "$work/debian"
printf 'Source: rashytm\n\nPackage: rashytm\nArchitecture: any\n' > "$work/debian/control"
shlibs=$(cd "$work" && dpkg-shlibdeps -O "$pkg/usr/lib/rashytm/rashytm" 2>/dev/null | sed -n 's/^shlibs:Depends=//p')
[ -n "$shlibs" ] || { echo "dpkg-shlibdeps found no libraries"; exit 1; }
depends="$shlibs, libayatana-appindicator3-1 | libappindicator3-1, desktop-file-utils"

mkdir -p "$pkg/DEBIAN"
cat > "$pkg/DEBIAN/control" <<EOF
Package: rashytm
Version: $epoch$debver
Architecture: $arch
Maintainer: Rashni Chowdhury <ahras-coder@users.noreply.github.com>
Installed-Size: $(du -sk "$pkg/usr" | cut -f1)
Depends: $depends
Recommends: pulseaudio-utils
Section: sound
Priority: optional
Homepage: https://github.com/ahras-coder/Rash-YTM
Description: Native YouTube Music client
 A fast, native YouTube Music client.
EOF

mkdir -p "$out"
deb="$out/rashytm_${filever}_$arch.deb"
dpkg-deb --build --root-owner-group "$pkg" "$deb"
echo "Built $deb"
