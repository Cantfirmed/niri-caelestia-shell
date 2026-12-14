import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.services

RowLayout {
    id: root

    required property var lock

    readonly property real contentScale: Math.max(0.75, Config.appearance.font.scale * 0.6 + Config.appearance.padding.scale * 0.25 + Config.appearance.spacing.scale * 0.15)
    readonly property real effectiveHeight: root.height / contentScale
    readonly property bool compact: width < center.centerWidth + 2 * (spacing + Tokens.sizes.lock.largeLogoWidth * contentScale)
        || effectiveHeight < Tokens.sizes.lock.fetch3LinesHeight

    spacing: Math.min(Tokens.spacing.largeIncreased * 2, Math.max(Tokens.spacing.small, Math.round(root.width * 0.04)))

    ColumnLayout {
        visible: !root.compact
        Layout.fillWidth: true
        Layout.preferredWidth: 0
        Layout.fillHeight: true
        Layout.maximumHeight: root.height
        spacing: Tokens.spacing.medium

        WeatherInfo {
            id: weather

            Layout.fillWidth: true
            rootHeight: root.height
            effectiveHeight: root.effectiveHeight
        }

        Fetch {
            Layout.fillWidth: true
            rootHeight: root.height
            // Reserve the player controls before adding optional system details.
            effectiveHeight: (root.height - media.implicitHeight) / root.contentScale
            visible: weather.implicitHeight + implicitHeight + media.implicitHeight + parent.spacing * 2 <= root.height
        }

        Media {
            id: media

            Layout.fillWidth: true
            Layout.fillHeight: true
            rootHeight: root.height
            lock: root.lock
        }
    }

    Center {
        id: center

        Layout.alignment: Qt.AlignHCenter
        Layout.fillWidth: root.compact
        lock: root.lock
    }

    ColumnLayout {
        visible: !root.compact
        Layout.fillWidth: true
        Layout.preferredWidth: 0
        Layout.fillHeight: true
        Layout.maximumHeight: root.height
        spacing: Tokens.spacing.medium

        Resources {
            Layout.fillWidth: true
        }

        StyledRect {
            Layout.fillWidth: true
            Layout.fillHeight: true

            bottomRightRadius: Tokens.rounding.extraLarge
            radius: Tokens.rounding.medium
            color: Colours.tPalette.m3surfaceContainer

            NotifDock {
                lock: root.lock
            }
        }
    }
}
