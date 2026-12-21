# GoldenGate OS 27

基于 **Arch Linux + KDE Plasma 6（Wayland）** 打造、1:1 复刻 **macOS 27 “Golden Gate”** 液态玻璃（Liquid Glass）桌面的可启动发行版与一键安装器。

- 🖥️ **开箱即用的 Live ISO**：U 盘启动 → 自动登录 → 直接进入 macOS 27 风格桌面
- 💿 **内置安装器**：双击桌面「安装 GoldenGate OS」→ 把整套系统装到硬盘（UEFI / Legacy BIOS 均可）
- 🎨 **完整主题栈**：WhiteSur Liquid（Plasma 主题 / 颜色 / Aurorae 窗口装饰 / Kvantum 液态玻璃 / SDDM 登录界面）+ MacTahoe 图标与指针 + Inter 字体 + KWin 模糊
- 🍊 **macOS 27 Golden Gate 桌面外壳**：原创橙子启动器 Logo + 仿访达菜单栏（访达/文件/编辑/显示/前往/窗口/帮助）+ 状态栏（Wi-Fi/电池/聚焦搜索/控制中心/中文日期时间）+ 92px 悬浮居中 Dock（14 个应用 + 废纸篓）+ 桌面左上角日历/天气/照片小组件，首次登录自动生成
- 🌗 **深浅外观一键切换**：`goldengate-appearance dark|light|toggle`
- ⚡ **流畅优先**：`zram-generator`（zstd 内存压缩交换，4GB 内存 / Live 模式也不卡）+ KWin 合成器低延迟策略 + 关闭 Baloo 后台文件索引 + GTK 应用跟随主题（`kde-gtk-config`）
- 🧰 **开箱即用的国产办公/通讯套件**：内置 **WPS Office**（文字/表格/演示/PDF，原生兼容 docx/xlsx/pptx，默认打开 Office 文档）、**微信 Linux 版**、**QQ Linux 版**（均为腾讯/金山官方 Linux 原生客户端，已固定进 Dock；微软 Office 无 Linux 原生版，WPS 是更稳妥的替代）
- 🧰 **日常好用**：Spectacle 截图、系统监视器、Haruna 视频播放器、fastfetch、Firefox 中文语言包；fcitx5 交给 KWin 作为 Wayland 输入法（原生 Wayland 应用可输中文，不再弹“Wayland 诊断”）；首次进入桌面会弹出快捷键提示
- 🔍 **Spotlight**：`Super(Command) + Space` 呼出 KRunner；`Super + W` 打开调度中心（概览）
- 🇨🇳 **中文环境**：zh_CN.UTF-8、Noto CJK 字体、fcitx5 拼音（`Ctrl + Space` 切换）
- 🧩 **全部来自 Arch 官方仓库**，无需 AUR，无需自行编译

> 适用平台：x86_64。建议 4 GB+ 内存、30 GB+ 磁盘。

---

## 一、下载 ISO

最新构建发布在仓库的 **Releases → `iso-latest`**：

- 由于 GitHub Release 单文件限制 2 GB，ISO 被拆分为若干 `goldengate-os-*.iso.part-00`、`part-01` … 分卷
- 把**所有分卷 + `SHA256SUMS`** 下载到同一目录后合并并校验：

```bash
cat goldengate-os-*.iso.part-* > goldengate-os.iso
sha256sum -c SHA256SUMS
```

