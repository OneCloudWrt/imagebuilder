#!/usr/bin/env bash
set -euo pipefail
. config/versions.env
tree=$(mktemp -d)
trap 'rm -rf "$tree"' EXIT

for file in kernel/sched/cpufreq_schedutil.c drivers/pwm/pwm-meson.c drivers/mmc/core/mmc.c arch/arm/boot/dts/amlogic/Makefile; do
    mkdir -p "$tree/$(dirname "$file")"
    curl -fsSL --retry 3 --retry-all-errors "https://raw.githubusercontent.com/gregkh/linux/v$KERNEL_VERSION/$file" -o "$tree/$file"
done
for patch in "$PWD"/target/linux/amlogic/patches-6.12/*.patch; do
    git -C "$tree" apply "$patch"
done

for file in include/feeds.mk target/imagebuilder/Makefile target/imagebuilder/files/Makefile; do
    mkdir -p "$tree/$(dirname "$file")"
    curl -fsSL --retry 3 --retry-all-errors \
        "https://raw.githubusercontent.com/immortalwrt/immortalwrt/$IMMORTAL_COMMIT/$file" -o "$tree/$file"
done
git -C "$tree" apply "$PWD/patches/imagebuilder.patch"

# Exercise the shared macro used by both base-files and ImageBuilder.
cat > "$tree/test.mk" <<'MAKE'
include include/feeds.mk
CONFIG_PER_FEED_REPO=y
CONFIG_BUILDBOT=y
FEEDS_AVAILABLE=packages luci extra
CONFIG_FEED_packages=y
CONFIG_FEED_luci=y
CONFIG_FEED_extra=y
all:
	$(call FeedSourcesAppendAPK,repositories)
MAKE
make -s -C "$tree" -f test.mk CONFIG_TARGET_amlogic_meson8b=y
if grep '/targets/' "$tree/repositories"; then exit 1; fi
for feed in base packages luci extra; do
    grep -Fxq "%U/packages/%A/$feed/packages.adb" "$tree/repositories"
done
make -s -C "$tree" -f test.mk
grep -Fq '%U/targets/%S/packages/packages.adb' "$tree/repositories"
