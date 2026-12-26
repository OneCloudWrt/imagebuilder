#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
set -euo pipefail
. config/versions.env
[[ ! -e openwrt && ! -e out ]] || { echo "Use a clean checkout" >&2; exit 1; }
git clone --depth 1 --branch "$IMMORTAL_TAG" https://github.com/immortalwrt/immortalwrt.git openwrt
test "$(git -C openwrt rev-parse HEAD)" = "$IMMORTAL_COMMIT"
git -C openwrt apply "$PWD/patches/imagebuilder.patch"
cp config/versions.env openwrt/target/imagebuilder/files/
cp -R target/linux/amlogic openwrt/target/linux/
(
    cd openwrt
    if [[ ${GITHUB_ACTIONS:-} == true ]]; then
        mkdir -p "$HOME/.cache/onecloud-dl" "$HOME/.cache/onecloud-ccache"
        ln -s "$HOME/.cache/onecloud-dl" dl
        ln -s "$HOME/.cache/onecloud-ccache" .ccache
    fi
    ./scripts/feeds update -a
    ./scripts/feeds install -a
    cp ../config/onecloud.config .config
    make defconfig
    grep -Fx "LINUX_VERSION-6.12 = .${KERNEL_VERSION##*.}" target/linux/generic/kernel-6.12
    for key in IB PER_FEED_REPO USE_APK SIGNATURE_CHECK CCACHE TARGET_amlogic_meson8b_DEVICE_thunder-onecloud \
               TARGET_ROOTFS_EXT4FS PACKAGE_kmod-tun PACKAGE_kmod-dummy PACKAGE_kmod-netlink-diag PACKAGE_kmod-nft-tproxy; do
        grep -Fx "CONFIG_$key=y" .config || { echo "Missing $key" >&2; exit 1; }
    done
    if grep -E '^CONFIG_(IB_STANDALONE|FEED_video|PACKAGE_(luci|luci-[a-z0-9-]+|dnsmasq-full|ip-full))=[ym]$' .config; then
        echo 'Expected online builds with official userspace packages' >&2
        exit 1
    fi
    make download -j8
    make -j"$(nproc)" || make -j1 V=s
)
bin=openwrt/bin/targets/amlogic/meson8b
mkdir out
cp "$bin"/*-imagebuilder-*amlogic-meson8b*.tar.zst out/imagebuilder.tar.zst
# Test a separate extraction. Never publish locally generated signing keys.
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
tmp="$work/imagebuilder"
query="$work/query"
mkdir "$tmp" "$query"
tar --zstd -xf out/imagebuilder.tar.zst --strip-components=1 -C "$tmp"
test -x "$tmp/target/linux/amlogic/image/gen_aml_emmc_img.sh"
test -s "$tmp/target/linux/amlogic/image/boot.txt"
cmp config/versions.env "$tmp/versions.env"
if grep -E '^[^#].*/(targets/|video/packages[.]adb)' "$tmp/repositories"; then
    echo 'Unexpected remote target or video repository' >&2
    exit 1
fi
for feed in base luci packages; do
    grep -Fx "https://downloads.immortalwrt.org/releases/${IMMORTAL_TAG#v}/packages/arm_cortex-a5_vfpv4/$feed/packages.adb" "$tmp/repositories"
done
if find "$tmp" \( -name '*private*.pem' -o -name key-build -o -name '*.key' \) -print -quit | grep -q . ||
   grep -rEl -- '-----BEGIN .*PRIVATE KEY-----' "$tmp/keys"; then
    echo 'Refusing to publish private keys' >&2
    exit 1
fi
# Inventory the unmodified archive, before make creates indexes or downloads APKs.
find "$tmp/packages" -type f -name '*.apk' -exec basename {} \; | LC_ALL=C sort > out/packages.txt
test -s out/packages.txt
grep -F "kmod-dummy-$KERNEL_VERSION-r" out/packages.txt
grep -F "kmod-netlink-diag-$KERNEL_VERSION-r" out/packages.txt
if grep -E '^(luci-|dnsmasq-|ip-full-|parted-)' out/packages.txt; then
    echo 'Unexpected userspace packages in the target feed' >&2
    exit 1
fi
# Query a separate extraction so it cannot prepare keys or indexes for make image.
unset PACKAGES FILES PROFILE
tar --zstd -xf out/imagebuilder.tar.zst --strip-components=1 -C "$query"
make -C "$query" package_list > "$query/list"
grep -Fx 'Package: kernel' "$query/list"
grep -Fx 'Package: luci' "$query/list"

make -C "$tmp" image PROFILE=thunder-onecloud
images="$tmp/bin/targets/amlogic/meson8b"
test -s "$images"/*emmc.img
grep '^kernel ' "$images"/*.manifest
grep '^luci ' "$images"/*.manifest
cmp "$tmp/repositories" "$tmp"/build_dir/target-*/root-amlogic/etc/apk/repositories.d/distfeeds.list

for name in config feeds version; do
    test -s "$bin/$name.buildinfo"
    cp "$bin/$name.buildinfo" out/
done
cp config/versions.env out/
(cd out && sha256sum -- imagebuilder.tar.zst *.buildinfo packages.txt versions.env > sha256sums.txt)
