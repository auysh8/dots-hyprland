import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions as CF

ContentPage {
    id: root
    forceWidth: true

    property string currentProfile: Config.options.appearance.animationProfile

    FileView {
        id: activeAnimationFile
        path: CF.FileUtils.trimFileProtocol(`${Directories.config}/hypr/hyprland/animations/active`)
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            const txt = activeAnimationFile.text();
            const fileVal = txt ? txt.trim() : "";
            if (fileVal && fileVal.length > 0 && fileVal !== root.currentProfile) {
                root.currentProfile = fileVal;
                Config.options.appearance.animationProfile = fileVal;
            }
        }
    }

    readonly property var profileDetails: ({
        "expressive": {
            "name": Translation.tr("Expressive"),
            "tag": Translation.tr("Material 3 Default"),
            "desc": Translation.tr("Natural physics-based motion with lively spatial overshoot and swift settled entry curves. Best balanced experience for modern desktops."),
            "bezier": "expressiveDefaultSpatial (0.38, 1.21, 0.22, 1.00)",
            "speed": "Windows: 2.2 | Workspaces: 3.5 | Popups: 2.0"
        },
        "snappy": {
            "name": Translation.tr("Snappy"),
            "tag": Translation.tr("High Productivity"),
            "desc": Translation.tr("Ultra-fast acceleration with sharp deceleration for maximum responsiveness. Eliminates perceived latency for keyboard-driven workflows."),
            "bezier": "snappyDecel (0.16, 1.00, 0.30, 1.00) / snappyAccel",
            "speed": "Windows: 1.8 | Workspaces: 3.5 | Popups: 1.6"
        },
        "smooth": {
            "name": Translation.tr("Smooth"),
            "tag": Translation.tr("Flowing & Relaxed"),
            "desc": Translation.tr("Gentle ease-in-out flowing motion with soft, luxurious transitions. Perfect for trackpad gestures and relaxed navigation."),
            "bezier": "smoothFlow (0.65, 0.00, 0.35, 1.00) / smoothSettle",
            "speed": "Windows: 2.4 | Workspaces: 4.0 | Popups: 2.0"
        },
        "bouncy": {
            "name": Translation.tr("Bouncy"),
            "tag": Translation.tr("Playful Springs"),
            "desc": Translation.tr("Exaggerated spring physics with dynamic overshoot and lob effects on window actions and popups. Gives the UI a fun, tactile personality."),
            "bezier": "bouncyOvershoot (0.34, 1.56, 0.64, 1.00) / bouncyLob",
            "speed": "Windows: 2.2 | Workspaces: 3.2 | Popups: 2.0"
        },
        "minimal": {
            "name": Translation.tr("Minimal"),
            "tag": Translation.tr("Distraction Free"),
            "desc": Translation.tr("Rapid, near-linear transitions with strictly minimal movement. Ideal for low latency, reduced battery usage, or minimal visual motion."),
            "bezier": "standardDecel / linear",
            "speed": "Windows: 1.4 | Workspaces: 2.0 | Popups: 1.2"
        },
        "classic": {
            "name": Translation.tr("Classic"),
            "tag": Translation.tr("Legacy Desktop"),
            "desc": Translation.tr("Traditional Illogical Impulse desktop curves and timing with standard cubic beziers and balanced durations."),
            "bezier": "expressiveDefaultSpatial / smoothOut",
            "speed": "Windows: 2.2 | Workspaces: 3.2 | Popups: 1.6"
        }
    })

    function setAnimationProfile(profile) {
        root.currentProfile = profile;
        Config.options.appearance.animationProfile = profile;
        Quickshell.execDetached(["bash", "-c", `printf '%s\\n' '${profile}' > ~/.config/hypr/hyprland/animations/active && hyprctl reload`]);
    }

    ContentSection {
        icon: "animation"
        title: Translation.tr("Window animations")

        ConfigSwitch {
            buttonIcon: "motion_mode"
            text: Translation.tr("Enable window animations")
            checked: Config.options.appearance.animationsEnabled
            onCheckedChanged: {
                Config.options.appearance.animationsEnabled = checked;
                Quickshell.execDetached(["hyprctl", "eval", `hl.config({ animations = { enabled = ${checked ? "true" : "false"} } })`]);
            }
        }

        ContentSubsection {
            title: Translation.tr("Animation profile")
            tooltip: Translation.tr("Select the motion profile and bezier curve set used across Hyprland workspaces, windows, layers, and popups.")

            ConfigSelectionArray {
                currentValue: root.currentProfile
                onSelected: newValue => {
                    root.setAnimationProfile(newValue);
                }
                options: [
                    { displayName: Translation.tr("Expressive"), icon: "auto_awesome", value: "expressive" },
                    { displayName: Translation.tr("Snappy"), icon: "bolt", value: "snappy" },
                    { displayName: Translation.tr("Smooth"), icon: "waves", value: "smooth" },
                    { displayName: Translation.tr("Bouncy"), icon: "sports_volleyball", value: "bouncy" },
                    { displayName: Translation.tr("Minimal"), icon: "minimize", value: "minimal" },
                    { displayName: Translation.tr("Classic"), icon: "history", value: "classic" }
                ]
            }
        }
    }

    ContentSection {
        icon: "info"
        title: Translation.tr("Active profile specs")

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: profileCol.implicitHeight + 28
            radius: Appearance.rounding.normal
            color: Appearance.colors.colLayer1
            border.width: 1
            border.color: Appearance.m3colors.m3outlineVariant

            ColumnLayout {
                id: profileCol
                anchors {
                    fill: parent
                    margins: 16
                }
                spacing: 8

                RowLayout {
                    spacing: 10
                    MaterialSymbol {
                        iconSize: 24
                        text: {
                            switch (root.currentProfile) {
                                case "snappy": return "bolt";
                                case "smooth": return "waves";
                                case "bouncy": return "sports_volleyball";
                                case "minimal": return "minimize";
                                case "classic": return "history";
                                default: return "auto_awesome";
                            }
                        }
                        color: Appearance.m3colors.m3primary
                    }

                    StyledText {
                        text: (root.profileDetails[root.currentProfile] && root.profileDetails[root.currentProfile].name) ? root.profileDetails[root.currentProfile].name : root.currentProfile
                        font.pixelSize: Appearance.font.pixelSize.large
                        font.weight: Font.Bold
                        color: Appearance.colors.colOnLayer1
                    }

                    Rectangle {
                        radius: Appearance.rounding.full
                        color: Appearance.m3colors.m3secondaryContainer
                        implicitWidth: tagText.implicitWidth + 14
                        implicitHeight: tagText.implicitHeight + 6

                        StyledText {
                            id: tagText
                            anchors.centerIn: parent
                            text: (root.profileDetails[root.currentProfile] && root.profileDetails[root.currentProfile].tag) ? root.profileDetails[root.currentProfile].tag : ""
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            font.weight: Font.DemiBold
                            color: Appearance.m3colors.m3onSecondaryContainer
                        }
                    }
                }

                StyledText {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: (root.profileDetails[root.currentProfile] && root.profileDetails[root.currentProfile].desc) ? root.profileDetails[root.currentProfile].desc : ""
                    font.pixelSize: Appearance.font.pixelSize.normal
                    color: Appearance.colors.colOnLayer1
                    opacity: 0.85
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Appearance.m3colors.m3outlineVariant
                    opacity: 0.5
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    MaterialSymbol {
                        iconSize: 18
                        text: "tune"
                        color: Appearance.m3colors.m3secondary
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: `${Translation.tr("Curve")}: ${(root.profileDetails[root.currentProfile] && root.profileDetails[root.currentProfile].bezier) ? root.profileDetails[root.currentProfile].bezier : "default"}`
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        font.family: Appearance.font.family.monospace
                        color: Appearance.colors.colOnLayer1
                        opacity: 0.75
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    MaterialSymbol {
                        iconSize: 18
                        text: "speed"
                        color: Appearance.m3colors.m3secondary
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: `${Translation.tr("Speeds")}: ${(root.profileDetails[root.currentProfile] && root.profileDetails[root.currentProfile].speed) ? root.profileDetails[root.currentProfile].speed : ""}`
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        font.family: Appearance.font.family.monospace
                        color: Appearance.colors.colOnLayer1
                        opacity: 0.75
                    }
                }
            }
        }
    }
}
