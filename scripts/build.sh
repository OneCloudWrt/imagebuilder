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
               TARGET_ROOTFS_EXT4FS PACKAGE_kmod-tun PACKAGE_kmod-nft-tproxy; do
        grep -Fx "CONFIG_$key=y" .config || { echo "Missing $key" >&2; exit 1; }
    done
    if grep -E '^CONFIG_(IB_STANDALONE|PACKAGE_(luci|luci-[a-z0-9-]+|dnsmasq-full|ip-full))=[ym]$' .config; then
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
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
tar --zstd -xf out/imagebuilder.tar.zst --strip-components=1 -C "$tmp"
test -x "$tmp/target/linux/amlogic/image/gen_aml_emmc_img.sh"
test -s "$tmp/target/linux/amlogic/image/boot.txt"
cmp config/versions.env "$tmp/versions.env"
for feed in base luci packages routing telephony; do
    grep -Fx "https://downloads.immortalwrt.org/releases/${IMMORTAL_TAG#v}/packages/arm_cortex-a5_vfpv4/$feed/packages.adb" "$tmp/repositories"
done
if find "$tmp" \( -name '*private*.pem' -o -name key-build -o -name '*.key' \) -print -quit | grep -q . ||
   grep -rEl -- '-----BEGIN .*PRIVATE KEY-----' "$tmp/keys"; then
    echo 'Refusing to publish private keys' >&2
    exit 1
fi
# Only packages from the missing target feed should be bundled.
for file in "$tmp"/packages/*.apk; do
    case ${file##*/} in
        luci-*|dnsmasq-*|ip-full-*|parted-*) echo "Unexpected local package: $file" >&2; exit 1 ;;
    esac
done
# Exercise explicit file installation with a disposable copy of autocore.
mv "$tmp"/packages/autocore-*.apk "$tmp/autocore.apk"
export OPENSSL_CONF=/etc/ssl/openssl.cnf
make -C "$tmp" image PROFILE=thunder-onecloud LOCAL_APKS="$tmp/autocore.apk" \
    PACKAGES="-dnsmasq dnsmasq-full kmod-tun kmod-nft-tproxy luci luci-i18n-base-zh-cn luci-compat ip-full parted" \
    2>&1 | tee out/test.log
if grep -E '(^|[[:space:]])ERROR:' out/test.log; then exit 1; fi
test -s "$tmp/packages/packages.adb"
images="$tmp/bin/targets/amlogic/meson8b"
test -s "$images"/*emmc.img
for pkg in kernel dnsmasq-full kmod-tun kmod-nft-tproxy luci luci-i18n-base-zh-cn luci-compat ip-full autocore parted; do
    grep "^$pkg " "$images"/*.manifest
done
cp openwrt/.config out/config.txt
cp openwrt/feeds.conf.default out/feeds.txt
cp config/versions.env out/
(cd out && sha256sum imagebuilder.tar.zst > sha256sums.txt)
