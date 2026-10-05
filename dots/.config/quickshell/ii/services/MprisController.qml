pragma Singleton
pragma ComponentBehavior: Bound

// From https://git.outfoxxed.me/outfoxxed/nixnew
// It does not have a license, but the author is okay with redistribution.

import QtQml.Models
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import qs.modules.common

/**
 * A service that provides easy access to the active Mpris player.
 */
Singleton {
        id: root;
        property var players: {
                // Ensure dependency on Mpris.players.values
                let rawPlayers = Mpris.players.values;
                let arr = rawPlayers.filter(player => {
                        if (!isRealPlayer(player)) return false;
                        // Hide music-backend when it has nothing playing
                        if (player.dbusName === "org.mpris.MediaPlayer2.music-backend"
                            && !player.trackTitle
                            && player.playbackState === MprisPlaybackState.Stopped) {
                                return false;
                        }
                        return true;
                });
                return arr.sort((a, b) => {
                        if (a.dbusName === "org.mpris.MediaPlayer2.music-backend") return -1;
                        if (b.dbusName === "org.mpris.MediaPlayer2.music-backend") return 1;
                        return 0;
                });
        }
        property MprisPlayer trackedPlayer: null;
        property MprisPlayer manualPinnedPlayer: null;
        property real manualPinTimestamp: 0;
        property var lastPlayTimestamps: ({})
        property var lastKnownPositions: ({})
        property var positionLastMoved: ({})

        function getPlayerKey(player) {
            if (!player) return "";
            return player.dbusName || player.identity || ("player_" + (player.uniqueId || 0));
        }

        function scorePlayer(p) {
            if (!p) return -1000;
            let score = 0;
            let now = Date.now();
            let key = getPlayerKey(p);
            let isPlaying = p.isPlaying || p.playbackState === MprisPlaybackState.Playing;

            // Manual user pin bonus (highest weight)
            if (manualPinnedPlayer && p === manualPinnedPlayer) {
                score += 300;
            }

            // Real playback status
            if (isPlaying) {
                score += 100;

                // Verification of timeline advancement:
                // If position actually moved within last 4 seconds, grant bonus
                let lastMoved = positionLastMoved[key] || 0;
                if (now - lastMoved < 4000) {
                    score += 50;
                }
            } else if (p.playbackState === MprisPlaybackState.Paused) {
                score += 10;
            } else {
                score -= 50; // Stopped or invalid
            }

            // Valid metadata bonus
            let title = (p.trackTitle || "").trim();
            if (title.length > 0) score += 20;

            let art = (p.trackArtUrl || "").trim();
            if (art.length > 0) score += 15;

            if (p.length && p.length > 0) score += 10;

            // Recency of transition to Playing
            let lastPlay = lastPlayTimestamps[key] || 0;
            if (lastPlay > 0) {
                let ageSeconds = (now - lastPlay) / 1000;
                score += Math.max(0, 40 - ageSeconds);
            }

            return score;
        }

        function resolveBestPlayer() {
            let list = root.players;
            if (!list || list.length === 0) return null;

            // If manual pinned player is still present in the list
            if (root.manualPinnedPlayer) {
                if (list.indexOf(root.manualPinnedPlayer) >= 0) {
                    // Check if another player NEWLY started playing AFTER the user manually pinned this player
                    let newlyStartedPlaying = null;
                    for (let i = 0; i < list.length; ++i) {
                        let p = list[i];
                        if (p !== root.manualPinnedPlayer && (p.isPlaying || p.playbackState === MprisPlaybackState.Playing)) {
                            let otherKey = getPlayerKey(p);
                            let lastPlay = lastPlayTimestamps[otherKey] || 0;
                            // Only switch away if this other player started playing AFTER the user's explicit choice!
                            if (lastPlay > root.manualPinTimestamp) {
                                newlyStartedPlaying = p;
                                break;
                            }
                        }
                    }

                    if (!newlyStartedPlaying) {
                        // User's manual choice holds!
                        return root.manualPinnedPlayer;
                    }

                    // A different player newly started playing after the user pinned -> yield to the new playback
                    root.manualPinnedPlayer = null;
                } else {
                    root.manualPinnedPlayer = null;
                }
            }

            let best = list[0];
            let bestScore = scorePlayer(best);

            for (let i = 1; i < list.length; ++i) {
                let candidate = list[i];
                let s = scorePlayer(candidate);
                if (s > bestScore) {
                    best = candidate;
                    bestScore = s;
                }
            }

            return best;
        }

        function updateActivePlayer() {
            let best = resolveBestPlayer();
            if (best && root.trackedPlayer !== best) {
                root.trackedPlayer = best;
            } else if (!best && root.trackedPlayer !== null) {
                root.trackedPlayer = null;
            }
        }

        property MprisPlayer activePlayer: trackedPlayer ?? (players.length > 0 ? players[0] : null);
        signal trackChanged(reverse: bool);

        property bool __reverse: false;

        property var activeTrack;

        readonly property bool hasActivePlasmaIntegration: Mpris.players.values.some(
                p => (p.dbusName || "").includes("plasma-browser-integration")
        )
        function isRealPlayer(player) {
            if (!Config.options.media.filterDuplicatePlayers) {
                return true;
            }
            let name = player.dbusName || "";
            let isBrowserNative = name.includes("firefox") || name.includes("chromium") || name.includes("chrome");
            if (hasActivePlasmaIntegration && isBrowserNative && !name.includes("plasma-browser-integration")) {
                console.log("[MprisController] Filtering out duplicate native browser player:", name);
                return false;
            }
            if (name.includes("playerctld")) return false;
            if (name.endsWith(".mpd") && !name.endsWith("MediaPlayer2.mpd")) return false;
            return true;
        }

        Instantiator {
                model: root.players;

                Connections {
                        required property MprisPlayer modelData;
                        target: modelData;

                        Component.onCompleted: {
                                let key = root.getPlayerKey(modelData);
                                if (modelData.isPlaying || modelData.playbackState === MprisPlaybackState.Playing) {
                                        root.lastPlayTimestamps[key] = Date.now();
                                }
                                root.lastKnownPositions[key] = modelData.position || 0;
                                root.updateActivePlayer();
                        }

                        Component.onDestruction: {
                                if (root.manualPinnedPlayer === modelData) {
                                        root.manualPinnedPlayer = null;
                                }
                                if (root.trackedPlayer === modelData) {
                                        root.trackedPlayer = null;
                                }
                                root.updateActivePlayer();
                        }

                        function onIsPlayingChanged() {
                                let key = root.getPlayerKey(modelData);
                                if (modelData.isPlaying) {
                                        root.lastPlayTimestamps[key] = Date.now();
                                }
                                root.updateActivePlayer();
                        }

                        function onPlaybackStateChanged() {
                                let key = root.getPlayerKey(modelData);
                                if (modelData.playbackState === MprisPlaybackState.Playing) {
                                        root.lastPlayTimestamps[key] = Date.now();
                                }
                                root.updateActivePlayer();
                        }

                        function onPositionChanged() {
                                let key = root.getPlayerKey(modelData);
                                let prevPos = root.lastKnownPositions[key] || 0;
                                let currentPos = modelData.position || 0;
                                if (Math.abs(currentPos - prevPos) >= 0.05) {
                                        root.lastKnownPositions[key] = currentPos;
                                        root.positionLastMoved[key] = Date.now();
                                }
                        }
                }
        }

    // Watchdog to verify active playback timeline and catch state changes
    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: {
            let now = Date.now();
            for (const player of root.players) {
                let key = root.getPlayerKey(player);
                let prevPos = root.lastKnownPositions[key] || 0;
                let currentPos = player.position || 0;
                if (Math.abs(currentPos - prevPos) >= 0.05) {
                    root.lastKnownPositions[key] = currentPos;
                    root.positionLastMoved[key] = now;
                }
            }
            root.updateActivePlayer();
        }
    }

        Connections {
                target: activePlayer

                function onPostTrackChanged() {
                        root.updateTrack();
                }

                function onTrackArtUrlChanged() {
                        // console.log("arturl:", activePlayer.trackArtUrl)
                        // root.updateTrack();
                        if (root.activePlayer && root.activeTrack && root.activePlayer.uniqueId == root.activeTrack.uniqueId && root.activePlayer.trackArtUrl != root.activeTrack.artUrl) {
                                // cantata likes to send cover updates *BEFORE* updating the track info.
                                // as such, art url changes shouldn't be able to break the reverse animation
                                const r = root.__reverse;
                                root.updateTrack();
                                root.__reverse = r;

                        }
                }
        }

        onActivePlayerChanged: this.updateTrack();

        function updateTrack() {
                let meta = this.activePlayer?.metadata || {};
                let trackUrl = meta["xesam:url"] || meta["url"] || this.activePlayer?.url || this.activePlayer?.trackUrl || "";
                this.activeTrack = {
                        uniqueId: this.activePlayer?.uniqueId ?? 0,
                        artUrl: this.activePlayer?.trackArtUrl ?? "",
                        title: this.activePlayer?.trackTitle || Translation.tr("Unknown Title"),
                        artist: this.activePlayer?.trackArtist || Translation.tr("Unknown Artist"),
                        album: this.activePlayer?.trackAlbum || Translation.tr("Unknown Album"),
                        url: String(trackUrl),
                };

                this.trackChanged(__reverse);
                this.__reverse = false;
        }

        property bool isPlaying: this.activePlayer && this.activePlayer.isPlaying;
        property bool canTogglePlaying: this.activePlayer?.canTogglePlaying ?? false;
        function togglePlaying() {
                if (this.canTogglePlaying) this.activePlayer.togglePlaying();
        }

        property bool canGoPrevious: this.activePlayer?.canGoPrevious ?? false;
        function previous() {
                if (this.canGoPrevious) {
                        this.__reverse = true;
                        this.activePlayer.previous();
                }
        }

        property bool canGoNext: this.activePlayer?.canGoNext ?? false;
        function next() {
                if (this.canGoNext) {
                        this.__reverse = false;
                        this.activePlayer.next();
                }
        }

        property bool canChangeVolume: this.activePlayer && this.activePlayer.volumeSupported && this.activePlayer.canControl;

        property bool loopSupported: this.activePlayer && this.activePlayer.loopSupported && this.activePlayer.canControl;
        property var loopState: this.activePlayer?.loopState ?? MprisLoopState.None;
        function setLoopState(loopState: var) {
                if (this.loopSupported) {
                        this.activePlayer.loopState = loopState;
                }
        }

        property bool shuffleSupported: this.activePlayer && this.activePlayer.shuffleSupported && this.activePlayer.canControl;
        property bool hasShuffle: this.activePlayer?.shuffle ?? false;
        function setShuffle(shuffle: bool) {
                if (this.shuffleSupported) {
                        this.activePlayer.shuffle = shuffle;
                }
        }

        function setActivePlayer(player: MprisPlayer) {
                const targetPlayer = player ?? (root.players.length > 0 ? root.players[0] : null);
                console.log(`[Mpris] Active player ${targetPlayer} << ${activePlayer}`)

                if (targetPlayer && this.activePlayer) {
                        this.__reverse = root.players.indexOf(targetPlayer) < root.players.indexOf(this.activePlayer);
                } else {
                        // always animate forward if going to null
                        this.__reverse = false;
                }

                root.manualPinTimestamp = Date.now();
                root.manualPinnedPlayer = targetPlayer;
                root.trackedPlayer = targetPlayer;
        }

        IpcHandler {
                target: "mpris"

                function pauseAll(): void {
                        for (const player of root.players) {
                                if (player.canPause) player.pause();
                        }
                }

                function playPause(): void { root.togglePlaying(); }
                function previous(): void { root.previous(); }
                function next(): void { root.next(); }
        }
}
