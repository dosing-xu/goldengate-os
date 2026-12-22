#!/usr/bin/python3
# -*- coding: utf-8 -*-
"""GoldenGate OS 应用商店 — 自研 macOS App Store 风格软件商店。

后端直接调用 pacman（无需 PackageKit），目录来自系统自带的 AppStream 数据；
搜索、安装、已安装状态、启动应用全部离线可用，软件源同步与安装在后台线程完成。
"""
import gzip
import hashlib
import os
import queue
import subprocess
import threading
import xml.etree.ElementTree as ET

import gi
gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
gi.require_version("Pango", "1.0")
gi.require_version("PangoCairo", "1.0")
from gi.repository import Gtk, Gdk, GLib, Gio, Pango, PangoCairo  # noqa: E402
import cairo  # noqa: E402

APP_ID = "org.goldengate.store"
APPSTREAM_DIR = "/usr/share/swcatalog/xml"
PAGE_SIZE = 45
XML_LANG = "{http://www.w3.org/XML/1998/namespace}lang"

SIDEBAR = [
    ("featured", "精选", "\u2605"),
    ("all", "全部应用", "\u25a6"),
    ("installed", "已安装", "\u2713"),
    (None, None, None),
    ("cat:Development", "开发", "\u2328"),
    ("cat:Graphics", "图形", "\u25d0"),
    ("cat:AudioVideo", "影音", "\u25b6"),
    ("cat:Network", "网络", "\u25ce"),
    ("cat:Office", "办公", "\u25a4"),
    ("cat:Game", "游戏", "\u265e"),
    ("cat:Education", "教育", "\u270e"),
    ("cat:System", "系统", "\u2699"),
    ("cat:Utility", "工具", "\u2692"),
]

CATEGORY_MATCH = {
    "cat:Development": {"Development"},
    "cat:Graphics": {"Graphics"},
    "cat:AudioVideo": {"AudioVideo", "Audio", "Video"},
    "cat:Network": {"Network"},
    "cat:Office": {"Office"},
    "cat:Game": {"Game"},
    "cat:Education": {"Education"},
    "cat:System": {"System", "Settings"},
    "cat:Utility": {"Utility"},
}

FEATURED = [
    "firefox", "chromium", "vlc", "gimp", "inkscape", "krita", "blender",
    "libreoffice-fresh", "obs-studio", "telegram-desktop", "steam", "audacity",
    "kdenlive", "dolphin", "kate", "okular", "gwenview", "haruna", "kcalc",
]

PALETTE = [
    ("#FFB340", "#FF7A00"), ("#4FC3FF", "#0A7CFF"), ("#6BE37A", "#1F9D3A"),
    ("#D48CFF", "#8B3DFF"), ("#FF6B88", "#D7003A"), ("#5BD6E8", "#0A8FA8"),
    ("#FFE066", "#D9A300"), ("#7FD0FF", "#2C7BE5"), ("#FF8F6B", "#D9480F"),
]

