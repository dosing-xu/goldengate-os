// GoldenGate OS — macOS 12 Monterey 风格状态栏（菜单栏右侧）
// 无线局域网 / 电池（仅笔记本显示） / 聚焦搜索 / 控制中心 / 中文日期时间
// 点击放大镜打开 KRunner（聚焦搜索）；点击控制中心图标弹出液态玻璃快捷面板。
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as Plasma5Support

PlasmoidItem {
    id: root

    preferredRepresentation: compactRepresentation

    property bool wifiOn: true
    property bool btOn: true
    property bool hasBattery: false
    property string timeText: ""
    property string dateText: ""

    function refreshClock() {
        var d = new Date();
        var wd = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"][d.getDay()];
        var hh = ("0" + d.getHours()).slice(-2);
        var mm = ("0" + d.getMinutes()).slice(-2);
        dateText = (d.getMonth() + 1) + "月" + d.getDate() + "日 " + wd;
        timeText = dateText + " " + hh + ":" + mm;
    }
    Component.onCompleted: {
        refreshClock();
        probeSource.run("sh -c 'ls -d /sys/class/power_supply/BAT* 2>/dev/null | head -1'");
    }
    Timer {
        interval: 5000
        running: true
        repeat: true
        onTriggered: root.refreshClock()
    }

    Plasma5Support.DataSource {
        id: probeSource
        engine: "executable"
        connectedSources: []
        onNewData: function (sourceName, data) {
            var out = String(data["Stdout"] || data["stdout"] || "").trim();
            if (sourceName.indexOf("power_supply") >= 0) {
                root.hasBattery = out.length > 0;
            }
            probeSource.disconnectSource(sourceName);
        }
        function run(cmd) {
            connectSource(cmd);
        }
    }

    Plasma5Support.DataSource {
        id: execSource
        engine: "executable"
        connectedSources: []
        onNewData: function (sourceName, data) {
            execSource.disconnectSource(sourceName);
        }
        function run(cmd) {
            connectSource(cmd);
        }
    }

    // ------------------------------------------------------------------ 顶栏内容
    compactRepresentation: Item {
        id: compact
        implicitWidth: 286
        implicitHeight: 26
        readonly property int barHeight: 26

        RowLayout {
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 14

            // 无线局域网
            Canvas {
                id: wifiIcon
                width: 16
                height: 16
                Layout.preferredWidth: 16
                Layout.preferredHeight: 16
                Layout.alignment: Qt.AlignVCenter
                onPaint: {
                    var ctx = getContext("2d");
                    ctx.reset();
                    ctx.strokeStyle = "rgba(255,255,255,0.95)";
                    ctx.fillStyle = "rgba(255,255,255,0.95)";
                    ctx.lineWidth = 1.75;
                    ctx.lineCap = "round";
                    var radii = [3.2, 6.6, 10.0];
                    for (var i = 0; i < radii.length; i++) {
                        ctx.beginPath();
                        ctx.arc(8, 13.2, radii[i], Math.PI * 1.25, Math.PI * 1.75, false);
                        ctx.stroke();
                    }
                    ctx.beginPath();
                    ctx.arc(8, 13.2, 1.35, 0, Math.PI * 2);
                    ctx.fill();
                }
            }

            // 电池（仅在检测到 BAT* 时显示，桌面主机保持 macOS 菜单栏的无电池简洁布局）
            Canvas {
                id: batteryIcon
                visible: root.hasBattery
                width: 27
                height: 16
                Layout.preferredWidth: visible ? 27 : 0
                Layout.preferredHeight: 16
                Layout.alignment: Qt.AlignVCenter
                onPaint: {
                    var ctx = getContext("2d");
                    ctx.reset();
                    var r = 3.6;
                    // 外框（圆角矩形）
                    ctx.strokeStyle = "rgba(255,255,255,0.88)";
                    ctx.lineWidth = 1.35;
                    ctx.beginPath();
                    ctx.moveTo(1.6 + r, 1.6);
                    ctx.lineTo(22.6 - r, 1.6);
                    ctx.quadraticCurveTo(22.6, 1.6, 22.6, 1.6 + r);
                    ctx.lineTo(22.6, 14.4 - r);
                    ctx.quadraticCurveTo(22.6, 14.4, 22.6 - r, 14.4);
                    ctx.lineTo(1.6 + r, 14.4);
                    ctx.quadraticCurveTo(1.6, 14.4, 1.6, 14.4 - r);
                    ctx.lineTo(1.6, 1.6 + r);
                    ctx.quadraticCurveTo(1.6, 1.6, 1.6 + r, 1.6);
                    ctx.closePath();
                    ctx.stroke();
                    // 正极
                    ctx.fillStyle = "rgba(255,255,255,0.75)";
                    ctx.beginPath();
                    ctx.arc(24.5, 8, 1.25, 0, Math.PI * 2);
                    ctx.fill();
                    // 电量
                    ctx.fillStyle = "rgba(255,255,255,0.95)";
                    var bx = 3.4, by = 3.4, bh = 9.2, bw = 14.5;
                    ctx.beginPath();
                    ctx.moveTo(bx + 1.8, by);
                    ctx.lineTo(bx + bw - 1.8, by);
                    ctx.quadraticCurveTo(bx + bw, by, bx + bw, by + 1.8);
                    ctx.lineTo(bx + bw, by + bh - 1.8);
                    ctx.quadraticCurveTo(bx + bw, by + bh, bx + bw - 1.8, by + bh);
                    ctx.lineTo(bx + 1.8, by + bh);
                    ctx.quadraticCurveTo(bx, by + bh, bx, by + bh - 1.8);
                    ctx.lineTo(bx, by + 1.8);
                    ctx.quadraticCurveTo(bx, by, bx + 1.8, by);
                    ctx.closePath();
                    ctx.fill();
                }
            }

            // 聚焦搜索
            Item {
                id: spotlight
                Layout.preferredWidth: 17
                Layout.preferredHeight: 17
                Layout.alignment: Qt.AlignVCenter
                Canvas {
                    anchors.fill: parent
                    onPaint: {
                        var ctx = getContext("2d");
                        ctx.reset();
                        ctx.strokeStyle = "rgba(255,255,255,0.95)";
                        ctx.lineWidth = 1.75;
                        ctx.lineCap = "round";
                        ctx.beginPath();
                        ctx.arc(7.2, 7.2, 5.0, 0, Math.PI * 2);
                        ctx.stroke();
                        ctx.beginPath();
                        ctx.moveTo(11.0, 11.0);
                        ctx.lineTo(15.2, 15.2);
                        ctx.stroke();
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -4
                    cursorShape: Qt.PointingHandCursor
                    onClicked: execSource.run("qdbus6 org.kde.krunner /App display")
                }
            }

            // 控制中心（上下两个拨杆）
            Item {
                id: controlCenterBtn
                Layout.preferredWidth: 19
                Layout.preferredHeight: 18
                Layout.alignment: Qt.AlignVCenter
                Canvas {
                    anchors.fill: parent
                    onPaint: {
                        var ctx = getContext("2d");
                        ctx.reset();
                        ctx.lineCap = "round";
                        ctx.strokeStyle = "rgba(255,255,255,0.55)";
                        ctx.lineWidth = 5.2;
                        // 上拨杆轨道：滑块在右
                        ctx.beginPath();
                        ctx.moveTo(4.2, 4.6);
                        ctx.lineTo(14.8, 4.6);
                        ctx.stroke();
                        // 下拨杆轨道：滑块在左
                        ctx.beginPath();
                        ctx.moveTo(4.2, 13.0);
                        ctx.lineTo(14.8, 13.0);
                        ctx.stroke();
                        // 滑块
                        ctx.fillStyle = "rgba(255,255,255,0.98)";
                        ctx.beginPath();
                        ctx.arc(14.6, 4.6, 2.25, 0, Math.PI * 2);
                        ctx.fill();
                        ctx.beginPath();
                        ctx.arc(4.4, 13.0, 2.25, 0, Math.PI * 2);
                        ctx.fill();
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -3
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.expanded = !root.expanded
                }
            }

            // 日期时间
            Text {
                id: clockText
                Layout.alignment: Qt.AlignVCenter
                text: root.timeText
                color: "#F5FFFFFF"
                font.family: "Inter"
                font.pixelSize: 13
                font.weight: Font.Medium
                style: Text.Raised
                styleColor: "#2E000000"
            }
        }
    }

    // ------------------------------------------------------------------ 控制中心
    fullRepresentation: Item {
        implicitWidth: 304
        implicitHeight: 236
        Layout.preferredWidth: 304
        Layout.preferredHeight: 236

        component CCTile: Rectangle {
            id: tile
            property string title: ""
            property string subtitle: ""
            property string iconKind: ""
            property bool active: false
            property bool tinted: false
            signal clicked()

            Layout.fillWidth: true
            Layout.preferredHeight: 82
            radius: 18
            color: tinted ? (active ? "#0A84FF" : "#24FFFFFF") : "#1AFFFFFF"
            border.width: 1
            border.color: "#1AFFFFFF"

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 2

                RowLayout {
                    Layout.fillWidth: true
                    Canvas {
                        width: 18
                        height: 18
                        Layout.preferredWidth: 18
                        Layout.preferredHeight: 18
                        onPaint: {
                            var ctx = getContext("2d");
                            ctx.reset();
                            ctx.strokeStyle = "#FFFFFF";
                            ctx.fillStyle = "#FFFFFF";
                            ctx.lineWidth = 1.6;
                            ctx.lineCap = "round";
                            if (tile.iconKind === "wifi") {
                                for (var i = 0; i < 3; i++) {
                                    ctx.beginPath();
                                    ctx.arc(9, 14, 2.6 + i * 3.2, Math.PI * 1.25, Math.PI * 1.75, false);
                                    ctx.stroke();
                                }
                                ctx.beginPath();
                                ctx.arc(9, 14.4, 1.2, 0, Math.PI * 2);
                                ctx.fill();
                            } else if (tile.iconKind === "bt") {
                                ctx.beginPath();
                                ctx.moveTo(7, 3.5); ctx.lineTo(12, 7.5); ctx.lineTo(6, 12.5); ctx.lineTo(6, 5.5); ctx.lineTo(12, 10.5); ctx.lineTo(7, 14.5);
                                ctx.stroke();
                            } else if (tile.iconKind === "appearance") {
                                ctx.beginPath();
                                ctx.arc(9, 9, 6.5, 0, Math.PI * 2);
                                ctx.stroke();
                                ctx.beginPath();
                                ctx.arc(9, 9, 6.5, Math.PI * 1.5, Math.PI * 0.5, false);
                                ctx.closePath();
                                ctx.fill();
                            } else {
                                // 相机 / 截屏
                                ctx.strokeRect(2, 5.5, 14, 10);
                                ctx.beginPath();
                                ctx.arc(9, 10.5, 3, 0, Math.PI * 2);
                                ctx.stroke();
                                ctx.beginPath();
                                ctx.moveTo(6, 5.5); ctx.lineTo(7.3, 3); ctx.lineTo(10.7, 3); ctx.lineTo(12, 5.5);
                                ctx.stroke();
                            }
                        }
                    }
                    Item { Layout.fillWidth: true }
                }
                Item { Layout.fillHeight: true }
                Text {
                    text: tile.title
                    color: "#FFFFFF"
                    font.family: "Inter"
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }
                Text {
                    text: tile.subtitle
                    color: "#B8FFFFFF"
                    font.family: "Inter"
                    font.pixelSize: 10
                }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: tile.clicked()
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: 24
            color: "#DB1C1C1E"
            border.width: 1
            border.color: "#24FFFFFF"

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: "控制中心"
                        color: "#FFFFFF"
                        font.family: "Inter"
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: "GoldenGate"
                        color: "#73FFFFFF"
                        font.family: "Inter"
                        font.pixelSize: 10
                    }
                }

                GridLayout {
                    Layout.fillWidth: true
                    columns: 2
                    columnSpacing: 10
                    rowSpacing: 10

                    CCTile {
                        title: "无线局域网"
                        subtitle: root.wifiOn ? "已开启" : "已关闭"
                        iconKind: "wifi"
                        tinted: true
                        active: root.wifiOn
                        onClicked: {
                            root.wifiOn = !root.wifiOn;
                            execSource.run(root.wifiOn ? "nmcli radio wifi on" : "nmcli radio wifi off");
                        }
                    }
                    CCTile {
                        title: "蓝牙"
                        subtitle: root.btOn ? "已开启" : "已关闭"
                        iconKind: "bt"
                        tinted: true
                        active: root.btOn
                        onClicked: {
                            root.btOn = !root.btOn;
                            execSource.run(root.btOn ? "bluetoothctl power on" : "bluetoothctl power off");
                        }
                    }
                    CCTile {
                        title: "切换外观"
                        subtitle: "浅色 / 深色液态玻璃"
                        iconKind: "appearance"
                        onClicked: execSource.run("goldengate-appearance toggle")
                    }
                    CCTile {
                        title: "截屏"
                        subtitle: "区域截图并保存"
                        iconKind: "camera"
                        onClicked: {
                            root.expanded = false;
                            execSource.run("spectacle -r");
                        }
                    }
                }
            }
        }
    }
}