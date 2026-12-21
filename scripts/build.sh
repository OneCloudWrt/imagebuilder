#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
set -euo pipefail
. config/versions.env
[[ ! -e openwrt && ! -e out ]] || { echo "Use a clean checkout" >&2; exit 1; }
git clone --depth 1 --branch "$IMMORTAL_TAG" https://github.com/immortalwrt/immortalwrt.git openwrt
test "$(git -C openwrt rev-parse HEAD)" = "$IMMORTAL_COMMIT"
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
    for key in IB IB_STANDALONE USE_APK CCACHE TARGET_amlogic_meson8b_DEVICE_thunder-onecloud \
               TARGET_ROOTFS_EXT4FS PACKAGE_dnsmasq-full PACKAGE_kmod-tun PACKAGE_kmod-nft-tproxy; do
        grep -Fx "CONFIG_$key=y" .config || { echo "Missing $key" >&2; exit 1; }
    done
    make download -j8
    make -j"$(nproc)" || make -j1 V=s
)
bin=openwrt/bin/targets/amlogic/meson8b
mkdir out
cp "$bin"/*-imagebuilder-*amlogic-meson8b*.tar.zst out/imagebuilder.tar.zst
# Test a separate extraction. Never publish locally generated signing keys.
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
tar --zstd -xf out/imagebuilder.tar.zst --strip-components=1 -C "$tmp"
test -x "$tmp/target/linux/amlogic/image/gen_aml_emmc_img.sh"
test -s "$tmp/target/linux/amlogic/image/boot.txt"
make -C "$tmp" image PROFILE=thunder-onecloud PACKAGES="-dnsmasq dnsmasq-full kmod-tun kmod-nft-tproxy"
test -s "$tmp"/bin/targets/amlogic/meson8b/*emmc.img
cp openwrt/.config out/config.txt
cp openwrt/feeds.conf.default out/feeds.txt
cp config/versions.env out/
(cd out && sha256sum imagebuilder.tar.zst > sha256sums.txt)
