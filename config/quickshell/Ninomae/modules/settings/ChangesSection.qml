import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

/** Every change, by the part it's about (Settings → About, All changes). */
ContentSection {
    id: root
    required property var updates // UpdatesSection
    title: Translation.tr("All changes")
    GridLayout {
        Layout.fillWidth: true
        columns: width >= 1000 ? 3 : width >= 640 ? 2 : 1
        columnSpacing: 2
        rowSpacing: 2
        uniformCellWidths: true
        Repeater {
            model: root.updates.changes
            SettingsCard {
                id: change
                required property var modelData
                Layout.fillHeight: true // As tall as the others on its line
                implicitWidth: 0
                padding: 12
                atTop: true
                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 12
                    Rectangle {
                        Layout.alignment: Qt.AlignTop
                        implicitWidth: 36
                        implicitHeight: 36
                        radius: 18
                        color: Qt.alpha(Appearance.colors.colPrimary, 0.16)
                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: root.updates.iconFor(change.modelData.name)
                            iconSize: 19
                            color: Appearance.colors.colPrimary
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignTop
                        spacing: 3
                        StyledText {
                            Layout.fillWidth: true
                            text: change.modelData.name
                            elide: Text.ElideRight
                            font.pixelSize: Appearance.font.pixelSize.small
                            font.weight: Font.DemiBold
                            color: Appearance.colors.colOnLayer1
                        }
                        Repeater {
                            model: change.modelData.texts
                            StyledText {
                                required property string modelData
                                Layout.fillWidth: true
                                text: modelData
                                wrapMode: Text.Wrap
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                color: Appearance.colors.colSubtextGlass
                            }
                        }
                    }
                }
            }
        }
    }
}
