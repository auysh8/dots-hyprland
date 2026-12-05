import qs.modules.common
import qs.services
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
pragma Singleton
pragma ComponentBehavior: Bound

Singleton {
    id: root
    property bool barOpen: true
    property bool appDrawerOpen: false
    property bool crosshairOpen: false
    property bool sidebarLeftOpen: false
    property bool sidebarRightOpen: false
    property bool lyricsOpen: false
    property bool mediaControlsOpen: false
    property Item mediaWidgetItem: null
    property bool barDragActive: false
    property bool osdBrightnessOpen: false
    property bool osdVolumeOpen: false
    property bool oskOpen: false
    property bool overlayOpen: false
    property bool overviewOpen: false
    property bool spotlightOpen: false
    property bool regionSelectorOpen: false
    property bool searchOpen: false
    property bool screenLocked: false
    property bool screenLockContainsCharacters: false
    property bool screenUnlockFailed: false
    property bool screenTranslatorOpen: false
    property bool sessionOpen: false
    property bool superDown: false
    property bool superReleaseMightTrigger: true
    property bool notesLayerOpen: false
    property bool wallpaperSelectorOpen: false
    property string wallpaperSelectorTarget: "wallpaper" // "wallpaper" or "lockWall"
    property bool workspaceShowNumbers: false
    property list<real> visualizerPoints: []
    property bool desktopWidgetKeyboardFocus: false
    property bool desktopMenuOpen: false
    property var desktopMenuScreen: null
    property real desktopMenuX: 0
    property real desktopMenuY: 0
    property bool widgetPickerOpen: false
    property bool settingsModalOpen: false

    onSidebarRightOpenChanged: {
        root.superReleaseMightTrigger = false;
        if (GlobalStates.sidebarRightOpen) {
            Notifications.timeoutAll();
            Notifications.markAllRead();
        }
    }
    onSidebarLeftOpenChanged: root.superReleaseMightTrigger = false
    onMediaControlsOpenChanged: root.superReleaseMightTrigger = false
    onOskOpenChanged: root.superReleaseMightTrigger = false
    onOverlayOpenChanged: root.superReleaseMightTrigger = false
    onSessionOpenChanged: root.superReleaseMightTrigger = false
    onSettingsModalOpenChanged: root.superReleaseMightTrigger = false
    onWallpaperSelectorOpenChanged: root.superReleaseMightTrigger = false

    GlobalShortcut {
        name: "workspaceNumber"
        description: "Hold to show workspace numbers, release to show icons"

        onPressed: {
            root.superDown = true
        }
        onReleased: {
            root.superDown = false
        }
    }
}