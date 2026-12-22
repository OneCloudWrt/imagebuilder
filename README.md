# 玩客云 WS1608 专用 ImageBuilder

为 [OneCloud 固件项目](https://github.com/OneCloudWrt/immortalwrt) 提供 Linux x86_64 打包工具、Amlogic S805 内核、设备树和板级 APK 软件包。**工具包不能直接刷机。**

## 生成工具包

1. 在 Actions 中打开 **Build OneCloud ImageBuilder**，选择 **Run workflow**，使用 `main`。
2. 构建完成后，工作流会解压工具包，用 `thunder-onecloud` 配置试做一份临时镜像。检查通过后才会发布 Release，临时镜像不上传。
3. 在 Release 中找到标签（例如 `ib-2.1`）和 `sha256sums.txt` 中的校验值，填写到固件项目的 `config/versions.env` 中（`IB_TAG` 和 `IB_SHA256`）。

普通推送和 PR 只运行检查。更新网络配置、mihomo 或兼容的 OpenClash APK 时，在固件项目操作即可。升级内核、修改设备树、调整分区布局或补充本地包时，才需要重新生成工具包。

## 源码与验证

- `config/versions.env` 锁定 ImmortalWrt 源码与内核版本。
- `config/onecloud.config` 只额外选择玩客云所需的内核模块、运行库和温度显示工具 autocore。构建系统仍会编译生成工具包所需的基础依赖。
- `patches/imagebuilder.patch` 让工具包携带版本信息和官方缺少的板级仓库。LuCI、中文语言包、dnsmasq-full、ip-full 等从对应版本的官方 ARM 软件源安装。首次安装前先生成本地索引。通过 `LOCAL_APKS` 指定的文件会用临时密钥签名并按文件安装，避免同名远程软件包替换。请使用已校验的临时副本。
- 发布前检查私钥、签名索引、日志和安装清单，验证在线安装 LuCI 和 dnsmasq-full 等软件。
- `target/linux/amlogic/` 包含板级配置、内核补丁、启动脚本和镜像布局。保留 schedutil、64 MiB FAT32 启动分区和 512 MiB ext4 根分区。
- `out/` 包含 `imagebuilder.tar.zst`、SHA256 校验文件、完整配置、feeds 和版本记录。试做镜像只验证打包流程，启动和刷写仍需实机验证。

在干净的 Ubuntu 24.04 x86_64 工作目录中运行以下命令。仅安装依赖需要 sudo。

```bash
bash scripts/dependencies.sh
python3 -m unittest discover -s tests -v
bash scripts/check-patches.sh
scripts/build.sh
```

构建使用 8 路并行下载，编译并发取自 `nproc`。每次使用新的工作目录，避免复用旧的 `openwrt/` 和 `out/`。请勿提交私钥、设备备份或订阅信息。

[许可证](LICENSE) · [来源与致谢](NOTICE)
