// ============================================================================
// GoldenGate OS — macOS 27 (Golden Gate) 风格 Plasma 6 桌面布局脚本
//
// 通过 org.kde.PlasmaShell.evaluateScript (D-Bus) 在运行中的 plasmashell 里执行：
//   - 顶部菜单栏：Apple 菜单(Kickoff) + 全局菜单(AppMenu) + 系统托盘 + 时钟
//   - 底部悬浮 Dock：图标任务管理器 + 分隔符 + 回收站
//   - 桌面壁纸
//
// 可注入的全局变量（由 goldengate-layout 在脚本前追加）：
//   GG_WALLPAPER        壁纸绝对路径
//   GG_MENU_ICON        Kickoff 菜单图标名（默认 goldengate-apple）
//   GG_TOPBAR_HEIGHT    顶栏高度（像素，默认 36）
//   GG_DOCK_HEIGHT      Dock 高度（像素，默认 72）
//   GG_DOCK_AUTOHIDE    true 时 Dock 自动避让窗口（默认 false，常驻显示）
// ============================================================================
(function () {
    function out(msg) { print("[goldengate] " + msg); }

    var wallpaper    = (typeof GG_WALLPAPER !== "undefined") ? String(GG_WALLPAPER) : "";
    var menuIcon     = (typeof GG_MENU_ICON !== "undefined") ? String(GG_MENU_ICON) : "goldengate-apple";
    var topBarHeight = (typeof GG_TOPBAR_HEIGHT !== "undefined") ? Number(GG_TOPBAR_HEIGHT) : 36;
    var dockHeight   = (typeof GG_DOCK_HEIGHT !== "undefined") ? Number(GG_DOCK_HEIGHT) : 72;
    var dockAutohide = (typeof GG_DOCK_AUTOHIDE !== "undefined") ? Boolean(GG_DOCK_AUTOHIDE) : false;

    out("layout begin");

    // ---- 1. 桌面壁纸 ---------------------------------------------------------
    var ds = desktops();
    for (var i = 0; i < ds.length; i++) {
        if (wallpaper !== "") {
            ds[i].wallpaperPlugin = "org.kde.image";
            ds[i].currentConfigGroup = ["Wallpaper", "org.kde.image", "General"];
            ds[i].writeConfig("Image", "file://" + wallpaper);
            out("wallpaper -> " + wallpaper);
        }
    }

    // ---- 2. 移除旧面板（保证幂等，可反复执行） -------------------------------
    var existing = panels();
    for (var p = existing.length - 1; p >= 0; p--) {
        existing[p].remove();
    }
    out("removed old panels: " + existing.length);

    // ---- 3. 顶部菜单栏（macOS Menu Bar） -------------------------------------
    var top = new Panel;
    top.location = "top";
    top.height = topBarHeight;
    top.lengthMode = "fill";
    top.alignment = "left";
    top.floating = false;          // 贴住屏幕顶边
    top.opacity = "translucent";   // 液态玻璃半透明
    top.hiding = "none";

    // 3.1 Apple 菜单（应用启动器）
    var kickoff = top.addWidget("org.kde.plasma.kickoff");
    kickoff.currentConfigGroup = ["General"];
    kickoff.writeConfig("icon", menuIcon);
    kickoff.currentConfigGroup = ["Shortcuts"];
    kickoff.writeConfig("global", "Alt+F1");

    // 3.2 全局菜单：当前应用的 文件/编辑/显示/… 菜单
    top.addWidget("org.kde.plasma.appmenu");

    // 3.3 弹簧：把托盘与时钟推到右侧
    top.addWidget("org.kde.plasma.panelspacer");

    // 3.4 系统托盘（Wi-Fi / 蓝牙 / 音量 / 电池 / 控制中心）
    top.addWidget("org.kde.plasma.systemtray");

    // 3.5 分隔符 + 时钟（日期 + 24 小时制时间）
    top.addWidget("org.kde.plasma.marginsseparator");
    var clock = top.addWidget("org.kde.plasma.digitalclock");
    clock.currentConfigGroup = ["Appearance"];
    clock.writeConfig("showDate", "true");
    clock.writeConfig("use24hFormat", "1");

    // ---- 4. 底部悬浮 Dock ----------------------------------------------------
    var dock = new Panel;
    dock.location = "bottom";
    dock.alignment = "center";
    dock.lengthMode = "fit";                 // 宽度随内容自适应
    dock.height = dockHeight;
    dock.floating = true;                    // 悬浮圆角玻璃底座
    dock.floatingApplets = true;
    dock.opacity = "translucent";
    dock.hiding = dockAutohide ? "dodgewindows" : "none";

    // 4.1 图标任务管理器（访达 / 浏览器 / 终端 / 系统设置 / App Store）
    var tasks = dock.addWidget("org.kde.plasma.icontasks");
    tasks.currentConfigGroup = ["General"];
    tasks.writeConfig("launchers", [
        "applications:org.kde.dolphin.desktop",
        "preferred://browser",
        "applications:org.kde.konsole.desktop",
        "applications:systemsettings.desktop",
        "applications:org.kde.discover.desktop"
    ]);
    tasks.writeConfig("showOnlyMinimized", "false");

    // 4.2 分隔符 + 回收站
    dock.addWidget("org.kde.plasma.marginsseparator");
    dock.addWidget("org.kde.plasma.trash");

    out("layout done panels=" + panels().length);
})();