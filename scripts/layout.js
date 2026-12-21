// ============================================================================
// GoldenGate OS — macOS 27 (Golden Gate) 像素级桌面外壳布局脚本
//
// 通过 org.kde.PlasmaShell.evaluateScript (D-Bus) 在运行中的 plasmashell 里执行：
//   - 顶部菜单栏：Apple 菜单(Kickoff) + 自定义访达菜单栏(org.goldengate.menubar)
//                 + 弹簧 + 自定义状态栏(org.goldengate.status：Wi-Fi/电池/聚焦/控制中心/中文日期时间)
//   - 底部悬浮 Dock：icontasks(14 个 macOS 风格应用图标) + 分隔符 + 回收站
//   - 桌面左上角小组件：日历 + 天气 + 照片卡片(org.goldengate.widgets)
//   - 桌面壁纸（深色默认 wallpaper-06-golden-gate-dark / 浅色默认 wallpaper-05-golden-gate-light）
//
// 重要：Plasma 6 新建 Panel 的属性会在视图初始化时被默认值覆盖，因此分两遍：
//   第一遍 GG_TUNE_ONLY=false 创建面板/控件/小组件并顺手设置一次；
//   goldengate-layout 等待约 1 秒后再以 GG_TUNE_ONLY=true 调第二遍，只对已存在面板做最终尺寸调校。
//
// 可注入的全局变量（由 goldengate-layout 在脚本前追加）：
//   GG_WALLPAPER        壁纸绝对路径
//   GG_MENU_ICON        Kickoff 菜单图标名（默认 goldengate-apple）
//   GG_TOPBAR_HEIGHT    顶栏高度（像素，默认 26）
//   GG_DOCK_HEIGHT      Dock 高度（像素，默认 92）
//   GG_DOCK_AUTOHIDE    true 时 Dock 自动避让窗口（默认 false，常驻显示）
//   GG_TUNE_ONLY        true 时只做面板最终调校（不重建）
// ============================================================================
(function () {
    function out(msg) { print("[goldengate] " + msg); }

    var wallpaper    = (typeof GG_WALLPAPER !== "undefined") ? String(GG_WALLPAPER) : "";
    var menuIcon     = (typeof GG_MENU_ICON !== "undefined") ? String(GG_MENU_ICON) : "goldengate-apple";
    var topBarHeight = (typeof GG_TOPBAR_HEIGHT !== "undefined") ? Number(GG_TOPBAR_HEIGHT) : 26;
    var dockHeight   = (typeof GG_DOCK_HEIGHT !== "undefined") ? Number(GG_DOCK_HEIGHT) : 92;
    var dockAutohide = (typeof GG_DOCK_AUTOHIDE !== "undefined") ? Boolean(GG_DOCK_AUTOHIDE) : false;
    var tuneOnly     = (typeof GG_TUNE_ONLY !== "undefined") ? Boolean(GG_TUNE_ONLY) : false;

    function findPanel(loc) {
        var ps = panels();
        for (var i = 0; i < ps.length; i++) {
            if (String(ps[i].location) === loc) return ps[i];
        }
        return null;
    }

    // ---- 第二遍：面板最终调校（已验证必须对已初始化的面板再设置一次才生效）----
    function tunePanels() {
        var top = findPanel("top");
        if (top) {
            top.height = topBarHeight;
            top.lengthMode = "fill";
            top.alignment = "left";
            top.floating = false;
            top.opacity = "translucent";
            top.hiding = "none";
        }
        var dock = findPanel("bottom");
        if (dock) {
            dock.height = dockHeight;
            dock.lengthMode = "fit";
            dock.alignment = "center";
            dock.floating = true;
            dock.opacity = "translucent";
            dock.hiding = dockAutohide ? "dodgewindows" : "none";
        }
        out("tuned top h=" + (top ? top.height : "none") + " | bottom h=" + (dock ? dock.height : "none"));
    }

    if (tuneOnly) {
        tunePanels();
        out("layout done panels=" + panels().length);
        return;
    }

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

    // ---- 3. 顶部菜单栏（macOS 27 Menu Bar：透明玻璃、贴顶、26px）--------------
    var top = new Panel;
    top.location = "top";
    top.height = topBarHeight;
    top.lengthMode = "fill";
    top.alignment = "left";
    top.floating = false;
    top.opacity = "translucent";
    top.hiding = "none";

    // 3.1  Apple 菜单（应用启动器，白色苹果图标）
    var kickoff = top.addWidget("org.kde.plasma.kickoff");
    kickoff.currentConfigGroup = ["General"];
    kickoff.writeConfig("icon", menuIcon);
    kickoff.currentConfigGroup = ["Shortcuts"];
    kickoff.writeConfig("global", "Alt+F1");

    // 3.2  访达菜单栏（访达 · 文件 · 编辑 · 显示 · 前往 · 窗口 · 帮助）
    top.addWidget("org.goldengate.menubar");

    // 3.3  弹簧：把状态栏推到最右侧
    top.addWidget("org.kde.plasma.panelspacer");

    // 3.4  状态栏（Wi-Fi / 电池 / 聚焦搜索 / 控制中心 / 中文日期时间）
    top.addWidget("org.goldengate.status");

    // ---- 4. 底部悬浮 Dock（液态玻璃圆角底座，居中，92px 大图标）---------------
    var dock = new Panel;
    dock.location = "bottom";
    dock.alignment = "center";
    dock.lengthMode = "fit";
    dock.height = dockHeight;
    dock.floating = true;
    dock.floatingApplets = true;
    dock.opacity = "translucent";
    dock.hiding = dockAutohide ? "dodgewindows" : "none";

    // 4.1  图标任务管理器：仿 macOS 27 Dock 的 14 个常驻应用（访达/浏览器/微信/QQ/WPS/终端/绘图/图库/视频/计算器/截屏/活动监视/设置/App Store）
    var tasks = dock.addWidget("org.kde.plasma.icontasks");
    tasks.currentConfigGroup = ["General"];
    tasks.writeConfig("launchers", [
        "applications:org.kde.dolphin.desktop",
        "preferred://browser",
        "applications:wechat-universal.desktop",
        "applications:qq.desktop",
        "applications:wps-office-wps.desktop",
        "applications:org.kde.konsole.desktop",
        "applications:org.kde.kate.desktop",
        "applications:org.kde.gwenview.desktop",
        "applications:org.kde.haruna.desktop",
        "applications:org.kde.kcalc.desktop",
        "applications:org.kde.spectacle.desktop",
        "applications:org.kde.plasma-systemmonitor.desktop",
        "applications:systemsettings.desktop",
        "applications:org.kde.discover.desktop"
    ]);
    tasks.writeConfig("showOnlyMinimized", "false");

    // 4.2  分隔符 + 回收站（对应 macOS Dock 右侧废纸篓区）
    dock.addWidget("org.kde.plasma.marginsseparator");
    dock.addWidget("org.kde.plasma.trash");

    // ---- 5. 桌面小组件（左上角：日历 + 天气 + 照片）--------------------------
    var widgets = desktops()[0].widgets();
    for (var w = widgets.length - 1; w >= 0; w--) {
        if (widgets[w].type === "org.goldengate.widgets") {
            try { widgets[w].remove(); } catch (e) {}
        }
    }
    try {
        desktops()[0].addWidget("org.goldengate.widgets", 36, 44, 324, 330);
        out("widget added: calendar + weather + photos");
    } catch (e2) {
        out("widget add failed: " + e2);
    }

    // 先调校一次（若值被覆盖，goldengate-layout 第二遍会再次调校）
    tunePanels();
    out("layout done panels=" + panels().length + " desktopWidgets=" + desktops()[0].widgets().length);
})();
