import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.services

Item {
    id: root

    required property string time
    required property string date

    implicitHeight: Math.max(mainRow.implicitHeight + 16, 100)

    // Derived Time Strings for Clean Split
    readonly property string timeDigits: root.time.replace(/ AM| PM/i, "").trim()
    readonly property string ampmString: {
        if (root.time.toUpperCase().includes("PM")) return "PM";
        if (root.time.toUpperCase().includes("AM")) return "AM";
        return "";
    }

    // Dynamic M3 Shape State Cycling
    property int shapeIndex: -1
    signal shapeCycleRequested(int nextIndex)

    readonly property var shapeCycleList: [
        MaterialShape.Shape.Cookie4Sided,
        MaterialShape.Shape.Clover4Leaf,
        MaterialShape.Shape.Flower,
        MaterialShape.Shape.VerySunny
    ]

    readonly property int effectiveIndex: {
        if (root.shapeIndex >= 0)
            return root.shapeIndex % shapeCycleList.length;
        if (Battery.isCharging)
            return 3; // Index for VerySunny
        return 0; // Default Cookie4Sided
    }

    readonly property var activeShape: shapeCycleList[effectiveIndex]

    RowLayout {
        id: mainRow
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        spacing: 12

        // =========================================================================
        // 1. Left Hero: Android Analog Clock with Dynamic M3 Shape Morphing
        // =========================================================================
        Item {
            id: clockHero
            implicitWidth: 78
            implicitHeight: 78
            Layout.preferredWidth: 78
            Layout.preferredHeight: 78
            Layout.alignment: Qt.AlignVCenter

            scale: clockMouseArea.pressed ? 0.92 : (clockMouseArea.containsMouse ? 1.04 : 1.0)
            Behavior on scale {
                NumberAnimation { duration: 250; easing.type: Easing.OutBack }
            }

            MaterialShape {
                id: clockDialShape
                anchors.fill: parent
                implicitSize: 78
                shape: root.activeShape
                color: Appearance.colors.colPrimaryContainer

                Behavior on color {
                    ColorAnimation { duration: 250 }
                }
            }

            AndroidClock {
                anchors.fill: parent
                anchors.margins: 4
                backgroundColor: "transparent"
                handColor: Appearance.colors.colPrimary
                minuteHandColor: Appearance.colors.colTertiary
                centerDotColor: Appearance.colors.colPrimary
            }

            // Interactive shape cycle trigger
            MouseArea {
                id: clockMouseArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    const next = (root.effectiveIndex + 1) % root.shapeCycleList.length;
                    root.shapeIndex = next;
                    root.shapeCycleRequested(next);
                }
            }
        }

        // =========================================================================
        // 2. Middle Column: Bold Tabular Time + AM/PM Pill + Date Chip
        // =========================================================================
        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 4

            RowLayout {
                spacing: 6

                StyledText {
                    text: root.timeDigits
                    font.pixelSize: 28
                    font.weight: Font.Black
                    font.features: { "tnum": 1 }
                    color: Appearance.colors.colOnSurface
                }

                // AM/PM Micro-Capsule
                Rectangle {
                    visible: root.ampmString !== ""
                    implicitHeight: 18
                    implicitWidth: ampmLabel.implicitWidth + 8
                    radius: 6
                    color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
                    Layout.alignment: Qt.AlignVCenter

                    StyledText {
                        id: ampmLabel
                        anchors.centerIn: parent
                        text: root.ampmString
                        font.pixelSize: 10
                        font.weight: Font.ExtraBold
                        color: Appearance.colors.colPrimary
                    }
                }
            }

            // Date Capsule Chip
            Rectangle {
                implicitHeight: 28
                implicitWidth: dateRow.implicitWidth + 18
                radius: 14
                color: Appearance.colors.colSurfaceContainerHigh

                Row {
                    id: dateRow
                    anchors.centerIn: parent
                    spacing: 6

                    MaterialSymbol {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "calendar_today"
                        iconSize: 16
                        color: Appearance.colors.colPrimary
                    }

                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.date
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        color: Appearance.colors.colOnSurfaceVariant
                    }
                }
            }
        }

        // =========================================================================
        // 3. Right Column: M3 Bento Stack (Weather & Battery with Dynamic Fill)
        // =========================================================================
        ColumnLayout {
            Layout.alignment: Qt.AlignVCenter
            spacing: 6

            // Weather Capsule (Desktop Split Hero Style)
            Rectangle {
                implicitWidth: 88
                implicitHeight: 32
                radius: 16
                color: Appearance.colors.colPrimaryContainer

                Behavior on color {
                    ColorAnimation { duration: 250 }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 4
                    anchors.rightMargin: 8
                    spacing: 6

                    // Mini Elevated M3 Badge
                    Rectangle {
                        Layout.preferredWidth: 24
                        Layout.preferredHeight: 24
                        radius: 12
                        color: Appearance.colors.colPrimary

                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: {
                                if (Weather.data && Weather.data.wCode)
                                    return Icons.getWeatherIcon(Weather.data.wCode) ?? "wb_sunny";
                                return "wb_sunny";
                            }
                            iconSize: 14
                            fill: 1
                            color: Appearance.colors.colOnPrimary
                        }
                    }

                    StyledText {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        text: {
                            if (Weather.data && Weather.data.temp && Weather.data.temp !== "--°")
                                return Weather.data.temp;
                            return "--°";
                        }
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        color: Appearance.colors.colOnPrimaryContainer
                        horizontalAlignment: Text.AlignHCenter
                    }
                }
            }

            // Battery Capsule (Duo-Pill Style matching Weather)
            Rectangle {
                implicitWidth: 88
                implicitHeight: 32
                radius: 16
                color: (Battery.percentage < 0.2 && !Battery.isPluggedIn)
                    ? Appearance.colors.colErrorContainer
                    : Appearance.colors.colTertiaryContainer

                Behavior on color {
                    ColorAnimation { duration: 250 }
                }

                // Foreground Content
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 4
                    anchors.rightMargin: 8
                    spacing: 6

                    // Mini Elevated M3 Badge
                    Rectangle {
                        Layout.preferredWidth: 24
                        Layout.preferredHeight: 24
                        radius: 12
                        color: (Battery.percentage < 0.2 && !Battery.isPluggedIn)
                            ? Appearance.colors.colError
                            : Appearance.colors.colTertiary

                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: {
                                if (Battery.isPluggedIn) return "bolt";
                                let pct = Math.round(Battery.percentage * 100);
                                return Icons.getBatteryIcon(pct);
                            }
                            iconSize: 14
                            fill: 1
                            color: (Battery.percentage < 0.2 && !Battery.isPluggedIn)
                                ? Appearance.colors.colOnError
                                : Appearance.colors.colOnTertiary
                        }
                    }

                    StyledText {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        text: Math.round(Battery.percentage * 100) + "%"
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        color: (Battery.percentage < 0.2 && !Battery.isPluggedIn)
                            ? Appearance.colors.colOnErrorContainer
                            : Appearance.colors.colOnTertiaryContainer
                        horizontalAlignment: Text.AlignHCenter
                    }
                }
            }
        }
    }
}
