import qs.modules.common
import qs.modules.common.models
import qs.modules.common.functions
import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
pragma Singleton
pragma ComponentBehavior: Bound

/**
 * Provides a list of wallpapers and an "apply" action that calls the existing
 * switchwall.sh script. Pretty much a limited file browsing service.
 */
Singleton {
    id: root

    property string thumbgenScriptPath: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/thumbnails/thumbgen-venv.sh`
    property string generateThumbnailsMagickScriptPath: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/thumbnails/generate-thumbnails-magick.sh`
    property string generateWallpaperCropsScriptPath: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/thumbnails/generate-wallpaper-crops.sh`
    property alias directory: folderModel.folder
    readonly property string effectiveDirectory: FileUtils.trimFileProtocol(folderModel.folder.toString())
    property url defaultFolder: Qt.resolvedUrl(`${Directories.pictures}/Wallpapers`)
    property alias folderModel: folderModel // Expose for direct binding when needed
    property string searchQuery: ""
    // Image formats handled by the thumbnail/crop pipelines. Videos stay out of
    // these lists: they are rendered by mpvpaper and thumbnailed with ffmpeg.
    readonly property list<string> extensions: [
        "jpg", "jpeg", "png", "webp", "avif", "bmp", "svg"
    ]
    readonly property list<string> videoExtensions: ["mp4", "webm", "mkv", "avi", "mov"]
    // Videos are selectable everywhere, including the lock-screen picker: the
    // Quickshell lock surface plays them through mpvpaper while locked.
    property bool includeVideos: true
    readonly property list<string> browseExtensions: root.includeVideos
        ? [...root.extensions, ...root.videoExtensions]
        : root.extensions
    // Same directory switchwall.sh extracts frames into, so applying a video
    // reuses the thumbnail the picker already made.
    readonly property string videoThumbnailDirectory: `${FileUtils.trimFileProtocol(Directories.config)}/hypr/custom/scripts/mpvpaper_thumbnails`

    function isVideoPath(path) {
        if (!path || path.length === 0) return false;
        const lower = path.toLowerCase();
        return root.videoExtensions.some(ext => lower.endsWith(`.${ext}`));
    }

    // switchwall.sh names its extracted frame "<file name>.jpg".
    function videoThumbnailPath(path) {
        if (!path || path.length === 0) return "";
        return `${root.videoThumbnailDirectory}/${path.split("/").pop()}.jpg`;
    }

    property list<string> wallpapers: [] // List of absolute file paths (without file://)
    readonly property bool thumbnailGenerationRunning: thumbgenProc.running
    property real thumbnailGenerationProgress: 0
    property string previewPath: ""
    property string confirmedPath: ""
    // Still image the live-wallpaper reveal should transition from. Set by
    // apply() because the config path is already replaced by the time
    // switchwall.sh finishes.
    property string videoRevealFrom: ""
    // Screen resolution for crop cache — set by Background.qml on first load
    property int screenWidth: 1920
    property int screenHeight: 1080
    readonly property real parallaxRatio: Math.max(Config.options.background.parallax.workspaceZoom ?? 1.2, 1.07)
    readonly property int cropWidth: Math.ceil(screenWidth * (Config.options.background.parallax.enableWorkspace || Config.options.background.parallax.enableSidebar ? parallaxRatio : 1.0))
    readonly property int cropHeight: Math.ceil(screenHeight * (Config.options.background.parallax.enableWorkspace || Config.options.background.parallax.enableSidebar ? parallaxRatio : 1.0))

    signal changed()
    signal thumbnailGenerated(directory: string)
    signal thumbnailGeneratedFile(filePath: string)
    signal videoThumbnailsGenerated(directory: string)

    function load () {} // For forcing initialization

    function startPreview(path) {
        if (!path || path.length === 0) return;
        root.previewPath = path;
    }

    function stopPreview() {
        root.previewPath = "";
    }
    
    function openFallbackPicker(darkMode = Appearance.m3colors.darkmode) {
        Quickshell.execDetached([Directories.wallpaperSwitchScriptPath, "--mode", darkMode ? "dark" : "light"]);
    }

    Timer {
        id: confirmedPathClearTimer
        interval: 8000
        repeat: false
        onTriggered: root.confirmedPath = ""
    }

    Connections {
        target: Config.options?.background ?? null
        function onWallpaperPathChanged() {
            root.confirmedPath = "";
            confirmedPathClearTimer.stop();
        }
    }

    // Captures the still currently on screen so Background can reveal a live
    // wallpaper from it. switchwall.sh only writes the new config path once
    // mpvpaper is actually rendering, so the background stays on this still
    // until then. Shared by the picker and the slideshow.
    function prepareVideoReveal() {
        const current = Config.options?.background?.wallpaperPath ?? "";
        const currentThumb = Config.options?.background?.thumbnailPath ?? "";
        root.videoRevealFrom = root.isVideoPath(current)
            ? (currentThumb.length > 0 ? currentThumb : root.videoThumbnailPath(current))
            : current;
        // Do not switch to the video early: confirmedPath would make the window
        // transparent before the video surface exists.
        root.confirmedPath = "";
        confirmedPathClearTimer.stop();
    }

    function apply(path, darkMode = Appearance.m3colors.darkmode, keepSlideshow = false) {
        if (!path || path.length === 0) return;
        if (root.isVideoPath(path)) {
            root.prepareVideoReveal();
        } else {
            root.videoRevealFrom = "";
            root.confirmedPath = path;
            confirmedPathClearTimer.restart();
        }
        const args = [Directories.wallpaperSwitchScriptPath, "--mode", darkMode ? "dark" : "light", "--image", path];
        if (keepSlideshow) args.push("--keep-slideshow");
        Quickshell.execDetached(args);
        root.changed()
    }

    Process {
        id: selectProc
        property string filePath: ""
        property bool darkMode: Appearance.m3colors.darkmode
        property var onFileSelected: null
        function select(filePath, darkMode = Appearance.m3colors.darkmode, onFileSelected = null) {
            selectProc.filePath = filePath
            selectProc.darkMode = darkMode
            selectProc.onFileSelected = onFileSelected
            selectProc.exec(["test", "-d", FileUtils.trimFileProtocol(filePath)])
        }
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                setDirectory(selectProc.filePath);
                return;
            }
            if (selectProc.onFileSelected) {
                selectProc.onFileSelected(selectProc.filePath);
                return;
            }
            root.apply(selectProc.filePath, selectProc.darkMode);
        }
    }

    function select(filePath, darkMode = Appearance.m3colors.darkmode, onFileSelected = null) {
        selectProc.select(filePath, darkMode, onFileSelected);
    }

    function randomFromCurrentFolder(darkMode = Appearance.m3colors.darkmode) {
        if (folderModel.count === 0) return;
        const randomIndex = Math.floor(Math.random() * folderModel.count);
        const filePath = folderModel.get(randomIndex, "filePath");
        print("Randomly selected wallpaper:", filePath);
        root.select(filePath, darkMode);
    }

    Process {
        id: validateDirProc
        property string nicePath: ""
        function setDirectoryIfValid(path) {
            validateDirProc.nicePath = FileUtils.trimFileProtocol(path).replace(/\/+$/, "")
            if (/^\/*$/.test(validateDirProc.nicePath)) validateDirProc.nicePath = "/";
            validateDirProc.exec([
                "bash", "-c",
                `if [ -d "${validateDirProc.nicePath}" ]; then echo dir; elif [ -f "${validateDirProc.nicePath}" ]; then echo file; else echo invalid; fi`
            ])
        }
        stdout: StdioCollector {
            onStreamFinished: {
                    root.directory = Qt.resolvedUrl(validateDirProc.nicePath)
                const result = text.trim()
                if (result === "dir") {
                } else if (result === "file") {
                    root.directory = Qt.resolvedUrl(FileUtils.parentDirectory(validateDirProc.nicePath))
                } else {
                    // Ignore
                }
            }
        }
    }
    function setDirectory(path) {
        validateDirProc.setDirectoryIfValid(path)
    }
    function navigateUp() {
        folderModel.navigateUp()
    }
    function navigateBack() {
        folderModel.navigateBack()
    }
    function navigateForward() {
        folderModel.navigateForward()
    }

    // Folder model
    FolderListModelWithHistory {
        id: folderModel
        folder: Qt.resolvedUrl(root.defaultFolder)
        caseSensitive: false
        nameFilters: root.browseExtensions.map(ext => `*${searchQuery.split(" ").filter(s => s.length > 0).map(s => `*${s}*`)}*.${ext}`)
        showDirs: true
        showDotAndDotDot: false
        showOnlyReadable: true
        sortField: FolderListModel.Time
        sortReversed: false
        onCountChanged: {
            root.wallpapers = []
            for (let i = 0; i < folderModel.count; i++) {
                const path = folderModel.get(i, "filePath") || FileUtils.trimFileProtocol(folderModel.get(i, "fileURL"))
                if (path && path.length) root.wallpapers.push(path)
            }
        }
    }

    // Thumbnail generation
    function generateThumbnail(size: string) {
        if (!["normal", "large", "x-large", "xx-large"].includes(size)) throw new Error("Invalid thumbnail size");
        thumbgenProc.directory = root.directory
        thumbgenProc.running = false
        thumbgenProc.command = [
            "bash", "-c",
            `${thumbgenScriptPath} --size ${size} --machine_progress -d ${FileUtils.trimFileProtocol(root.directory)} || ${generateThumbnailsMagickScriptPath} --size ${size} --machine_progress --extensions '*.${extensions.join("|*.")}' -d ${FileUtils.trimFileProtocol(root.directory)}`,
        ]
        // console.log("[Wallpapers] Updating thumbnails with command ", thumbgenProc.command.join(" "))
        root.thumbnailGenerationProgress = 0
        thumbgenProc.running = true
    }
    Process {
        id: thumbgenProc
        property string directory
        stdout: SplitParser {
            onRead: data => {
                // print("thumb gen proc:", data)
                let match = data.match(/PROGRESS (\d+)\/(\d+)/)
                if (match) {
                    const completed = parseInt(match[1])
                    const total = parseInt(match[2])
                    root.thumbnailGenerationProgress = completed / total
                }
                match = data.match(/FILE (.+)/)
                if (match) {
                    const filePath = match[1]
                    root.thumbnailGeneratedFile(filePath)
                }
            }
        }
        onExited: (exitCode, exitStatus) => {
            // print("[Wallpapers] Thumbnail generation completed with exit code", exitCode)
            root.thumbnailGenerated(thumbgenProc.directory)
        }
    }

    // Video thumbnail generation
    // One still frame per video, written where switchwall.sh expects it.
    readonly property bool videoThumbnailGenerationRunning: videoThumbgenProc.running

    function generateVideoThumbnails() {
        if (!root.includeVideos) return;
        const dir = FileUtils.trimFileProtocol(root.directory)
        if (!dir || dir.length === 0) return;
        videoThumbgenProc.directory = dir
        videoThumbgenProc.running = false
        videoThumbgenProc.command = ["bash", "-c", [
            `mkdir -p '${root.videoThumbnailDirectory}' || exit 0`,
            "shopt -s nullglob nocaseglob",
            `for f in '${dir}'/*.{${root.videoExtensions.join(",")}}; do`,
            `    out='${root.videoThumbnailDirectory}'/$(basename "$f").jpg`,
            '    [ -s "$out" ] && continue',
            `    dur=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$f" 2>/dev/null)`,
            `    seek=$(awk -v d="\${dur:-0}" 'BEGIN { printf "%.2f", d / 2 }' 2>/dev/null)`,
            '    seek_args=()',
            `    if [ -n "$seek" ] && [ "$seek" != "0.00" ]; then seek_args=(-ss "$seek"); fi`,
            `    ffmpeg -y -loglevel error "\${seek_args[@]}" -i "$f" -vf 'scale=800:-1:flags=fast_bilinear' -vframes 1 -q:v 5 "$out" >/dev/null 2>&1 || true`,
            "done",
            "exit 0",
        ].join("\n")]
        videoThumbgenProc.running = true
    }

    Process {
        id: videoThumbgenProc
        property string directory
        onExited: (exitCode, exitStatus) => {
            root.videoThumbnailsGenerated(videoThumbgenProc.directory)
        }
    }

    // Wallpaper crop cache generation
    // Generates center-cropped versions of all wallpapers at exact screen resolution.
    // Cropped files are cached in ~/.cache/wallpapers/WxH/<md5hash>.png
    readonly property bool cropGenerationRunning: wallpaperCropProc.running
    signal cropGenerated(directory: string)

    function generateCrops(width = 0, height = 0) {
        const targetW = width > 0 ? width : root.cropWidth
        const targetH = height > 0 ? height : root.cropHeight
        const resolution = `${targetW}x${targetH}`
        wallpaperCropProc.resolution = resolution
        wallpaperCropProc.running = false
        wallpaperCropProc.command = [
            "bash",
            generateWallpaperCropsScriptPath,
            "--directory", FileUtils.trimFileProtocol(root.directory),
            "--resolution", resolution,
            "--machine_progress",
            "--extensions", `*.${extensions.join("|*.").replace(/svg/g, "").replace(/\|\*\.\|/g, "|").replace(/^\|/, "").replace(/\|$/, "")}`,
        ]
        wallpaperCropProc.running = true
    }

    // Returns the pre-cropped cache path for a wallpaper at a given resolution.
    // Uses the same URI encoding + Qt.md5 hash as ThumbnailImage.qml for consistency.
    // The file may not exist yet if crops haven't been generated — callers should check.
    function getCachedCropPath(originalPath, width = 0, height = 0) {
        if (!originalPath || originalPath.length === 0) return ""
        const targetW = width > 0 ? width : root.cropWidth
        const targetH = height > 0 ? height : root.cropHeight
        const resolution = `${targetW}x${targetH}`
        const encoded = originalPath.split("/").map(part => encodeURIComponent(part)).join("/")
        const md5Hash = Qt.md5(`file://${encoded}`)
        return `${FileUtils.trimFileProtocol(Directories.genericCache)}/wallpapers/${resolution}/${md5Hash}.png`
    }

    Process {
        id: wallpaperCropProc
        property string resolution: ""
        stdout: SplitParser {
            onRead: data => {
                // Crop proc uses same PROGRESS/FILE format for forward compat
            }
        }
        onExited: (exitCode, exitStatus) => {
            root.cropGenerated(FileUtils.trimFileProtocol(root.directory))
        }
    }

    IpcHandler {
        target: "wallpapers"

        function apply(path: string): void {
            root.apply(path);
        }
    }
}
