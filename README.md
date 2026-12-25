# GoldenGate OS 2.0

基于 **Arch Linux + KDE Plasma 6 (Wayland) + 自研 GoldenGate Shell** 的中文仿 macOS 桌面系统。视觉基线为 **macOS 12 Monterey**：底座复用 KDE Plasma / KWin，桌面壳层（顶栏、菜单栏、状态与控制中心、悬浮 Dock、桌面小组件、登录页品牌层）由本项目自研，窗口装饰与图标采用固定版本的 **WhiteSur-kde** 与 **WhiteSur-icon-theme**（macOS Monterey 像素级图标），鼠标指针采用 **MacTahoe-icon-theme**，并以**金门橙子**替代苹果 Logo。

> **第三方桌面资源归属**：WhiteSur-kde（`vinceliuice/WhiteSur-kde`，commit `cf4df59`，GPL-3.0）、WhiteSur-icon-theme（`vinceliuice/WhiteSur-icon-theme`，commit `73d8040`，GPL-3.0）与 MacTahoe-icon-theme 的指针部分（`vinceliuice/MacTahoe-icon-theme`，commit `839848b`）。构建时由 `scripts/fetch-upstream.sh` 按固定 commit 拉取并保留上游 LICENSE；应用入口与布局逻辑为 GoldenGate OS 自研。早期参考过的 Aurora 桌面层已从构建与运行链路移除，`third_party/aurora/` 仅作历史归档保留。

## 2.0 相对旧版的变化

| 项目 | 旧版 1.x / 27 | 新版 2.0 |
|---|---|---|
| 桌面层 | WhiteSur + MacTahoe 主题拼装 | **自研 GoldenGate Shell** + 固定版本 WhiteSurLiquid / WhiteSur 图标 / MacTahoe 指针资源 |
| 镜像体积 | 约 5.3 GiB（内置 WPS + 微信 + QQ） | 约 **3.3–3.8 GiB**（内置 GTX 1050 Ti 580xx 离线驱动包），三款大应用移出主镜像 |
| 构建速度 | 需在 CI 编译 AUR 大应用，耗时长 | 不再编译大应用；上游主题按固定 commit 拉取，无 AUR 编译 |
| 性能适配 | 固定配置 | `goldengate-perftier` 按显卡、驱动、分辨率自动分档，并即时重载 KWin 特效 |
| 品牌 | 替换部分图标 | 全局橙子 Logo + 橙子壁纸 + 保留 Aurora 归属声明 |
| 旧版本 | — | 旧 ISO 继续保留在 GitHub Release `iso-latest`，不会覆盖 |

## 技术架构

- **底座**：Arch Linux x86_64（`archiso` 构建，UEFI + BIOS 双启动）
- **显示会话**：KDE Plasma 6 Wayland + SDDM 自动登录
- **桌面层**：自研 GoldenGate Shell（`status` / `widgets` / `dockseparator` / `launchpad`）+ Plasma 全局菜单（`org.kde.plasma.appmenu`，跟随前台应用切换）+ `scripts/apply-theme.sh` 安装 WhiteSurLiquid 窗口装饰/SDDM 与 WhiteSur 图标 / MacTahoe 指针
- **桌面视觉层清理**：`apply-theme.sh` 在安装/清理时移除系统里 Breeze、Oxygen、Air、Adwaita 等非仿苹果桌面主题、图标、壁纸和登录主题；用户主题只保留 `WhiteSurLiquid` 系列、`WhiteSur` 深/浅图标套件与 `MacTahoe` 深/浅指针
- **程序坞设置**：点击右上角控制中心 → “程序坞”，可像 macOS 一样拖动滑块实时调整 Dock 大小（64–128 px，默认 72 px）并开关自动隐藏，设置保存在 `~/.config/goldengate/dock.conf`，下次登录自动恢复
- **首次登录初始化**：`goldengate-provision` 等待 `plasmashell` 就绪后刷新自研 plasmoid、调用 `goldengate-layout --apply` 应用菜单栏/Dock/桌面小组件/壁纸，配置 fcitx5 中文输入法、关闭空闲自动锁屏、调用性能档位与系统调优脚本；完成后删除自身自启动项
- **性能档位**：`goldengate-perftier auto|full|balanced|low|status`
  - `full`：RTX / RX 6/7/8/9 / Arc 等现代显卡；4K 下自动把模糊从 16 降到 12
  - `balanced`：GTX 10 系（含 GTX 1050 Ti，Pascal 架构）配合 NVIDIA 闭源驱动、核显、虚拟机；4K 下采用 `blur=6 / noise=1 / saturation=125 / animation=1`
  - `low`：Pascal 显卡在 **nouveau 开源驱动 + 4K** 下自动降档，或手动用于老旧设备；4K 下采用 `blur=3 / noise=0 / saturation=110 / animation=0.5`，仍保留轻量液态玻璃
  - 自动识别 `kscreen-doctor` 当前启用分辨率；关闭 `wobblywindows`、`translucency`、`magiclamp` 等非必要高耗特效，保留 WhiteSur 窗口过渡与菜单滑动；切换档位时立即卸载/重载特效并刷新动画时长
  - 关闭 Baloo 文件索引以减少后台磁盘 IO
