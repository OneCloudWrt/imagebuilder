# OneCloud ImageBuilder development

## Scope

- Build the Linux x86_64 ImmortalWrt ImageBuilder for OneCloud WS1608
  (Amlogic S805, ARMv7, profile `thunder-onecloud`).
- Keep application selection, OpenClash, mihomo, LAN settings and final
  firmware packaging in [OneCloudWrt/immortalwrt](https://github.com/OneCloudWrt/immortalwrt).
  Preserve the standard `make image` interface with `PROFILE`, `PACKAGES` and `FILES`.

## Source and compatibility

- Pin the ImmortalWrt tag, commit and kernel version in `config/versions.env`.
  Edit tracked sources. Full builds require a clean workspace without `openwrt/` or `out/`.
- Use `config/onecloud.config` for the online ImageBuilder. Use official ARM
  feeds for userspace packages. Bundle the matching kernel, modules and
  dependencies missing from those feeds.
- Keep build and runtime APK feeds consistent through `FeedSourcesAppendAPK`
  in `patches/imagebuilder.patch`. Preserve signature verification.
- Maintain board files, kernel patches and image layout in `target/linux/amlogic/`.
  Preserve schedutil, the 64 MiB FAT32 boot partition and the 512 MiB ext4
  root partition. Coordinate layout changes with downstream image checks.

## Verification and release

- See [README.md](README.md) for local checks and [.github/workflows/ci.yml](.github/workflows/ci.yml)
  for lint commands. Run `bash scripts/check-patches.sh` after patch or version changes.
- Test `make package_list` and `make image PROFILE=thunder-onecloud` in
  separate fresh extractions so neither can reuse the other's keys or indexes.
  Keep test images and private signing keys out of release assets.
- Pushes and pull requests run CI. Manual builds on `main` publish a public
  ImageBuilder release after verification. Dispatch only when requested.
