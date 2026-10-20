import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets

Item {
    id: root
    required property real value
    required property string icon
    required property string name
    property bool rotateIcon: false
    property bool scaleIcon: false
    property alias from: valueProgressBar.from
    property alias to: valueProgressBar.to

    property real valueIndicatorVerticalPadding: 9
    property real valueIndicatorLeftPadding: 10
    property real valueIndicatorRightPadding: 20

    implicitWidth: Appearance.sizes.osdWidth + 2 * Appearance.sizes.elevationMargin
    implicitHeight: valueIndicator.implicitHeight + 2 * Appearance.sizes.elevationMargin

    property real lastValue: root.value
    property double lastTimestamp: 0

    onValueChanged: {
        var delta = root.value - lastValue;
        lastValue = root.value;
        if (Math.abs(delta) < 0.001) return;

        var now = Date.now();
        var rawDt = now - lastTimestamp;
        var dt = (lastTimestamp === 0 || rawDt > 400) ? 50 : Math.max(16, rawDt);
        lastTimestamp = now;

        var velocity = delta / (dt / 1000.0);
        var absVel = Math.abs(velocity);
        var stretch = Math.min(0.14, Math.max(0.04, absVel * 0.07));
        var dir = delta >= 0 ? 1 : -1;

        squishContainer.squishScaleX = 1.0 + stretch;
        squishContainer.squishScaleY = 1.0 - stretch * 0.45;
        squishContainer.squishShiftX = dir * Math.min(7.0, stretch * 35.0);

        squishResetTimer.restart();
    }

    onVisibleChanged: {
        if (!visible) {
            squishResetTimer.stop();
            squishContainer.squishScaleX = 1.0;
            squishContainer.squishScaleY = 1.0;
            squishContainer.squishShiftX = 0.0;
            lastTimestamp = 0;
        }
    }

    Timer {
        id: squishResetTimer
        interval: 65
        repeat: false
        onTriggered: {
            squishContainer.squishScaleX = 1.0;
            squishContainer.squishScaleY = 1.0;
            squishContainer.squishShiftX = 0.0;
        }
    }

    Item {
        id: squishContainer
        anchors.fill: parent

        property real squishScaleX: 1.0
        property real squishScaleY: 1.0
        property real squishShiftX: 0.0

        Behavior on squishScaleX {
            NumberAnimation {
                duration: 280
                easing.type: Easing.OutBack
                easing.overshoot: 1.45
            }
        }
        Behavior on squishScaleY {
            NumberAnimation {
                duration: 280
                easing.type: Easing.OutBack
                easing.overshoot: 1.45
            }
        }
        Behavior on squishShiftX {
            NumberAnimation {
                duration: 300
                easing.type: Easing.OutBack
                easing.overshoot: 1.3
            }
        }

        transform: [
            Scale {
                origin.x: squishContainer.width / 2
                origin.y: squishContainer.height / 2
                xScale: squishContainer.squishScaleX
                yScale: squishContainer.squishScaleY
            },
            Translate {
                x: squishContainer.squishShiftX
            }
        ]

        StyledRectangularShadow {
            target: valueIndicator
        }
        Rectangle {
            id: valueIndicator
            anchors {
                fill: parent
                margins: Appearance.sizes.elevationMargin
            }
            radius: Appearance.rounding.full
            color: Appearance.colors.colLayer0

            implicitWidth: valueRow.implicitWidth
            implicitHeight: valueRow.implicitHeight

        RowLayout {
            id: valueRow
            Layout.margins: 10
            anchors.fill: parent
            spacing: 10

            Item {
                implicitWidth: 30
                implicitHeight: 30
                Layout.alignment: Qt.AlignVCenter
                Layout.leftMargin: valueIndicatorLeftPadding
                Layout.topMargin: valueIndicatorVerticalPadding
                Layout.bottomMargin: valueIndicatorVerticalPadding

                MaterialSymbol {
                    anchors {
                        centerIn: parent
                        alignWhenCentered: !root.rotateIcon
                    }
                    color: Appearance.colors.colOnLayer0
                    renderType: Text.QtRendering

                    text: root.icon
                    iconSize: 20 + 10 * (root.scaleIcon ? value : 1)
                    rotation: 180 * (root.rotateIcon ? value : 0)

                    // snappy m3 spring curves for tactile feedback
                    Behavior on iconSize {
                        NumberAnimation { duration: 320; easing.type: Easing.OutBack; easing.overshoot: 1.15 }
                    }
                    Behavior on rotation {
                        NumberAnimation { duration: 380; easing.type: Easing.OutBack; easing.overshoot: 1.2 }
                    }
                }
            }
            ColumnLayout {
                Layout.alignment: Qt.AlignVCenter
                Layout.rightMargin: valueIndicatorRightPadding
                spacing: 5

                RowLayout {
                    Layout.leftMargin: valueProgressBar.height / 2
                    Layout.rightMargin: valueProgressBar.height / 2

                    StyledText {
                        color: Appearance.colors.colOnLayer0
                        font.pixelSize: Appearance.font.pixelSize.small
                        Layout.fillWidth: true
                        text: root.name
                    }

                    StyledText {
                        color: Appearance.colors.colOnLayer0
                        font.pixelSize: Appearance.font.pixelSize.small
                        Layout.fillWidth: false
                        text: Math.round(root.value * 100)
                    }
                }

                StyledProgressBar {
                    id: valueProgressBar
                    Layout.fillWidth: true
                    value: root.value
                }
            }
        }
    }
}
}