- **系统级调优**：由 `goldengate-perftune` 统一管理（lz4 zram、`vm.swappiness=10`、`vm.page-cluster=0`、脏页回写上限、THP `defer`、NVMe/SATA 固态盘 IO 调度器、journald 日志限额），旧版 `zstd`/`swappiness=100` 配置自动清理；不启用 `scx_lavd` 调度器以保持镜像轻量
- **可回滚**：首次写入调优前自动保存 `pre-optimize` 基线快照；每条修改命令都保存在 `/var/lib/goldengate/perf-backups/`，可一键回滚
- **Docker**：保留安装与国内镜像配置，但默认不自启，首次需要时 `sudo systemctl enable --now docker.socket` 即可恢复开机自启
- **状态诊断**：`goldengate-perftier status` 显示显卡、当前驱动、分辨率、推荐档位和 KWin 实际生效参数；检测到 Pascal 显卡仍走 `nouveau` 时会提示安装 NVIDIA 580xx 驱动
- **橙子启动画面**：Plymouth `goldengate` 主题（深色背景 + 橙子呼吸闪烁 + 细进度条），隐藏 systemd 滚动日志；`systemd-time-wait-sync` 已屏蔽，不再无限等待联网对时
- **联网后安装**：点击桌面“安装 GoldenGate OS”先弹出 `goldengate-net-setup` 网络向导（Wi-Fi / 有线 / 手机 USB 共享网络），确认可访问 Arch 安装源后才开始分区安装
- **Live 自带安装工具**：ISO 内置 `arch-install-scripts`（pacstrap / genfstab / arch-chroot）、`gptfdisk`（sgdisk）、`parted`、`dosfstools`（mkfs.fat）、`e2fsprogs`（mkfs.ext4）、`util-linux`、`rsync`；构建期 `customize_airootfs.sh` 会逐一校验这些命令，缺失任何一项都会让 ISO 构建直接失败，避免再产出“点安装报缺少 mkfs.fat”的镜像
- **按显卡条件安装驱动**：ISO 内置优化过的 GTX 1050 Ti NVIDIA 580xx 离线驱动；安装时仅当 `lspci` 检测到 GTX 1050 Ti 才安装并写 nouveau 黑名单，其他 NVIDIA / Intel / AMD / 虚拟机显卡均使用各自默认驱动
- **中文环境**：`zh_CN.UTF-8`、中文字体、fcitx5 + 拼音、Firefox 中文包
- **虚拟化兼容**：仅在虚拟机中通过 systemd 用户环境生成器注入 KWin 稳定性参数，物理机不降级、不关闭三缓冲

## 获取与启动

1. 从 GitHub Release `v2-latest` 下载 `goldengate-os-2.0.*.iso.part-*` 分卷与 `SHA256SUMS` 到同一目录：

   ```bash
   cat goldengate-os-2.0.*.iso.part-* > goldengate.os.iso
   sha256sum -c SHA256SUMS
   ```

