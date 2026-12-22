#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
set -euo pipefail
export OPENSSL_CONF=/etc/ssl/openssl.cnf
unset PACKAGES FILES PROFILE
ib=${1:?Pass a fresh ImageBuilder extraction}
profile=thunder-onecloud
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT

# Each query must work before make image creates keys, directories or indexes.
for command in info package_list package_depends manifest; do
    dir="$scratch/$command"
    mkdir "$dir"
    tar --zstd -xf out/imagebuilder.tar.zst --strip-components=1 -C "$dir"
    args=("$command")
    case "$command" in
        info) expected='thunder-onecloud:' ;;
        package_list) expected='Package: dnsmasq' ;;
        package_depends) args+=(PACKAGE=dnsmasq); expected='dnsmasq' ;;
        manifest) args+=(PROFILE="$profile"); expected='^kernel ' ;;
    esac
    echo "Checking make $command"
    make -C "$dir" "${args[@]}" > "$dir/result"
    grep -q "$expected" "$dir/result"
    if [[ $command != info ]]; then test -s "$dir/packages/packages.adb"; fi
done

images="$ib/bin/targets/amlogic/meson8b"
check_image() {
    test -s "$images"/*emmc.img
    test -s "$ib/packages/packages.adb"
    grep '^kernel ' "$images"/*.manifest
    cmp "$ib/repositories" "$ib"/build_dir/target-*/root-amlogic/etc/apk/repositories.d/distfeeds.list
}

# No PACKAGES override on first use or after clean.
make -C "$ib" image PROFILE="$profile"
check_image
make -C "$ib" image PROFILE="$profile" \
    PACKAGES="-dnsmasq dnsmasq-full kmod-tun kmod-nft-tproxy luci luci-i18n-base-zh-cn luci-compat ip-full autocore parted"
check_image
for pkg in dnsmasq-full kmod-tun kmod-nft-tproxy luci luci-i18n-base-zh-cn luci-compat ip-full autocore parted; do
    grep "^$pkg " "$images"/*.manifest
done
make -C "$ib" clean
test ! -d "$images"
make -C "$ib" image PROFILE="$profile"
check_image
if grep '^parted ' "$images"/*.manifest; then
    echo 'Extra packages leaked into the default image' >&2
    exit 1
fi
