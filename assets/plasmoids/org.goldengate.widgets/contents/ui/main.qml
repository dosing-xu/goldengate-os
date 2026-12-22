// GoldenGate OS — macOS 12 Monterey 风格桌面小组件（日历 + 天气 + 照片卡片）
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore

PlasmoidItem {
    id: root

    preferredRepresentation: fullRepresentation
    Component.onCompleted: {
        Plasmoid.backgroundHints = PlasmaCore.Types.NoBackground
        rebuildCalendar()
    }

    property date now: new Date()
    property var cells: []

    function rebuildCalendar() {
        var d = new Date();
        var year = d.getFullYear();
        var month = d.getMonth();
        var today = d.getDate();
        var firstDow = new Date(year, month, 1).getDay();       // 0 = 周日
        var daysInMonth = new Date(year, month + 1, 0).getDate();
        var prevDays = new Date(year, month, 0).getDate();
        var out = [];
        for (var i = 0; i < 42; i++) {
            var dayNum, inMonth;
            if (i < firstDow) {
                dayNum = prevDays - firstDow + 1 + i;
                inMonth = false;
            } else if (i >= firstDow + daysInMonth) {
                dayNum = i - firstDow - daysInMonth + 1;
                inMonth = false;
            } else {
                dayNum = i - firstDow + 1;
                inMonth = true;
            }
            out.push({
                day: dayNum,
                inMonth: inMonth,
                isToday: inMonth && dayNum === today
            });
        }
        cells = out;
        now = d;
    }

    Timer {
        interval: 30000
        running: true
        repeat: true
        onTriggered: root.rebuildCalendar()
    }

    fullRepresentation: Item {
        id: cluster
        implicitWidth: 324
        implicitHeight: 330
        Layout.preferredWidth: 324
        Layout.preferredHeight: 330

        // ---------------- 日历小组件 ----------------
        Rectangle {
            x: 0; y: 3; width: 156; height: 156; radius: 24
            color: "#29000000"
        }
        Rectangle {
            id: calCard
            x: 0; y: 0; width: 156; height: 156; radius: 24
            color: "#DBFCFCFD"
            border.width: 1
            border.color: "#99FFFFFF"

            Column {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                anchors.topMargin: 11
                anchors.bottomMargin: 8
                spacing: 0

                RowLayout {
                    width: parent.width
                    Text {
                        text: (root.now.getMonth() + 1) + "月"
                        color: "#FF3B30"
                        font.family: "Inter"
                        font.pixelSize: 11
                        font.weight: Font.Bold
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: String(root.now.getFullYear())
                        color: "#6B000000"
                        font.family: "Inter"
                        font.pixelSize: 10
                        font.weight: Font.Medium
                    }
                }
                Item { height: 5 }
                Row {
                    width: parent.width
                    Repeater {
                        model: ["日", "一", "二", "三", "四", "五", "六"]
                        Text {
                            width: parent.width / 7
                            horizontalAlignment: Text.AlignHCenter
                            text: modelData
                            color: "#73000000"
                            font.family: "Inter"
                            font.pixelSize: 9
                            font.weight: Font.DemiBold
                        }
                    }
                }
                Item { height: 3 }
                Grid {
                    id: dayGrid
                    width: parent.width
                    columns: 7
                    rowSpacing: 1
                    columnSpacing: 0
                    Repeater {
                        model: root.cells
                        Item {
                            width: dayGrid.width / 7
                            height: 15.4
                            Rectangle {
                                visible: modelData.isToday
                                anchors.centerIn: parent
                                width: 15; height: 15; radius: 7.5
                                color: "#FF3B30"
                            }
                            Text {
                                anchors.centerIn: parent
                                text: modelData.day
                                color: modelData.isToday ? "#FFFFFF"
                                     : (modelData.inMonth ? "#1C1C1E" : "#42000000")
                                font.family: "Inter"
                                font.pixelSize: 10
                                font.weight: modelData.isToday ? Font.Bold : Font.Medium
                            }
                        }
                    }
                }
            }
        }

        // ---------------- 天气小组件 ----------------
        Rectangle {
            x: 168; y: 3; width: 156; height: 156; radius: 24
            color: "#29000000"
        }
        Rectangle {
            x: 168; y: 0; width: 156; height: 156; radius: 24
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#2E6BE0" }
                GradientStop { position: 1.0; color: "#6AA9F6" }
            }
            border.width: 1
            border.color: "#59FFFFFF"

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 13
                spacing: 0

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: "宁波"
                        color: "#FFFFFF"
                        font.family: "Inter"
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                    }
                    Item { Layout.fillWidth: true }
                    Canvas {
                        width: 26
                        height: 20
                        Layout.preferredWidth: 26
                        Layout.preferredHeight: 20
                        onPaint: {
                            var ctx = getContext("2d");
                            ctx.reset();
                            // 太阳
                            ctx.fillStyle = "rgba(255,255,255,0.95)";
                            ctx.beginPath();
                            ctx.arc(17.5, 8.2, 4.4, 0, Math.PI * 2);
                            ctx.fill();
                            // 云
                            ctx.fillStyle = "rgba(255,255,255,0.96)";
                            ctx.beginPath();
                            ctx.arc(7.5, 12.8, 4.2, 0, Math.PI * 2);
                            ctx.arc(12.0, 10.6, 5.2, 0, Math.PI * 2);
                            ctx.arc(17.0, 12.8, 4.0, 0, Math.PI * 2);
                            ctx.fill();
                            ctx.beginPath();
                            ctx.rect(7.5, 12.8, 9.8, 4.2);
                            ctx.fill();
                        }
                    }
                }
                Item { height: 2 }
                Text {
                    text: "12°"
                    color: "#FFFFFF"
                    font.family: "Inter"
                    font.pixelSize: 46
                    font.weight: Font.Light
                    style: Text.Raised
                    styleColor: "#1A000000"
                }
                Item { Layout.fillHeight: true }
                Text {
                    text: "局部多云"
                    color: "#FFFFFF"
                    font.family: "Inter"
                    font.pixelSize: 12
                    font.weight: Font.Medium
                }
                Item { height: 2 }
                Text {
                    text: "最高 15°   最低 8°"
                    color: "#D1FFFFFF"
                    font.family: "Inter"
                    font.pixelSize: 10
                    font.weight: Font.Medium
                }
            }
        }

        // ---------------- 照片小组件 ----------------
        Rectangle {
            x: 0; y: 171; width: 324; height: 162; radius: 24
            color: "#2E000000"
        }
        Image {
            x: 0; y: 168; width: 324; height: 162
            source: "file:///usr/share/wallpapers/GoldenGate/widget-flowers.png"
            fillMode: Image.PreserveAspectCrop
            smooth: true
            mipmap: true
        }
    }
}