2. 写入 U 盘（或直接在 VMware 中选择合并后的 ISO 启动）。Live 模式自动登录：

   - 用户名：`goldengate`
   - 密码：`goldengate`
   - 首次进入桌面会自动完成 GoldenGate Shell 布局初始化（约 10–30 秒，桌面会短暂刷新一次，属正常现象）

3. 桌面菜单 →「安装 GoldenGate OS」：
   - 先弹出「连接网络」向导，扫描 Wi-Fi 并连接（也支持有线和手机 USB 共享网络）；确认能访问 Arch 安装源后才继续
   - 内核默认启动项在 Live 阶段禁用 `nouveau`，避免 Intel 核显 + NVIDIA 独显笔记本卡在图形界面；纯 NVIDIA 机器可在开机菜单选择「兼容模式 / NVIDIA 开源驱动」
   - 默认自动选择唯一非移动磁盘；多盘时按提示选择。命令行可执行 `sudo /opt/goldengate/src/install.sh --disk /dev/nvme0n1 --yes`（同样会先检查网络）
   - 默认用户 `goldengate` / 密码 `goldengate`，安装后请修改

### 双系统安装（保留 Windows）

仅支持 **UEFI**，且不会清空整盘、不会格式化现有 Windows 分区和现有 ESP：

1. 在 Windows 里打开「磁盘管理」→ 右键系统盘/数据盘 →「压缩卷」，腾出至少 **21 GiB** 连续未分配空间（建议 150–200GB）。
2. 若开启了 BitLocker，先在 Windows 中暂停/关闭 BitLocker 并备份恢复密钥。
3. 用 GoldenGate Live ISO 启动，双击桌面「安装 GoldenGate OS（双系统）」，或执行：

   ```bash
   sudo goldengate-install-live --dual-boot --disk /dev/nvme0n1 --yes
   ```

4. 安装器会自动：
   - 校验 UEFI、现有 ESP、BitLocker 状态和未分配空间；
   - 只在未分配空间新建 `GG-BOOT`（1GiB ext4，挂载 `/boot`）与 `GG-ROOT`（其余空间 ext4，挂载 `/`）；
   - 把现有 Windows ESP 只读挂载到 `/efi`，用 `systemd-boot` 写入 `EFI/systemd` 与 NVRAM 启动项，**保留 `EFI/Microsoft`**；失败时回退 GRUB 并启用 `os-prober` 探测 Windows；
   - 重启后开机菜单可选择 GoldenGate OS 或 Windows。

## 性能说明（GTX 1050 Ti + 4K）

- GTX 1050 Ti 属于 Pascal（GP107），Arch 官方 `nvidia-open` 不支持，需要使用 NVIDIA 580xx 遗留闭源驱动（AUR `nvidia-580xx-dkms` / `nvidia-580xx-utils`）。
- **ISO 内置离线驱动包（GTX 1050 Ti）**：构建 ISO 时自动把 GitHub Release `nvidia-latest` 的 `goldengate-nvidia-580xx-1050ti.tar.zst`（驱动 + dkms/gcc/make 等完整依赖闭包 + 安装脚本）解包进 ISO 的 `/opt/goldengate/nvidia-offline/`。安装到硬盘时若检测到 GTX 1050 Ti，会自动从 ISO 本地安装（不依赖现场下载），并配置 nouveau 黑名单、`nvidia_drm modeset=1` 与 initramfs；其他显卡不会安装这套驱动。
- 单独离线安装仍可使用同一驱动包：
  ```bash
  tar --zstd -xf goldengate-nvidia-580xx-1050ti.tar.zst
  sudo ./install-nvidia-580xx.sh
  sudo reboot
  ```
  重启后用 `goldengate-nvidia status` 检查驱动，再执行 `goldengate-perftier auto` 切换到 4K `balanced`。