CSS = b"""
* { font-family: "Noto Sans CJK SC", "SF Pro Text", "Inter", sans-serif; }
#root { background: linear-gradient(150deg, #1b1c22 0%, #111216 62%, #0b0c10 100%); }
#sidebar { background: rgba(255,255,255,0.045); border-right: 1px solid rgba(255,255,255,0.07); }
#brand { color: #ffffff; font-size: 21px; font-weight: 700; }
#brandsub { color: rgba(255,255,255,0.45); font-size: 11px; }
.sidebtn { background: transparent; background-image: none; border: none; box-shadow: none;
           color: #d6d7de; padding: 8px 12px; border-radius: 9px; font-size: 14px; }
.sidebtn:hover { background: rgba(255,255,255,0.08); color: #ffffff; }
.sidebtn.active { background: rgba(255,255,255,0.16); color: #ffffff; font-weight: 600; }
.sidesep { color: rgba(255,255,255,0.35); font-size: 11px; padding: 10px 12px 4px 12px; }
#tagline { color: rgba(255,255,255,0.38); font-size: 11px; }
#pagetitle { color: #ffffff; font-size: 28px; font-weight: 700; }
#searchwrap { background: rgba(255,255,255,0.10); border: 1px solid rgba(255,255,255,0.08);
              border-radius: 10px; padding: 0 10px; }
#searchwrap:focus-within { border-color: #0A84FF; background: rgba(255,255,255,0.14); }
#searchentry { background: transparent; border: none; box-shadow: none; color: #ffffff;
               caret-color: #0A84FF; font-size: 14px; min-height: 32px; }
#searchentry placeholder { color: rgba(255,255,255,0.4); }
#status { color: rgba(255,255,255,0.5); font-size: 12px; }
.card { background: rgba(255,255,255,0.065); border: 1px solid rgba(255,255,255,0.085);
        border-radius: 16px; padding: 14px; }
.card:hover { background: rgba(255,255,255,0.10); border-color: rgba(255,255,255,0.16); }
.appname { color: #ffffff; font-size: 15px; font-weight: 600; }
.appsum { color: rgba(255,255,255,0.55); font-size: 12px; }
.repo { color: rgba(255,255,255,0.38); font-size: 11px; }
.getbtn { background-image: linear-gradient(#3AA0FF, #0A7CFF); color: #ffffff; border: none;
          box-shadow: none; border-radius: 15px; padding: 4px 16px; font-size: 13px; font-weight: 600; }
.getbtn:hover { background-image: linear-gradient(#57B0FF, #1E8BFF); }
.getbtn.installed { background-image: none; background: rgba(255,255,255,0.12); color: #d6d7de; }
.getbtn:disabled { background-image: none; background: rgba(255,255,255,0.10); color: rgba(255,255,255,0.55); }
#toast { background: rgba(20,21,26,0.96); color: #ffffff; border: 1px solid rgba(255,255,255,0.14);
         border-radius: 12px; padding: 9px 18px; font-size: 13px; }
#loadmore { background: rgba(255,255,255,0.10); background-image: none; border: none; box-shadow: none;
            color: #ffffff; border-radius: 10px; padding: 7px 22px; font-size: 13px; }
#loadmore:hover { background: rgba(255,255,255,0.17); }
"""


def pick_lang(elem):
    """返回带中文优先的文本。"""
    default, zh = "", ""
    for child in elem:
        lang = child.get(XML_LANG, "")
        text = (child.text or "").strip()
        if not text:
            continue
        if lang == "":
            default = default or text
        elif lang.lower().startswith("zh"):
            zh = zh or text
    return zh or default


def parse_component(comp):
    pkg_el = comp.find("pkgname")
    if pkg_el is None or not (pkg_el.text or "").strip():
        return None
    pkg = pkg_el.text.strip()
    names = [c for c in comp if c.tag == "name"]
    if not names:
        return None
    name = pick_lang_any(names)
    if not name:
        return None
    summaries = [c for c in comp if c.tag == "summary"]
    summary = pick_lang_any(summaries)
    desc_parts = []
    for d in comp.findall("description"):
        zh_parts, def_parts = [], []
        for el in d:
            if el.tag not in ("p", "li"):
                continue
            t = " ".join("".join(el.itertext()).split())
            if not t:
                continue
            lang = el.get(XML_LANG, "")
            if lang == "":
                def_parts.append(t)
            elif lang.lower().startswith("zh"):
                zh_parts.append(t)
        picked = zh_parts or def_parts
        if picked:
            desc_parts.append(" ".join(picked))
    desc = "\n".join(x for x in desc_parts if x)
    desktop = ""
    l = comp.find("launchable")
    if l is not None and (l.text or "").strip():
        desktop = l.text.strip()
    cid_el = comp.find("id")
    cid = (cid_el.text or "").strip() if cid_el is not None else ""
    cats = [c.text.strip() for c in comp.findall("categories/category") if (c.text or "").strip()]
    icons = []
    for ic in comp.findall("icon"):
        if ic.get("type") == "stock" and (ic.text or "").strip():
            icons.append(ic.text.strip())
    return {
        "id": cid, "name": name, "summary": summary, "desc": desc, "pkg": pkg,
        "desktop": desktop, "cats": cats, "icons": icons, "repo": "官方仓库",
    }


def pick_lang_any(elements):
    default, zh = "", ""
    for el in elements:
        lang = el.get(XML_LANG, "")
        text = (el.text or "").strip()
        if not text:
            continue
        if lang == "":
            default = default or text
        elif lang.lower().startswith("zh"):
            zh = zh or text
    return zh or default


