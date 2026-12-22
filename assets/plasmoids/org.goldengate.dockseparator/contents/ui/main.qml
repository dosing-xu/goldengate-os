// GoldenGate OS — Dock 分隔线（应用区 | 废纸篓），对齐 macOS 12 Monterey Dock
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid

PlasmoidItem {
    id: root

    preferredRepresentation: compactRepresentation

    compactRepresentation: Item {
        implicitWidth: 13
        implicitHeight: 56
        Layout.minimumWidth: 13
        Layout.preferredWidth: 13
        Layout.fillHeight: true

        Rectangle {
            anchors.centerIn: parent
            width: 1
            height: 44
            radius: 0.5
            color: "#4DFFFFFF"
        }
    }

    fullRepresentation: compactRepresentation
}
