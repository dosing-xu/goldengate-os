// GoldenGate OS — macOS Launchpad 风格启动台
// Dock 最左侧图标点击后打开全屏应用网格：顶部聚焦搜索、分页图标网格、底部页码圆点。
// 通过 KDE Kicker 的 AppsModel 索引全部已安装应用，点击图标直接启动。
import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.kirigami as Kirigami
import org.kde.plasma.private.kicker as Kicker

PlasmoidItem {
    id: root

    preferredRepresentation: compactRepresentation
    toolTipMainText: "启动台"
    toolTipSubText: "查看全部应用程序"

    readonly property int columns: 7
    readonly property int rows: 4
    readonly property int pageSize: columns * rows
    readonly property int cellWidth: 122
    readonly property int cellHeight: 116
    property int currentPage: 0
    property int pageCount: 1
    property var appListModel: null
    property string searchText: ""

    function loadAppsModel() {
        if (!appsModel || appsModel.count === 0) {
            return;
        }
        var m = appsModel.modelForRow(0);
        if (!m) {
            return;
        }
        appListModel = m;
        filteredModel.filterByText(searchText);
        var n = Math.max(1, Math.ceil((m.count || 0) / pageSize));
        pageCount = n;
        if (currentPage >= n) {
            currentPage = 0;
        }
        appGrid.contentX = currentPage * appGrid.width;
    }

    function openLauncher() {
        if (!dashboard.visible) {
            dashboard.toggle();
        }
    }
    function closeLauncher() {
        if (dashboard.visible) {
            dashboard.toggle();
        }
    }
    function goPage(page) {
        if (!appGrid || page < 0 || page >= pageCount || page === currentPage) {
            return;
        }
        currentPage = page;
        appGrid.contentX = page * appGrid.width;
    }

    compactRepresentation: Item {
        id: compact
        implicitWidth: 62
        implicitHeight: 62
        Layout.minimumWidth: 62
        Layout.preferredWidth: 62
        Layout.fillHeight: true

        // 直接渲染 1024 PNG 到与 Plasma 原生 Dock 图标同样的 56px 槽位，
        // 避免 Kirigami.Icon 固定 52px 且从多尺寸位图里挑到 48px 版本而小一圈；
        // 配合图标自身 824/1024 透明安全区，可见主体与相邻应用图标齐平（实测均 46px）。
        Image {
            anchors.centerIn: parent
            readonly property int slotSize: 56
            width: slotSize
            height: slotSize
            source: "file:///usr/share/goldengate/launchpad.png"
            sourceSize.width: slotSize
            sourceSize.height: slotSize
            fillMode: Image.PreserveAspectFit
            smooth: true
            asynchronous: false
        }

        MouseArea {
            id: launcherMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.openLauncher()
        }
    }

    fullRepresentation: compactRepresentation

    Kicker.RootModel {
        id: appsModel
        flat: true
        sorted: true
        autoPopulate: false
        paginate: false
        showSeparators: false
        showTopLevelItems: false
        showAllApps: true
        showAllAppsCategorized: false
        showRecentApps: false
        showRecentDocs: false
        showRecentFolders: false
        showPowerSession: false
        showFavoritesPlaceholder: false
        showRootSeparator: false
        appletInterface: root
        onCountChanged: root.loadAppsModel()
        Component.onCompleted: {
            autoPopulate = true;
            refresh();
            root.loadAppsModel();
        }
    }

    Kicker.DashboardWindow {
        id: dashboard
        visible: false
        color: "transparent"
        backgroundColor: "#00000000"
        mainItem: launcherView
        onKeyEscapePressed: root.closeLauncher()
        onVisibleChanged: {
            if (visible) {
                root.currentPage = 0;
                if (appGrid) {
                    appGrid.contentX = 0;
                }
                searchField.text = "";
                filteredModel.filterByText("");
                root.loadAppsModel();
                searchField.forceActiveFocus();
            }
        }
    }

    Item {
        id: launcherView
        width: dashboard.width
        height: dashboard.height

        // macOS Launchpad 背景：桌面壁纸透出 + 深色半透明蒙层
        Rectangle {
            anchors.fill: parent
            color: "#66000000"
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: root.closeLauncher()
        }

        // 顶部居中聚焦搜索栏
        Rectangle {
            id: searchBox
            anchors.horizontalCenter: parent.horizontalCenter
            y: 44
            width: 360
            height: 40
            radius: 12
            color: "#30FFFFFF"
            border.width: 1
            border.color: searchField.activeFocus ? "#66FFFFFF" : "#40FFFFFF"

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 12
                spacing: 8

                Canvas {
                    id: searchGlyph
                    Layout.preferredWidth: 16
                    Layout.preferredHeight: 16
                    width: 16
                    height: 16
                    onPaint: {
                        var ctx = getContext("2d");
                        ctx.reset();
                        ctx.strokeStyle = "#E6FFFFFF";
                        ctx.lineWidth = 1.7;
                        ctx.beginPath();
                        ctx.arc(6.6, 6.6, 4.6, 0, Math.PI * 2);
                        ctx.stroke();
                        ctx.beginPath();
                        ctx.moveTo(10.1, 10.1);
                        ctx.lineTo(14.4, 14.4);
                        ctx.stroke();
                    }
                }

                TextInput {
                    id: searchField
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    verticalAlignment: TextInput.AlignVCenter
                    color: "white"
                    selectionColor: "#0A84FF"
                    selectedTextColor: "white"
                    font.pixelSize: 15
                    clip: true
                    onTextChanged: {
                        root.searchText = text;
                        filteredModel.filterByText(text);
                        root.currentPage = 0;
                        appGrid.contentX = 0;
                    }
                    Keys.onEscapePressed: root.closeLauncher()
                    Keys.onReturnPressed: root.closeLauncher()
                    Keys.onEnterPressed: root.closeLauncher()

                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        text: "搜索"
                        color: "#99FFFFFF"
                        font.pixelSize: 15
                        visible: searchField.text.length === 0
                    }
                }
            }
        }

        DelegateModel {
            id: filteredModel
            model: root.appListModel
            delegate: appTile
            filterOnGroup: "filtered"
            groups: [
                DelegateModelGroup {
                    name: "filtered"
                    includeByDefault: true
                }
            ]
            function filterByText(txt) {
                var q = String(txt || "").trim().toLowerCase();
                for (var i = 0; i < items.count; i++) {
                    var it = items.get(i);
                    var nm = String(it.model.display || "").toLowerCase();
                    var ds = String(it.model.description || "").toLowerCase();
                    it.inFiltered = !q || nm.indexOf(q) >= 0 || ds.indexOf(q) >= 0;
                }
                root.pageCount = Math.max(1, Math.ceil(appGrid.count / root.pageSize));
            }
        }

        Component {
            id: appTile
            Item {
                width: appGrid.cellWidth
                height: appGrid.cellHeight

                Kirigami.Icon {
                    id: appIcon
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 6
                    width: 76
                    height: 76
                    source: model.decoration || "application-x-executable"
                    selected: tileMouse.containsMouse
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: appIcon.bottom
                    anchors.topMargin: 6
                    width: parent.width - 12
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    text: model.display || ""
                    color: "white"
                    font.pixelSize: 12
                    style: Text.Outline
                    styleColor: "#66000000"
                }

                MouseArea {
                    id: tileMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.appListModel) {
                            root.appListModel.trigger(index, "", null);
                        } else {
                            appsModel.trigger(index, "", null);
                        }
                        root.closeLauncher();
                    }
                }
            }
        }

        GridView {
            id: appGrid
            x: (parent.width - width) / 2
            y: 116
            width: root.columns * root.cellWidth
            height: root.rows * root.cellHeight
            cellWidth: root.cellWidth
            cellHeight: root.cellHeight
            clip: true
            interactive: false
            pressDelay: 0
            model: filteredModel
            onCountChanged: {
                root.pageCount = Math.max(1, Math.ceil(count / root.pageSize));
                filteredModel.filterByText(root.searchText);
            }
        }

        // 底部页码圆点
        Row {
            id: pageDots
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height - 64
            spacing: 10
            visible: root.pageCount > 1

            Repeater {
                model: root.pageCount
                Rectangle {
                    width: 7
                    height: 7
                    radius: 3.5
                    color: index === root.currentPage ? "#F2FFFFFF" : "#59FFFFFF"
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -6
                        onClicked: root.goPage(index)
                    }
                }
            }
        }

        // 滚轮翻页
        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: function (event) {
                if (event.angleDelta.y < 0) {
                    root.goPage(root.currentPage + 1);
                } else if (event.angleDelta.y > 0) {
                    root.goPage(root.currentPage - 1);
                }
            }
        }

        // 打开时略微放大淡入（贴近 macOS Launchpad 的缩放感）
        opacity: dashboard.visible ? 1 : 0
        scale: dashboard.visible ? 1 : 0.97
        transformOrigin: Item.Center
        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    }
}