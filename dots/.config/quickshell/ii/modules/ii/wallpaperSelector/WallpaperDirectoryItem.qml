import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects

MouseArea {
    id: root
    required property var fileModelData
    property bool isDirectory: fileModelData.fileIsDir
    property bool isVideo: Wallpapers.isVideoPath(fileModelData.filePath)
    property string videoThumbnailPath: root.isVideo ? Wallpapers.videoThumbnailPath(fileModelData.filePath) : ""
    property bool useThumbnail: Images.isValidImageByName(fileModelData.fileName) || root.isVideo

    property alias colBackground: background.color
    property alias colText: wallpaperItemName.color
    property alias radius: background.radius
    property alias margins: background.anchors.margins
    property alias padding: wallpaperItemColumnLayout.anchors.margins
    margins: Appearance.sizes.wallpaperSelectorItemMargins
    padding: Appearance.sizes.wallpaperSelectorItemPadding

    signal activated()

    hoverEnabled: true
    onClicked: root.activated()

    Rectangle {
        id: background
        anchors.fill: parent
        radius: Appearance.rounding.normal
        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }

        ColumnLayout {
            id: wallpaperItemColumnLayout
            anchors.fill: parent
            spacing: 4

            Item {
                id: wallpaperItemImageContainer
                Layout.fillHeight: true
                Layout.fillWidth: true

                Loader {
                    id: thumbnailShadowLoader
                    active: thumbnailImageLoader.active && thumbnailImageLoader.item.status === Image.Ready
                    anchors.fill: thumbnailImageLoader
                    sourceComponent: StyledRectangularShadow {
                        target: thumbnailImageLoader
                        anchors.fill: undefined
                        radius: Appearance.rounding.small
                    }
                }

                Loader {
                    id: thumbnailImageLoader
                    anchors.fill: parent
                    active: root.useThumbnail && !root.isVideo
                    sourceComponent: ThumbnailImage {
                        id: thumbnailImage
                        generateThumbnail: false
                        sourcePath: fileModelData.filePath

                        cache: false
                        fillMode: Image.PreserveAspectCrop
                        clip: true

                        Connections {
                            target: Wallpapers
                            function onThumbnailGenerated(directory) {
                                if (thumbnailImage.status !== Image.Error) return;
                                if (FileUtils.parentDirectory(thumbnailImage.sourcePath) !== FileUtils.trimFileProtocol(directory)) return;
                                thumbnailImage.source = "";
                                thumbnailImage.source = thumbnailImage.thumbnailPath;
                            }
                            function onThumbnailGeneratedFile(filePath) {
                                if (thumbnailImage.status !== Image.Error) return;
                                if (Qt.resolvedUrl(thumbnailImage.sourcePath) !== Qt.resolvedUrl(filePath)) return;
                                thumbnailImage.source = "";
                                thumbnailImage.source = thumbnailImage.thumbnailPath;
                            }
                        }

                        layer.enabled: true
                        layer.effect: OpacityMask {
                            maskSource: Rectangle {
                                width: wallpaperItemImageContainer.width
                                height: wallpaperItemImageContainer.height
                                radius: Appearance.rounding.small
                            }
                        }
                    }
                }

                StyledImage {
                    id: videoThumbnailImage
                    anchors.fill: parent
                    visible: root.isVideo && status === Image.Ready
                    source: root.videoThumbnailPath
                    fillMode: Image.PreserveAspectCrop
                    clip: true
                    cache: false
                    layer.enabled: true
                    layer.effect: OpacityMask {
                        maskSource: Rectangle {
                            width: wallpaperItemImageContainer.width
                            height: wallpaperItemImageContainer.height
                            radius: Appearance.rounding.small
                        }
                    }

                    Connections {
                        target: Wallpapers
                        function onVideoThumbnailsGenerated(directory) {
                            if (FileUtils.parentDirectory(root.fileModelData.filePath) !== FileUtils.trimFileProtocol(directory)) return;
                            videoThumbnailImage.source = "";
                            videoThumbnailImage.source = root.videoThumbnailPath;
                        }
                    }
                }

                MaterialSymbol {
                    anchors.centerIn: parent
                    visible: root.isVideo && videoThumbnailImage.status !== Image.Ready
                    text: "movie"
                    iconSize: 32
                    color: Appearance.colors.colOnLayer1
                }

                Rectangle {
                    id: videoPlayBadge
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: 8
                    visible: root.isVideo && videoThumbnailImage.status === Image.Ready
                    width: 32
                    height: 32
                    radius: width / 2
                    color: Qt.rgba(0, 0, 0, 0.55)

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "play_arrow"
                        fill: 1
                        iconSize: 20
                        color: "white"
                    }
                }

                Loader {
                    id: iconLoader
                    active: !root.useThumbnail
                    anchors.fill: parent
                    sourceComponent: DirectoryIcon {
                        fileModelData: root.fileModelData
                    }
                }
            }

            StyledText {
                id: wallpaperItemName
                Layout.fillWidth: true
                Layout.leftMargin: 10
                Layout.rightMargin: 10

                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.smaller
                Behavior on color {
                    animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                }
                text: fileModelData.fileName
            }
        }
    }
}