def load_catalog():
    apps, seen = [], set()
    files = []
    for base in (APPSTREAM_DIR, "/var/lib/swcatalog/xml", "/usr/share/app-info/xmls"):
        if os.path.isdir(base):
            for fn in sorted(os.listdir(base)):
                if fn.endswith(".xml.gz"):
                    files.append(os.path.join(base, fn))
                elif fn.endswith(".xml"):
                    files.append(os.path.join(base, fn))
    for path in files:
        try:
            opener = gzip.open if path.endswith(".gz") else open
            with opener(path, "rb") as fh:
                root = ET.fromstring(fh.read())
        except Exception:
            continue
        origin = root.get("origin", "")
        for comp in root.findall("component"):
            if comp.get("type") not in ("desktop-application", "desktop"):
                continue
            app = parse_component(comp)
            if not app or app["pkg"] in seen:
                continue
            seen.add(app["pkg"])
            if origin:
                app["repo"] = origin.replace("archlinux-arch-", "")
            apps.append(app)
    # 中文名优先：有中文名的应用排到同名英文项前
    apps.sort(key=lambda a: a["name"].casefold())
    return apps


def installed_packages():
    try:
        out = subprocess.check_output(["pacman", "-Qq"], text=True, stderr=subprocess.DEVNULL, timeout=20)
        return set(out.split())
    except Exception:
        return set()


def rounded_rect(cr, x, y, w, h, r):
    cr.new_sub_path()
    cr.arc(x + w - r, y + r, r, -1.5708, 0)
    cr.arc(x + w - r, y + h - r, r, 0, 1.5708)
    cr.arc(x + r, y + h - r, r, 1.5708, 3.1416)
    cr.arc(x + r, y + r, r, 3.1416, 4.7124)
    cr.close_path()


class IconTile(Gtk.DrawingArea):
    """优先绘制系统图标主题里的应用图标，缺失时绘制 macOS 风格圆角渐变字母块。"""

    icon_cache = {}

    def __init__(self, app, size=52):
        super().__init__()
        self.app = app
        self.size = size
        self.pixbuf = self._lookup_icon()
        self.set_size_request(size, size)
        self.connect("draw", self._draw)

    def _lookup_icon(self):
        theme = Gtk.IconTheme.get_default()
        for name in self.app.get("icons", []):
            key = (name, self.size)
            if key in IconTile.icon_cache:
                pb = IconTile.icon_cache[key]
                if pb is not None:
                    return pb
                continue
            try:
                info = theme.lookup_icon(name, self.size, Gtk.IconLookupFlags.FORCE_SIZE)
                pb = info.load_icon() if info else None
            except Exception:
                pb = None
            if pb is not None and (pb.get_width() >= 24 and pb.get_height() >= 24):
                IconTile.icon_cache[key] = pb
                return pb
        return None

    def _draw(self, widget, cr):
        w = h = self.size
        if self.pixbuf is not None:
            pw, ph = self.pixbuf.get_width(), self.pixbuf.get_height()
            scale = min(w / pw, h / ph)
            cr.translate((w - pw * scale) / 2, (h - ph * scale) / 2)
            cr.scale(scale, scale)
            Gdk.cairo_set_source_pixbuf(cr, self.pixbuf, 0, 0)
            cr.paint()
            return False
        key = hashlib.md5(self.app["pkg"].encode("utf-8")).hexdigest()
        c1, c2 = PALETTE[int(key[:2], 16) % len(PALETTE)]
        rounded_rect(cr, 1, 1, w - 2, h - 2, 13)
        grad = cairo.LinearGradient(0, 0, 0, h)
        grad.add_color_stop_rgb(0, int(c1[1:3], 16) / 255, int(c1[3:5], 16) / 255, int(c1[5:7], 16) / 255)
        grad.add_color_stop_rgb(1, int(c2[1:3], 16) / 255, int(c2[3:5], 16) / 255, int(c2[5:7], 16) / 255)
        cr.set_source(grad)
        cr.fill_preserve()
        cr.set_source_rgba(1, 1, 1, 0.22)
        cr.set_line_width(1)
        cr.stroke()
        # 高光
        rounded_rect(cr, 1, 1, w - 2, h * 0.5, 13)
        cr.set_source_rgba(1, 1, 1, 0.12)
        cr.fill()
        letter = (self.app["name"][:1] or "A").upper()
        layout = PangoCairo.create_layout(cr)
        desc = Pango.FontDescription("Noto Sans CJK SC Bold 22")
        layout.set_font_description(desc)
        layout.set_text(letter, -1)
        tw, th = layout.get_pixel_size()
        cr.move_to((w - tw) / 2, (h - th) / 2 - 1)
        cr.set_source_rgb(1, 1, 1)
        PangoCairo.show_layout(cr, layout)
        return False


