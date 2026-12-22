# 玩客云 WS1608 专用 ImageBuilder

为 [OneCloud 固件项目](https://github.com/OneCloudWrt/immortalwrt) 提供 Linux x86_64 打包工具、Amlogic S805 内核、设备树和板级 APK 软件包。**工具包不能直接刷机。**

## 生成工具包

1. 在 Actions 中打开 **Build OneCloud ImageBuilder**，选择 **Run workflow**，使用 `main`。
2. 构建完成后，工作流会解压工具包，用 `thunder-onecloud` 配置试做一份临时镜像。检查通过后才会发布 Release，临时镜像不上传。
3. 在 Release 中找到标签（例如 `ib-2.1`）和 `sha256sums.txt` 中 `imagebuilder.tar.zst` 对应的校验值，填写到固件项目的 `config/versions.env` 中（`IB_TAG` 和 `IB_SHA256`）。

普通推送和 PR 只运行检查。网络配置和应用软件由固件项目管理。升级内核、修改设备树、调整分区布局或补充本地包时，才需要重新生成工具包。

## 源码与验证

- `config/versions.env` 锁定 ImmortalWrt 源码与内核版本。
- `config/onecloud.config` 只额外选择玩客云所需的内核模块、运行库和温度显示工具 autocore。构建系统仍会编译生成工具包所需的基础依赖。
- `patches/imagebuilder.patch` 保留上游软件源生成逻辑，在 `FeedSourcesAppendAPK` 中统一排除玩客云缺失的板级源，使工具包和系统内的软件源保持一致，将本地板级包和版本信息放入工具包。当前版本的 ARM 软件源没有 video 索引，因此在配置中禁用该源。
- 打包时先生成本地签名索引，再用上游 `make image` 的 `PACKAGES` 参数安装软件。LuCI、中文语言包、dnsmasq-full、ip-full 等从官方 ARM 软件源获取。
- Release 附件 `packages.txt` 按文件名列出工具包内置的 APK 及版本，不包含试做镜像时在线下载的软件。最终安装清单以固件的 `manifest.txt` 为准。
- 发布前分别在全新解压的目录中运行 `make package_list`、`make package_depends`、`make manifest` 和默认 `make image`。检查设备列表、签名索引、镜像内的软件源和安装清单，再验证重复打包与 `make clean` 后重新打包。
- `target/linux/amlogic/` 包含板级配置、内核补丁、启动脚本和镜像布局。保留 schedutil、64 MiB FAT32 启动分区和 512 MiB ext4 根分区。
- Release 附带上游生成的 `config.buildinfo`（精简配置）、`feeds.buildinfo`（实际软件源提交）和 `version.buildinfo`（源码修订号）。完整配置在压缩包的 `.config` 中。用 `sha256sum -c sha256sums.txt` 校验下载的全部附件。试做镜像只验证打包流程，启动和刷写仍需实机验证。

在干净的 Ubuntu 24.04 x86_64 工作目录中运行以下命令。仅安装依赖需要 sudo。

```bash
bash scripts/dependencies.sh
python3 -m unittest discover -s tests -v
bash scripts/check-patches.sh
scripts/build.sh
```

构建使用 8 路并行下载，编译并发取自 `nproc`。每次使用新的工作目录，避免复用旧的 `openwrt/` 和 `out/`。请勿提交私钥、设备备份或订阅信息。

[许可证](LICENSE) · [来源与致谢](NOTICE)
