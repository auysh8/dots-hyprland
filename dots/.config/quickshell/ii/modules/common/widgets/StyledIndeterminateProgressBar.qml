import qs.modules.common
import qs.modules.common.functions
import QtQuick
import QtQuick.Templates as T

T.ProgressBar {
    id: root
    indeterminate: true
    implicitWidth: 200
    implicitHeight: 4

    background: Rectangle {
        implicitWidth: 200
        implicitHeight: 4
        radius: height / 2
        color: ColorUtils.applyAlpha(Appearance.colors.colPrimary, 0.25)
    }

    contentItem: Item {
        implicitHeight: 4
        clip: true

        Rectangle {
            id: bar
            height: parent.height
            radius: height / 2
            color: Appearance.colors.colPrimary
            width: parent.width * 0.35
            x: -width

            SequentialAnimation on x {
                running: root.visible && root.indeterminate && bar.parent.width > 0
                loops: Animation.Infinite
                NumberAnimation {
                    from: -bar.width
                    to: bar.parent.width
                    duration: 1200
                    easing.type: Easing.InOutQuad
                }
            }
        }
    }
}
