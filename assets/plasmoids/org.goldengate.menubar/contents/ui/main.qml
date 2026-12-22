// GoldenGate OS — 顶部菜单栏左侧：访达 · 文件 · 编辑 · 显示 · 前往 · 窗口 · 帮助
// 仅作视觉与信息呈现（macOS 12 Monterey 桌面无窗口聚焦时显示访达菜单）；点击后三项可打开常用位置。
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.plasma5support as Plasma5Support

PlasmoidItem {
    id: root

    preferredRepresentation: compactRepresentation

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

    component MenuLabel: Text {
        property string cmd: ""
        color: "#F5FFFFFF"
        font.family: "Inter"
        font.pixelSize: 13
        font.weight: Font.Medium
        style: Text.Raised
        styleColor: "#29000000"
        Layout.alignment: Qt.AlignVCenter

        MouseArea {
            anchors.fill: parent
            anchors.leftMargin: -5
            anchors.rightMargin: -5
            anchors.topMargin: -5
            anchors.bottomMargin: -5
            cursorShape: cmd !== "" ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: if (cmd !== "") execSource.run(cmd)
        }
    }

    compactRepresentation: Item {
        implicitWidth: 336
        implicitHeight: 26

        RowLayout {
            id: menuRow
            anchors.left: parent.left
            anchors.leftMargin: 2
            anchors.verticalCenter: parent.verticalCenter
            spacing: 18

            MenuLabel {
                text: "访达"
                font.weight: Font.DemiBold
            }
            MenuLabel { text: "文件"; cmd: "dolphin /home/goldengate" }
            MenuLabel { text: "编辑" }
            MenuLabel { text: "显示"; cmd: "dolphin /home/goldengate" }
            MenuLabel { text: "前往"; cmd: "dolphin /home/goldengate" }
            MenuLabel { text: "窗口" }
            MenuLabel { text: "帮助"; cmd: "khelpcenter" }
        }
    }

    fullRepresentation: compactRepresentation
}