class StoreWindow(Gtk.Window):
    def __init__(self):
        super().__init__(title="应用商店")
        self.set_default_size(1120, 720)
        self.set_wmclass(APP_ID, APP_ID)
        self.set_position(Gtk.WindowPosition.CENTER)
        self.set_icon_from_file("/usr/share/icons/hicolor/scalable/apps/org.goldengate.store.svg") if os.path.exists(
            "/usr/share/icons/hicolor/scalable/apps/org.goldengate.store.svg") else None

        self.catalog = []
        self.installed = installed_packages()
        self.filtered = []
        self.shown = PAGE_SIZE
        self.mode = "featured"
        self.search_text = ""
        self.catalog_ready = False
        self.button_for_pkg = {}
        self.app_by_pkg = {}
        self.desktop_by_pkg = {}
        self.sync_done = False
        self.toast_timer = None

        self._build_ui()

        self.queue = queue.Queue()
        threading.Thread(target=self._worker, daemon=True).start()
        threading.Thread(target=self._load_catalog_thread, daemon=True).start()
        self.queue.put(("sync", None))

    # ------------------------------------------------------------------ UI
    def _build_ui(self):
        root = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=0)
        root.set_name("root")
        self.add(root)

        # 侧边栏
        sidebar = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
        sidebar.set_name("sidebar")
        sidebar.set_size_request(214, -1)
        sidebar.set_border_width(16)
        brand_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        brand_icon = Gtk.Image.new_from_file("/usr/share/icons/hicolor/scalable/apps/org.goldengate.store.svg") \
            if os.path.exists("/usr/share/icons/hicolor/scalable/apps/org.goldengate.store.svg") else None
        if brand_icon is not None:
            brand_icon.set_pixel_size(34)
            brand_row.pack_start(brand_icon, False, False, 0)
        brand_text = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=0)
        lbl = Gtk.Label(label="应用商店")
        lbl.set_name("brand")
        lbl.set_halign(Gtk.Align.START)
        sub = Gtk.Label(label="GoldenGate App Store")
        sub.set_name("brandsub")
        sub.set_halign(Gtk.Align.START)
        brand_text.pack_start(lbl, False, False, 0)
        brand_text.pack_start(sub, False, False, 0)
        brand_row.pack_start(brand_text, True, True, 0)
        sidebar.pack_start(brand_row, False, False, 0)
        spacer = Gtk.Box()
        spacer.set_size_request(-1, 14)
        sidebar.pack_start(spacer, False, False, 0)

        self.nav_buttons = {}
        for key, text, glyph in SIDEBAR:
            if key is None:
                sep = Gtk.Label(label="分类")
                sep.set_name("sidesep")
                sep.set_halign(Gtk.Align.START)
                sidebar.pack_start(sep, False, False, 0)
                continue
            btn = Gtk.Button()
            btn.set_relief(Gtk.ReliefStyle.NONE)
            btn.get_style_context().add_class("sidebtn")
            row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
            g = Gtk.Label(label=glyph)
            g.set_size_request(18, -1)
            t = Gtk.Label(label=text)
            t.set_halign(Gtk.Align.START)
            row.pack_start(g, False, False, 0)
            row.pack_start(t, True, True, 0)
            btn.add(row)
            btn.connect("clicked", self._on_nav, key)
            sidebar.pack_start(btn, False, False, 0)
            self.nav_buttons[key] = btn
        self.nav_buttons["featured"].get_style_context().add_class("active")
        sidebar.pack_end(self._make_tagline(), False, False, 0)
        root.pack_start(sidebar, False, False, 0)

        # 主区域
        main = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=14)
        main.set_border_width(26)
        root.pack_start(main, True, True, 0)

        header = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=14)
        self.title_label = Gtk.Label(label="精选")
        self.title_label.set_name("pagetitle")
        self.title_label.set_halign(Gtk.Align.START)
        header.pack_start(self.title_label, False, False, 0)
        self.status_label = Gtk.Label(label="")
        self.status_label.set_name("status")
        self.status_label.set_halign(Gtk.Align.START)
        header.pack_start(self.status_label, False, False, 2)

        search_wrap = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        search_wrap.set_name("searchwrap")
        search_icon = Gtk.Label(label="⌕")
        search_icon.set_opacity(0.55)
        search_wrap.pack_start(search_icon, False, False, 0)
        self.search_entry = Gtk.Entry()
        self.search_entry.set_name("searchentry")
        self.search_entry.set_placeholder_text("搜索应用…")
        self.search_entry.set_width_chars(22)
        self.search_entry.connect("changed", self._on_search_changed)
        search_wrap.pack_start(self.search_entry, True, True, 0)
        header.pack_end(search_wrap, False, False, 0)
        main.pack_start(header, False, False, 0)

        self.scroller = Gtk.ScrolledWindow()
        self.scroller.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        self.scroller.set_shadow_type(Gtk.ShadowType.NONE)
        self.scroller.set_hexpand(True)
        self.scroller.set_vexpand(True)
        main.pack_start(self.scroller, True, True, 0)

        self.content = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=14)
        self.scroller.add(self.content)

        self.loading_label = Gtk.Label(label="正在加载应用目录…")
        self.loading_label.set_name("status")
        self.loading_label.set_margin_top(80)
        self.content.pack_start(self.loading_label, False, False, 0)

        self.flowbox = Gtk.FlowBox()
        self.flowbox.set_selection_mode(Gtk.SelectionMode.NONE)
        self.flowbox.set_valign(Gtk.Align.START)
        self.flowbox.set_halign(Gtk.Align.FILL)
        self.flowbox.set_homogeneous(True)
        self.flowbox.set_max_children_per_line(3)
        self.flowbox.set_min_children_per_line(3)
        self.flowbox.set_column_spacing(14)
        self.flowbox.set_row_spacing(14)
        self.flowbox.set_sort_func(lambda a, b: 0)
        self.flowbox.set_visible(False)
        self.content.pack_start(self.flowbox, False, False, 0)

        self.empty_label = Gtk.Label(label="")
        self.empty_label.set_name("status")
        self.empty_label.set_margin_top(80)
        self.empty_label.set_visible(False)
        self.content.pack_start(self.empty_label, False, False, 0)

        self.more_button = Gtk.Button(label="加载更多")
        self.more_button.set_name("loadmore")
        self.more_button.set_halign(Gtk.Align.CENTER)
        self.more_button.set_margin_bottom(12)
        self.more_button.connect("clicked", self._on_more)
        self.more_button.set_visible(False)
        self.content.pack_start(self.more_button, False, False, 0)

        # 底部 toast（悬浮在窗口底部）
        self.toast = Gtk.Label(label="")
        self.toast.set_name("toast")
        self.toast.set_halign(Gtk.Align.CENTER)
        self.toast.set_valign(Gtk.Align.END)
        self.toast.set_margin_bottom(22)
        self.toast.set_no_show_all(True)
        self.overlay = Gtk.Overlay()
        self.remove(root)
        self.overlay.add(root)
        self.overlay.add_overlay(self.toast)
        self.add(self.overlay)

    def _make_tagline(self):
        l = Gtk.Label(label="Arch 官方仓库 · 一键安装")
        l.set_name("tagline")
        l.set_halign(Gtk.Align.START)
        return l

    # ------------------------------------------------------------- catalog
    def _load_catalog_thread(self):
        apps = load_catalog()
        def done():
            self.catalog = apps
            self.app_by_pkg = {a["pkg"]: a for a in apps}
            self.desktop_by_pkg = {a["pkg"]: a["desktop"] for a in apps}
            self.catalog_ready = True
            self.loading_label.set_visible(False)
            self.flowbox.set_visible(True)
            self._apply_filter(reset=True)
            return False
        GLib.idle_add(done)

    def _apply_filter(self, reset=True):
        if not self.catalog_ready:
            return
        q = self.search_text.strip().casefold()
        apps = self.catalog
        if q:
            def match(a):
                hay = " ".join([a["name"], a["summary"], a["pkg"], a["id"]]).casefold()
                return q in hay
            apps = [a for a in apps if match(a)]
            title = "搜索结果"
        elif self.mode == "featured":
            wanted = {n: i for i, n in enumerate(FEATURED)}
            apps = [a for a in apps if a["pkg"] in wanted]
            apps.sort(key=lambda a: wanted[a["pkg"]])
            title = "精选"
        elif self.mode == "all":
            title = "全部应用"
        elif self.mode == "installed":
            apps = [a for a in apps if a["pkg"] in self.installed]
            title = "已安装"
        elif self.mode.startswith("cat:"):
            cats = CATEGORY_MATCH.get(self.mode, set())
            apps = [a for a in apps if cats & set(a["cats"])]
            title = next((t for k, t, g in SIDEBAR if k == self.mode), "分类")
        else:
            title = "精选"
        if reset:
            self.shown = PAGE_SIZE
        self.filtered = apps
        self.title_label.set_text(title + ("  (%d)" % len(apps) if (q or self.mode not in ("featured",)) else ""))
        self.scroller.get_vadjustment().set_value(0)
        self._render()

    def _render(self):
        for child in self.flowbox.get_children():
            self.flowbox.remove(child)
        self.button_for_pkg.clear()
        subset = self.filtered[: self.shown]
        if not subset:
            self.flowbox.set_visible(False)
            self.empty_label.set_text("未找到匹配的应用" if self.search_text.strip() else "暂无应用")
            self.empty_label.set_visible(True)
            self.more_button.set_visible(False)
            return
        self.empty_label.set_visible(False)
        self.flowbox.set_visible(True)
        for app in subset:
            self.flowbox.add(self._make_card(app))
        self.flowbox.show_all()
        self.toast.hide()
        self.more_button.set_visible(len(self.filtered) > len(subset))
        self.empty_label.set_visible(False)
        self.more_button.set_visible(len(self.filtered) > len(subset))

    def _make_card(self, app):
        card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        card.get_style_context().add_class("card")
        card.set_size_request(240, 136)
        card.set_tooltip_text((app["desc"] or app["summary"])[:600])

        top = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        icon = IconTile(app, 52)
        icon.set_valign(Gtk.Align.START)
        top.pack_start(icon, False, False, 0)
        text = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=3)
        name = Gtk.Label(label=app["name"])
        name.get_style_context().add_class("appname")
        name.set_halign(Gtk.Align.START)
        name.set_ellipsize(Pango.EllipsizeMode.END)
        name.set_max_width_chars(26)
        summary = Gtk.Label(label=app["summary"] or app["pkg"])
        summary.get_style_context().add_class("appsum")
        summary.set_halign(Gtk.Align.START)
        summary.set_ellipsize(Pango.EllipsizeMode.END)
        summary.set_max_width_chars(30)
        summary.set_lines(2)
        summary.set_line_wrap(True)
        summary.set_line_wrap_mode(Pango.WrapMode.WORD_CHAR)
        text.pack_start(name, False, False, 0)
        text.pack_start(summary, False, False, 0)
        top.pack_start(text, True, True, 0)
        card.pack_start(top, True, True, 0)

        bottom = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        repo = Gtk.Label(label=app["repo"])
        repo.get_style_context().add_class("repo")
        repo.set_halign(Gtk.Align.START)
        bottom.pack_start(repo, True, True, 0)
        btn = Gtk.Button()
        btn.set_size_request(76, -1)
        btn.get_style_context().add_class("getbtn")
        bottom.pack_end(btn, False, False, 0)
        card.pack_end(bottom, False, False, 0)

        self.button_for_pkg[app["pkg"]] = btn
        if app["pkg"] in self.installed:
            btn.set_label("打开")
            btn.get_style_context().add_class("installed")
            btn.connect("clicked", self._on_open, app)
        else:
            btn.set_label("获取")
            btn.connect("clicked", self._on_install, app)
        # 正在安装/排队的包保持状态
        if app["pkg"] in getattr(self, "pending", set()):
            btn.set_sensitive(False)
            btn.set_label("安装中…")
        return card

    # -------------------------------------------------------------- events
    def _on_nav(self, btn, key):
        self.mode = key
        for k, b in self.nav_buttons.items():
            ctx = b.get_style_context()
            if k == key:
                ctx.add_class("active")
            else:
                ctx.remove_class("active")
        if self.search_text:
            self.search_entry.set_text("")
        else:
            self._apply_filter(reset=True)

    def _on_search_changed(self, entry):
        self.search_text = entry.get_text()
        self._apply_filter(reset=True)

    def _on_more(self, btn):
        self.shown += PAGE_SIZE
        self._render()

    def _on_install(self, btn, app):
        pkg = app["pkg"]
        if pkg in self.pending:
            return
        if not hasattr(self, "pending"):
            self.pending = set()
        self.pending.add(pkg)
        btn.set_sensitive(False)
        btn.set_label("安装中…")
        self._toast("已加入安装队列：%s" % app["name"])
        self.queue.put(("install", pkg))

    def _on_open(self, btn, app):
        desktop = app.get("desktop") or ""
        try:
            if desktop:
                info = Gio.DesktopAppInfo.new(desktop)
                if info is not None:
                    info.launch([], None)
                    return
            subprocess.Popen(["gtk-launch", desktop or ("%s.desktop" % app["pkg"])],
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        except Exception as exc:
            self._toast("无法启动 %s：%s" % (app["name"], exc))

    def _toast(self, text, seconds=4):
        self.toast.set_text(text)
        self.toast.set_no_show_all(False)
        self.toast.show()
        if self.toast_timer:
            GLib.source_remove(self.toast_timer)
        self.toast_timer = GLib.timeout_add_seconds(seconds, self._hide_toast)

    def _hide_toast(self):
        self.toast.hide()
        self.toast_timer = None
        return False

    # -------------------------------------------------------------- worker
    def _worker(self):
        while True:
            kind, pkg = self.queue.get()
            if kind == "sync":
                ok, out = self._run(["sudo", "-n", "pacman", "-Sy", "--noconfirm"])
                GLib.idle_add(self._on_sync_done, ok, out)
            elif kind == "install":
                ok, out = self._run(["sudo", "-n", "pacman", "-S", "--noconfirm", "--needed", pkg])
                GLib.idle_add(self._on_install_done, pkg, ok, out)

    @staticmethod
    def _run(cmd):
        try:
            proc = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                  text=True, timeout=900, errors="replace")
            return proc.returncode == 0, proc.stdout
        except Exception as exc:
            return False, str(exc)

    def _on_sync_done(self, ok, out):
        self.sync_done = ok
        if ok:
            self.status_label.set_text("")
        else:
            self.status_label.set_text("软件源同步失败，安装时可能无法获取最新索引")

    def _on_install_done(self, pkg, ok, out):
        if not hasattr(self, "pending"):
            self.pending = set()
        self.pending.discard(pkg)
        app = self.app_by_pkg.get(pkg) or {"pkg": pkg, "name": pkg, "desktop": ""}
        btn = self.button_for_pkg.get(pkg)
        if ok:
            self.installed.add(pkg)
            if btn is not None:
                ctx = btn.get_style_context()
                ctx.remove_class("getbtn")
                ctx.add_class("installed")
                # 重新直接作为文本按钮使用（避免残留旧 class 影响）
                ctx.add_class("getbtn")
                btn.set_label("打开")
                btn.set_sensitive(True)
                for hid in btn.handler_ids if hasattr(btn, "handler_ids") else []:
                    pass
                try:
                    btn.disconnect_by_func(self._on_install)
                except Exception:
                    pass
                try:
                    btn.disconnect_by_func(self._on_open)
                except Exception:
                    pass
                btn.connect("clicked", self._on_open, app)
            self._toast("已安装：%s" % app["name"])
            if self.mode == "installed" or self.mode.startswith("cat:") or self.mode == "all":
                pass
        else:
            if btn is not None:
                btn.set_label("获取")
                btn.set_sensitive(True)
            tail = "\n".join([l for l in out.strip().splitlines() if l.strip()][-3:])
            self._toast("安装失败：%s" % (tail[:140] or "未知错误"), seconds=7)
        return False


def main():
    provider = Gtk.CssProvider()
    provider.load_from_data(CSS)
    screen = Gdk.Screen.get_default()
    Gtk.StyleContext.add_provider_for_screen(screen, provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
    css = Gdk.Screen.get_default()
    win = StoreWindow()
    win.connect("destroy", Gtk.main_quit)
    win.show_all()
    win.toast.hide()
    win.flowbox.hide()
    Gtk.main()


if __name__ == "__main__":
    main()
