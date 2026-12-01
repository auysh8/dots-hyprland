import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Qt5Compat.GraphicalEffects
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.map

ColumnLayout {
    id: root

    readonly property bool gpsMode: Config.options.bar.weather.enableGPS
    readonly property real savedManualLatitude: Number(Config.options.bar.weather.latitude)
    readonly property real savedManualLongitude: Number(Config.options.bar.weather.longitude)
    readonly property bool hasSavedManualLocation: isFinite(savedManualLatitude)
        && isFinite(savedManualLongitude)
        && savedManualLatitude >= -90 && savedManualLatitude <= 90
        && savedManualLongitude >= -180 && savedManualLongitude <= 180
        && !(savedManualLatitude === 0 && savedManualLongitude === 0)

    property bool candidateChosen: false
    property real candidateLatitude: 28.6139
    property real candidateLongitude: 77.2090
    property real cameraLatitude: candidateLatitude
    property real cameraLongitude: candidateLongitude
    property string candidateCity: ""
    readonly property var mapStyles: [
        { id: "liberty", name: "Liberty (Standard)", url: "https://tiles.openfreemap.org/styles/liberty" },
        { id: "positron", name: "Positron (Light)", url: "https://tiles.openfreemap.org/styles/positron" },
        { id: "fiord", name: "Fiord (Slate)", url: "https://tiles.openfreemap.org/styles/fiord" },
        { id: "dark", name: "Dark (Night)", url: "https://tiles.openfreemap.org/styles/dark" }
    ]
    property int currentStyleIndex: 0
    readonly property string activeStyleUrl: mapStyles[currentStyleIndex].url
    readonly property real initialZoom: 14.5
    readonly property real focusedZoom: 14.5
    readonly property real initialBearing: 0
    readonly property real initialTilt: 0
    property real mapZoom: initialZoom
    property real mapBearing: initialBearing
    property real mapTilt: initialTilt
    property string coordinateError: ""
    property bool citySearching: false
    property bool reverseGeocoding: false
    readonly property bool geocoding: citySearching || reverseGeocoding
    property int citySearchToken: 0
    property int reverseGeocodeToken: 0
    property bool locationSyncPending: false
    property real resolvedCityLatitude: 0
    property real resolvedCityLongitude: 0
    property bool hasResolvedCity: false


    function coordinateText(lat, lon) {
        return Number(lat).toFixed(6) + ", " + Number(lon).toFixed(6);
    }

    function markCityResolved(lat, lon) {
        root.resolvedCityLatitude = lat;
        root.resolvedCityLongitude = lon;
        root.hasResolvedCity = true;
    }

    function setCandidate(lat, lon, resolveCity) {
        if (root.gpsMode)
            return;
        root.candidateChosen = true;
        root.candidateLatitude = lat;
        root.candidateLongitude = lon;
        coordinateField.text = root.coordinateText(lat, lon);
        root.coordinateError = "";

        if (resolveCity) {
            reverseGeocode(lat, lon);
        } else {
            root.reverseGeocodeToken++;
            root.reverseGeocoding = false;
            reverseGeocodeDebounce.stop();
        }
    }

    function formatAddress(data) {
        if (!data) return "";
        const addr = data.address || {};
        const local = addr.neighbourhood || addr.suburb || addr.residential || addr.quarter || addr.road || addr.village || addr.hamlet || "";
        const city = addr.city || addr.town || addr.municipality || addr.county || addr.state_district || "";
        if (local && city && local.toLowerCase() !== city.toLowerCase()) {
            return `${local}, ${city}`;
        }
        if (local) return local;
        if (city) return city;
        if (data.name) return data.name;
        if (data.display_name) {
            return data.display_name.split(",").slice(0, 2).map(s => s.trim()).join(", ");
        }
        return "";
    }

    function reverseGeocode(lat, lon) {
        if (root.gpsMode)
            return;
        root.reverseGeocodeToken++;
        root.reverseGeocoding = true;
        reverseGeocodeDebounce.restart();
    }

    function fetchReverseGeocode(lat, lon) {
        const token = root.reverseGeocodeToken;
        const xhr = new XMLHttpRequest();
        const url = `https://nominatim.openstreetmap.org/reverse?lat=${lat}&lon=${lon}&format=json&addressdetails=1`;
        xhr.open("GET", url);
        xhr.setRequestHeader("User-Agent", "QuickShellWeather/1.0");
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            if (token !== root.reverseGeocodeToken) return;
            root.reverseGeocoding = false;
            if (xhr.status >= 200 && xhr.status < 300) {
                try {
                    const data = JSON.parse(xhr.responseText);
                    const foundName = root.formatAddress(data);
                    if (foundName.length > 0) {
                        root.candidateCity = foundName;
                        cityField.text = foundName;
                        root.markCityResolved(lat, lon);
                    }
                } catch (e) {
                    console.log("[LocationPicker] reverse geocode parse error: " + e);
                }
            }
        };
        xhr.send();
    }

    function searchCityFallback(query, token) {
        const xhr = new XMLHttpRequest();
        const url = `https://geocoding-api.open-meteo.com/v1/search?name=${encodeURIComponent(query.trim())}&count=1`;
        xhr.open("GET", url);
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            if (token !== root.citySearchToken) return;
            root.citySearching = false;
            if (xhr.status >= 200 && xhr.status < 300) {
                try {
                    const data = JSON.parse(xhr.responseText);
                    const result = (data && data.results && data.results.length > 0) ? data.results[0] : null;
                    if (result && !isNaN(result.latitude) && !isNaN(result.longitude)) {
                        const lat = Number(result.latitude);
                        const lon = Number(result.longitude);
                        root.setCandidate(lat, lon, false);
                        root.cameraLatitude = lat;
                        root.cameraLongitude = lon;
                        root.candidateCity = result.name;
                        cityField.text = result.name;
                        root.markCityResolved(lat, lon);
                        embeddedMap.recenter(lat, lon, root.focusedZoom);
                    } else {
                        root.coordinateError = Translation.tr("Location not found");
                    }
                } catch (e) {
                    console.log("[LocationPicker] fallback search error: " + e);
                    root.coordinateError = Translation.tr("Search failed");
                }
            } else {
                root.coordinateError = Translation.tr("Search failed");
            }
        };
        xhr.send();
    }

    function searchCity(query) {
        searchDebounce.stop();
        if (root.gpsMode)
            return;
        if (!query || query.trim().length === 0) {
            root.citySearching = false;
            return;
        }
        const token = ++root.citySearchToken;
        root.citySearching = true;
        const xhr = new XMLHttpRequest();
        const url = `https://nominatim.openstreetmap.org/search?q=${encodeURIComponent(query.trim())}&format=json&limit=1&addressdetails=1`;
        xhr.open("GET", url);
        xhr.setRequestHeader("User-Agent", "QuickShellWeather/1.0");
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            if (token !== root.citySearchToken) return;
            if (xhr.status >= 200 && xhr.status < 300) {
                try {
                    const data = JSON.parse(xhr.responseText);
                    const result = (data && data.length > 0) ? data[0] : null;
                    if (result && !isNaN(result.lat) && !isNaN(result.lon)) {
                        root.citySearching = false;
                        const lat = Number(result.lat);
                        const lon = Number(result.lon);
                        const foundName = root.formatAddress(result) || result.name || query.trim();
                        root.setCandidate(lat, lon, false);
                        root.cameraLatitude = lat;
                        root.cameraLongitude = lon;
                        root.candidateCity = foundName;
                        cityField.text = foundName;
                        root.markCityResolved(lat, lon);
                        embeddedMap.recenter(lat, lon, root.focusedZoom);
                    } else {
                        root.searchCityFallback(query, token);
                    }
                } catch (e) {
                    root.searchCityFallback(query, token);
                }
            } else {
                root.searchCityFallback(query, token);
            }
        };
        xhr.send();
    }

    function commitCoordinate() {
        if (root.gpsMode)
            return;
        const values = coordinateField.text.trim().split(/[\s,]+/);
        if (values.length !== 2 || values[0] === "" || values[1] === "") {
            root.coordinateError = Translation.tr("Enter latitude and longitude");
            return;
        }
        const lat = Number(values[0]);
        const lon = Number(values[1]);
        if (!isFinite(lat) || lat < -90 || lat > 90) {
            root.coordinateError = Translation.tr("Latitude must be between -90 and 90");
            return;
        }
        if (!isFinite(lon) || lon < -180 || lon > 180) {
            root.coordinateError = Translation.tr("Longitude must be between -180 and 180");
            return;
        }
        const changed = Math.abs(lat - root.candidateLatitude) > 1e-9
            || Math.abs(lon - root.candidateLongitude) > 1e-9;
        if (changed) {
            root.candidateCity = root.coordinateText(lat, lon);
            cityField.text = root.candidateCity;
            root.markCityResolved(lat, lon);
        }
        root.setCandidate(lat, lon, true);
        root.cameraLatitude = lat;
        root.cameraLongitude = lon;
        embeddedMap.recenter(lat, lon, root.mapZoom);
    }

    function returnToSavedLocation() {
        if (root.gpsMode) {
            root.applyLocationToCandidate();
            return;
        }
        if (!root.hasSavedManualLocation)
            return;
        const lat = root.savedManualLatitude;
        const lon = root.savedManualLongitude;
        const savedCity = Config.options.bar.weather.city || root.coordinateText(lat, lon);
        root.setCandidate(lat, lon, false);
        root.candidateCity = savedCity;
        cityField.text = savedCity;
        root.markCityResolved(lat, lon);
        root.cameraLatitude = lat;
        root.cameraLongitude = lon;
        root.mapZoom = root.focusedZoom;
        root.mapBearing = root.initialBearing;
        root.mapTilt = root.initialTilt;
        embeddedMap.recenter(lat, lon, root.focusedZoom, root.initialBearing, root.initialTilt);
    }

    function saveCoordinate() {
        if (root.gpsMode)
            return;
        root.commitCoordinate();
        if (root.coordinateError !== "" || !root.candidateChosen)
            return;

        Config.options.bar.weather.latitude = Number(root.candidateLatitude);
        Config.options.bar.weather.longitude = Number(root.candidateLongitude);
        const cityMatches = root.hasResolvedCity
            && Math.abs(root.resolvedCityLatitude - root.candidateLatitude) < 1e-6
            && Math.abs(root.resolvedCityLongitude - root.candidateLongitude) < 1e-6;
        const cityName = cityMatches && root.candidateCity.length > 0
            ? root.candidateCity
            : root.coordinateText(root.candidateLatitude, root.candidateLongitude);
        Config.options.bar.weather.city = cityName;

        if (typeof Weather.setManualLocation === "function") {
            Weather.setManualLocation(root.candidateLatitude, root.candidateLongitude, cityName);
        }
    }

    function cycleStyle() {
        root.currentStyleIndex = (root.currentStyleIndex + 1) % root.mapStyles.length;
    }

    Timer {
        id: reverseGeocodeDebounce
        interval: 450
        repeat: false
        onTriggered: root.fetchReverseGeocode(root.candidateLatitude, root.candidateLongitude)
    }

    function applyLocationToCandidate() {
        if (!root.gpsMode || !Location.known)
            return;
        root.reverseGeocodeToken++;
        root.reverseGeocoding = false;
        reverseGeocodeDebounce.stop();
        const cityName = Location.city.length > 0
            ? Location.city
            : root.coordinateText(Location.latitude, Location.longitude);
        root.candidateChosen = true;
        root.candidateLatitude = Location.latitude;
        root.candidateLongitude = Location.longitude;
        root.candidateCity = cityName;
        coordinateField.text = root.coordinateText(Location.latitude, Location.longitude);
        cityField.text = cityName;
        root.markCityResolved(Location.latitude, Location.longitude);
        root.cameraLatitude = Location.latitude;
        root.cameraLongitude = Location.longitude;
        embeddedMap.recenter(Location.latitude, Location.longitude, root.mapZoom);
    }

    function applyMode() {
        root.citySearchToken++;
        root.citySearching = false;
        root.reverseGeocodeToken++;
        root.reverseGeocoding = false;
        searchDebounce.stop();
        reverseGeocodeDebounce.stop();
        root.coordinateError = "";
        if (pickerModal.show)
            pickerModal.show = false;

        if (root.gpsMode) {
            root.candidateChosen = Location.known;
            if (Location.known)
                root.applyLocationToCandidate();
            else {
                root.candidateCity = "";
                cityField.text = "";
                coordinateField.text = "";
            }
            return;
        }

        if (root.hasSavedManualLocation) {
            root.returnToSavedLocation();
            return;
        }

        root.candidateChosen = false;
        root.candidateLatitude = 28.6139;
        root.candidateLongitude = 77.2090;
        root.candidateCity = "";
        cityField.text = "";
        coordinateField.text = "";
        root.cameraLatitude = root.candidateLatitude;
        root.cameraLongitude = root.candidateLongitude;
        root.mapZoom = root.initialZoom;
        root.mapBearing = root.initialBearing;
        root.mapTilt = root.initialTilt;
        embeddedMap.recenter(root.candidateLatitude, root.candidateLongitude, root.initialZoom);
    }

    function scheduleLocationSync() {
        if (!root.gpsMode || root.locationSyncPending)
            return;
        root.locationSyncPending = true;
        Qt.callLater(function () {
            root.locationSyncPending = false;
            if (root.gpsMode && Location.known)
                root.applyLocationToCandidate();
        });
    }

    Connections {
        target: Location
        function onKnownChanged() { root.scheduleLocationSync(); }
        function onLatitudeChanged() { root.scheduleLocationSync(); }
        function onLongitudeChanged() { root.scheduleLocationSync(); }
        function onCityChanged() { root.scheduleLocationSync(); }
    }

    Connections {
        target: Config.options.bar.weather
        function onEnableGPSChanged() { root.applyMode(); }
    }

    spacing: 12

    // Search and Coordinate Inputs
    RowLayout {
        Layout.fillWidth: true
        spacing: 12

        MaterialTextField {
            id: cityField
            Layout.fillWidth: true
            placeholderText: Translation.tr("Search city name...")
            text: root.candidateCity
            enabled: !root.gpsMode
            onAccepted: root.searchCity(text)

            Timer {
                id: searchDebounce
                interval: 800
                repeat: false
                onTriggered: root.searchCity(cityField.text)
            }
            onTextChanged: {
                root.coordinateError = "";
                if (cityField.activeFocus && cityField.text !== root.candidateCity) {
                    root.citySearchToken++;
                    root.citySearching = false;
                    searchDebounce.restart();
                }
            }
        }

        MaterialTextField {
            id: coordinateField
            Layout.preferredWidth: 210
            placeholderText: Translation.tr("Latitude, Longitude")
            text: root.coordinateText(root.candidateLatitude, root.candidateLongitude)
            enabled: !root.gpsMode
            onAccepted: root.commitCoordinate()
            onEditingFinished: root.commitCoordinate()
        }
    }

    // Error Feedback
    StyledText {
        visible: root.coordinateError.length > 0
        text: root.coordinateError
        font.pixelSize: 12
        color: Appearance.colors.colError
        Layout.fillWidth: true
    }

    // Map Card Frame
    Rectangle {
        id: mapFrame
        Layout.fillWidth: true
        Layout.preferredHeight: 270
        radius: Appearance.rounding.normal
        color: Appearance.colors.colLayer0
        border.width: 1
        border.color: Appearance.colors.colOutlineVariant

        Item {
            id: mapWrapper
            anchors.fill: parent
            anchors.margins: 1
            layer.enabled: true
            layer.effect: OpacityMask {
                maskSource: Rectangle {
                    width: mapWrapper.width
                    height: mapWrapper.height
                    radius: Math.max(0, mapFrame.radius - 1)
                }
            }

            MapLibreView {
                id: embeddedMap
                anchors.fill: parent
                active: root.visible && !pickerModal.show
                styleUrl: root.activeStyleUrl
                centerLatitude: root.cameraLatitude
                centerLongitude: root.cameraLongitude
                markerLatitude: root.candidateLatitude
                markerLongitude: root.candidateLongitude
                markerVisible: root.candidateChosen
                markerDraggable: !root.gpsMode
                zoomLevel: root.mapZoom
                bearing: root.mapBearing
                tilt: root.mapTilt

                onReadyChanged: {
                    if (ready) {
                        embeddedMap.recenter(root.candidateLatitude, root.candidateLongitude, root.mapZoom);
                    }
                }

                onCameraMoved: (latitudeValue, longitudeValue, zoom, bearingValue, tiltValue) => {
                    root.mapZoom = zoom;
                    root.cameraLatitude = latitudeValue;
                    root.cameraLongitude = longitudeValue;
                    root.mapBearing = bearingValue;
                    root.mapTilt = tiltValue;
                }
                onMarkerMoved: (latitudeValue, longitudeValue) => {
                    root.setCandidate(latitudeValue, longitudeValue, true);
                }
            }
        }

        // Floating Control Buttons on top-right of the map
        Rectangle {
            id: floatingControls
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 10
            implicitHeight: 38
            implicitWidth: controlsRow.implicitWidth + 8
            radius: Appearance.rounding.full
            color: Appearance.colors.colLayer3Base
            border.width: 1
            border.color: Appearance.colors.colOutlineVariant

            RowLayout {
                id: controlsRow
                anchors.centerIn: parent
                spacing: 2

                RippleButton {
                    implicitWidth: 32
                    implicitHeight: 32
                    buttonRadius: 16
                    colBackground: "transparent"
                    colBackgroundHover: ColorUtils.applyAlpha(Appearance.colors.colOnLayer1, 0.12)
                    onClicked: root.cycleStyle()

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "layers"
                        iconSize: 18
                        color: Appearance.colors.colOnLayer1
                    }
                    StyledToolTip { text: Translation.tr("Style: ") + root.mapStyles[root.currentStyleIndex].name }
                }

                RippleButton {
                    implicitWidth: 32
                    implicitHeight: 32
                    buttonRadius: 16
                    colBackground: "transparent"
                    colBackgroundHover: ColorUtils.applyAlpha(Appearance.colors.colOnLayer1, 0.12)
                    onClicked: {
                        root.cameraLatitude = root.candidateLatitude;
                        root.cameraLongitude = root.candidateLongitude;
                        root.mapZoom = root.focusedZoom;
                        embeddedMap.recenter(root.candidateLatitude, root.candidateLongitude, root.focusedZoom);
                    }

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "my_location"
                        iconSize: 18
                        color: Appearance.colors.colOnLayer1
                    }
                    StyledToolTip { text: Translation.tr("Center marker") }
                }



                RippleButton {
                    implicitWidth: 32
                    implicitHeight: 32
                    buttonRadius: 16
                    colBackground: "transparent"
                    colBackgroundHover: ColorUtils.applyAlpha(Appearance.colors.colOnLayer1, 0.12)
                    enabled: !root.gpsMode
                    onClicked: root.returnToSavedLocation()

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "restore"
                        iconSize: 18
                        color: Appearance.colors.colOnLayer1
                    }
                    StyledToolTip { text: Translation.tr("Reset location") }
                }

                RippleButton {
                    implicitWidth: 32
                    implicitHeight: 32
                    buttonRadius: 16
                    colBackground: "transparent"
                    colBackgroundHover: ColorUtils.applyAlpha(Appearance.colors.colOnLayer1, 0.12)
                    enabled: !root.gpsMode
                    onClicked: {
                        root.cameraLatitude = root.candidateLatitude;
                        root.cameraLongitude = root.candidateLongitude;
                        root.mapZoom = Math.max(root.mapZoom, root.focusedZoom);
                        pickerModal.show = true;
                    }

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "open_in_full"
                        iconSize: 18
                        color: Appearance.colors.colOnLayer1
                    }
                    StyledToolTip { text: Translation.tr("Expand map") }
                }
            }
        }

        // Attribution tag on bottom-left
        MapAttribution {
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.margins: 10
        }
    }

    // Action Buttons Row
    RowLayout {
        Layout.fillWidth: true
        spacing: 12

        MaterialLoadingIndicator {
            visible: root.geocoding || Weather.loading || (typeof Location !== "undefined" && Location.loading)
            loading: visible
            implicitSize: 32
        }

        Item { Layout.fillWidth: true }

        RippleButtonWithIcon {
            mainText: Translation.tr("Save Location")
            materialIcon: "save"
            colBackground: Appearance.colors.colPrimary
            iconColor: Appearance.colors.colOnPrimary
            textColor: Appearance.colors.colOnPrimary
            visible: !root.gpsMode
            enabled: root.candidateChosen
            onClicked: root.saveCoordinate()
        }

        RippleButtonWithIcon {
            mainText: Translation.tr("Refresh Location")
            materialIcon: "refresh"
            colBackground: Appearance.colors.colLayer2
            iconColor: Appearance.colors.colOnSecondaryContainer
            textColor: Appearance.colors.colOnSecondaryContainer
            visible: root.gpsMode
            enabled: !(typeof Location !== "undefined" && Location.loading)
            onClicked: {
                if (typeof Location.refresh === "function") {
                    Location.refresh();
                }
            }
        }
    }

    // Modal overlay for expanding
    LocationPickerModal {
        id: pickerModal
        z: 9999
        show: false
        centerLatitude: root.cameraLatitude
        centerLongitude: root.cameraLongitude
        markerLatitude: root.candidateLatitude
        markerLongitude: root.candidateLongitude
        zoomLevel: root.mapZoom
        bearing: root.mapBearing
        tilt: root.mapTilt
        locationName: root.candidateCity
        styleUrl: root.activeStyleUrl
        styleName: root.mapStyles[root.currentStyleIndex].name

        onCycleStyleRequested: root.cycleStyle()

        onCameraChanged: (lat, lon, zoom, bearingVal, tiltVal) => {
            root.mapZoom = zoom;
            root.mapBearing = bearingVal;
            root.mapTilt = tiltVal;
            root.cameraLatitude = lat;
            root.cameraLongitude = lon;
        }

        onMarkerChanged: (lat, lon) => {
            root.setCandidate(lat, lon, true);
        }

        onSaveRequested: root.saveCoordinate()
        onRestoreRequested: root.returnToSavedLocation()
    }

    Component.onCompleted: {
        root.applyMode();
    }

    Component.onDestruction: {
        if (pickerModal) {
            pickerModal.destroy();
        }
    }
}