- Live ISO 默认使用开源驱动点亮桌面（双显卡笔记本 Live 阶段禁用 nouveau，改由 Intel/AMD 核显显示；纯 NVIDIA 机器选兼容模式）；安装到硬盘后由上述条件安装逻辑接管。
- **驱动自适应**：
  - Live / `nouveau` + 4K：`goldengate-perftier auto` 自动选择 `low` 档，避免开源驱动在 4K 液态玻璃下掉帧。
  - 安装 NVIDIA 580xx 驱动并重启后：再次运行 `goldengate-perftier auto`，会自动切到 4K `balanced` 档（`blur=6 / noise=1 / saturation=125`）。
  - 1080P 下无论 `nouveau` 还是 NVIDIA 驱动都使用常规 `balanced`（`8/2/130`）。
- 可随时手动查看诊断或调整：

  ```bash
  goldengate-perftier status
  goldengate-perftier auto
  sudo -u goldengate goldengate-perftier full
  sudo -u goldengate goldengate-perftier low
  ```

- 内存 / zram / THP / IO 调度 / 日志限额由 `goldengate-perftune` 统一写入；查看状态或回滚：

  ```bash
  goldengate-perftune status
  goldengate-perftune list
  sudo goldengate-perftune apply          # 重新应用并自动生成修改前快照
  sudo goldengate-perftune rollback       # 回滚最近一次 apply
  sudo goldengate-perftune rollback pre-optimize  # 去掉全部 GoldenGate 调优，恢复基线
  sudo goldengate-system-tune             # 仅重新加载当前配置
  ```

## 国产办公/通讯应用（独立离线应用包）

WPS Office、微信 Linux 版、QQ Linux 版不再打入主 ISO（避免镜像臃肿与 CI 构建过慢）。它们由 `.github/workflows/build-apps.yml` 单独构建，发布到 GitHub Release **`apps-latest`**，包含三款应用及其 Arch 运行时依赖，可离线安装：

```bash
cat goldengate-apps-2.0.tar.zst.part-* > goldengate-apps-2.0.tar.zst   # 若为拆卷
sha256sum -c SHA256SUMS
tar --zstd -xf goldengate-apps-2.0.tar.zst
sudo ./install-apps.sh
```

不安装应用包时，GoldenGate OS 2.0 基础系统仍可正常使用。

## 本地构建

需要 Arch Linux 环境（或 Arch 容器）与 `archiso`：

```bash
sudo pacman -Syu --needed archiso rsync git curl squashfs-tools libarchive
OUTDIR="$PWD/out" bash iso/build.sh
```

`iso/build.sh` 会：
1. 检查 archiso；
2. 运行 `scripts/fetch-aurora.sh` 下载固定版本 `aurora-theme-1.5.2-1-x86_64.pkg.tar.zst` 并校验 SHA256；
3. 将仓库脚本与素材同步进 ISO profile；
4. 调用 `mkarchiso` 生成 `out/` 下的 ISO。

CI 位于 `.github/workflows/build-iso.yml`，仅在 `v2` 分支触发，产物发布到 Release `v2-latest`。

## 目录结构

```
assets/                壁纸、橙子图标、SDDM 头像
configs/               fontconfig 等系统配置
iso/profile/           archiso profile（包清单、Live 配置、SDDM）
scripts/packages.sh    Live / 目标系统软件包清单
scripts/fetch-aurora.sh           固定版本 Aurora 下载与校验
scripts/goldengate-provision      首次登录初始化
scripts/goldengate-perftier       性能档位（GPU / 驱动 / 分辨率自适应）
scripts/goldengate-perftune       系统性能调优与快照回滚（snapshot/apply/rollback）
scripts/goldengate-system-tune    重新加载当前性能调优配置
scripts/setup-goldengate-integration.sh   Live / 目标系统共用集成
install.sh             硬盘安装器入口
tests/verify.sh        静态自检（CI 第一步）
third_party/aurora/    Aurora LICENSE / NOTICE / UPSTREAM 归属声明
```

## 许可与归属

- 本项目代码：MIT（见 `LICENSE`，如与上游条款冲突以上游 GPL-3.0 为准）
- Aurora 桌面层：GPL-3.0 + NOTICE 追加条款，**Aurora by xt0n1 (https://github.com/xt0n1-t3ch)**；本作基于 Aurora 修改但非官方发行版，原作者不提供背书
- 其他上游主题/素材保留各自许可