- 写入 U 盘（任选其一）：
  - Linux：`sudo dd if=goldengate-os.iso of=/dev/sdX bs=4M status=progress oflag=sync`
  - Windows：用 [Rufus](https://rufus.ie)（DD 模式）或 [balenaEtcher](https://etcher.balena.io)
- 虚拟机：VirtualBox / VMware / QEMU 直接挂载 ISO 即可（建议启用 3D 加速；显存 ≥ 128 MB）

## 二、启动与体验（Live 模式）

1. 从 U 盘 / ISO 启动，选择 **GoldenGate OS**，几秒后自动进入桌面（无需密码）。
2. Live 账号：用户 `goldengate`，密码 `goldengate`（Live 下 `sudo` 免密）。
3. 联网即用：NetworkManager 自动连接有线网络，无线可在右上角托盘里选择 Wi-Fi；Firefox 默认主页可直达网络。

## 三、安装到硬盘

桌面双击 **「安装 GoldenGate OS」**（或在终端执行 `sudo /usr/local/bin/goldengate-install-live`）：

- 单块硬盘：自动识别并直接安装，全程无需选择
- 多块硬盘：列出磁盘后输入序号即可
- 高级选项：`sudo goldengate-install-live --disk /dev/nvme0n1 --appearance dark --password 你的密码`

安装内容：

| 项目 | 默认值 |
|---|---|
| 用户 / 密码 | `goldengate` / `goldengate`（安装后请 `passwd` 修改） |
| 登录界面 | SDDM（WhiteSur Liquid 主题） |
| 启动方式 | UEFI：GPT + 1G ESP + systemd-boot；BIOS：GPT + 8M BIOS boot + GRUB |
| 根分区 | ext4（卷标 `GOLDENGATE`），另建 4G `/swapfile`（`--swap-size 0` 可关闭） |
| 时区 / 语言 | Asia/Shanghai / zh_CN.UTF-8 |
| 预装应用 | **WPS Office（文字/表格/演示/PDF）**、**微信 Linux 版**、**QQ Linux 版**、Firefox（含中文语言包）、Dolphin、Konsole、Kate、Ark、Gwenview、Okular、KCalc、Haruna 视频、Spectacle 截图、系统监视器、fastfetch、系统设置、Discover 等 |

安装完成后 `reboot` 并拔出安装介质即可。

## 四、日常使用与个性化

```bash
goldengate-appearance dark      # 切换到深色液态玻璃（午夜玻璃壁纸）
goldengate-appearance light     # 切换到浅色液态玻璃（金门晨曦壁纸）
goldengate-appearance toggle    # 在深浅之间切换
goldengate-layout --apply       # 重新生成 顶栏菜单 + 悬浮 Dock（布局乱了时用）
goldengate-layout --status      # 查看当前外观 / 壁纸 / 布局状态与日志位置
```

- 应用菜单（点左上角  → 或按 `Super`）里也有 **「重新应用 macOS 27 桌面布局」**、**「切换到深色/浅色外观」**。
- 壁纸共 4 张：`/usr/share/wallpapers/GoldenGate/`
  - `wallpaper-01-golden-gate-dawn.png`（浅色默认 · 金门晨曦）
  - `wallpaper-02-liquid-glass-flow.png`（液态流光）
  - `wallpaper-03-liquid-glass-night.png`（深色默认 · 夜幕玻璃）
  - `wallpaper-04-golden-gate-night.png`（夜色金门）
- 更换壁纸：右键桌面 → 配置桌面 → 选择 `/usr/share/wallpapers/GoldenGate/` 下任一图片（深浅外观切换时会恢复对应默认壁纸）。
- 液态玻璃强度：系统设置 → 桌面与壁纸/窗口装饰/工作区行为 → 桌面特效 → 模糊（KWin Blur 已预设 强度 16 / 噪声 4 / 饱和 150）。
- 快捷键：`Super+Space` 聚焦搜索（KRunner）、`Super+W` 调度中心、`Super` 打开 Apple 启动器、`Ctrl+Space` fcitx5 中英文切换、`PrintScreen` 截图（其余为 KDE Plasma 默认快捷键）。
- 流畅度调优（已默认启用）：`/etc/systemd/zram-generator.conf` 创建 zstd 压缩的 zram 交换分区（最多 8GB，优先于磁盘 swap）；`/etc/sysctl.d/99-goldengate-zram.conf` 配套内核参数；KWin `LatencyPolicy=Low`；Baloo 文件索引关闭。如需恢复索引：系统设置 → 搜索 → 关闭/开启文件索引。

## 五、仓库结构

```
.
├── install.sh                 # 安装器：全新安装到硬盘（--dry-run 预演 / --theme-only 仅换肤）
├── scripts/
│   ├── lib.sh                 # 日志、切用户执行、kwriteconfig6 封装
│   ├── packages.sh            # 软件包清单（live / target、UEFI/BIOS、intel/amd 微码）
│   ├── fetch-upstream.sh      # 按固定提交下载上游主题源码（可复现）
│   ├── apply-theme.sh         # 主题应用核心（root 资源 + 用户配置 + 布局）
│   ├── layout.js              # Plasma 顶栏 + 悬浮 Dock 布局脚本（evaluateScript）
│   ├── goldengate-layout      # 布局应用/首登自启/状态查询
│   ├── goldengate-appearance  # 浅色/深色切换
│   └── chroot-setup.sh        # 安装阶段在 arch-chroot 内执行的配置脚本
├── configs/                   # fontconfig 字体替换、fcitx5 拼音配置
├── assets/
│   ├── wallpapers/            # 4 张原创 2048×1152 Live 壁纸
│   └── icons/                 # 原创橙子启动器 Logo、用户头像
├── iso/
│   ├── build.sh               # 在 Arch 环境里构建 ISO（mkarchiso）
│   └── profile/               # archiso profile（releng 改写：自动登录、无安装向导、直接进桌面）
├── tests/
│   ├── verify.sh              # 静态自检（CI 与本地均可运行）
│   └── stub-kwriteconfig6     # 离线测试桩
└── .github/workflows/build-iso.yml   # GitHub Actions：archlinux 容器内构建 ISO 并发布 iso-latest
```

## 六、自行构建

方式 A · GitHub Actions（推荐）：推送代码 / 手动触发 `Build GoldenGate OS ISO` 工作流，完成后在 Releases 的 `iso-latest` 或 Actions Artifacts 下载。

方式 B · 本机 Arch Linux：

```bash
sudo pacman -S --needed archiso rsync curl git
sudo bash iso/build.sh          # 产物在 out/goldengate-os-27.*.iso
```

## 七、在已有 Arch 桌面上一键换肤

```bash
sudo ./install.sh --theme-only --appearance dark   # 只安装主题/布局/登录界面，不分区不装系统
```

## 八、主题来源与致谢

| 组件 | 来源 | 许可 |
|---|---|---|
| WhiteSur-kde（含 WhiteSur Liquid 液态玻璃变体） | [vinceliuice/WhiteSur-kde](https://github.com/vinceliuice/WhiteSur-kde) @ `cf4df59` | GPL-3.0 |
| MacTahoe 图标 / 指针 | [vinceliuice/MacTahoe-icon-theme](https://github.com/vinceliuice/MacTahoe-icon-theme) @ `839848b` | GPL-3.0 |
| 菜单栏 / 开机动画 Logo | GoldenGate OS 原创橙色水果图形（`assets/icons/orange.svg`） | MIT |
| 基础系统 | Arch Linux 官方仓库（Plasma 6.8 / Linux 7.x / SDDM / Kvantum / fcitx5 …） | 各自许可 |

GoldenGate OS 自身脚本与壁纸以 MIT 许可发布，见 [LICENSE](LICENSE)。本项目与 Apple Inc. 无关，仅作桌面风格致敬；Logo 与壁纸/照片素材均为原创生成或绘制。