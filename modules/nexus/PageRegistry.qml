pragma Singleton

import QtQuick
import Caelestia.I18n

QtObject {
    id: root

    readonly property int calendarsIndex: pages.findIndex(page => page.key === "calendars")

    readonly property list<var> pages: [
        // Appearance
        {
            label: Tr.tr("Wallpaper & style"),
            icon: "palette",
            description: Tr.tr("Wallpaper, fonts, colours"),
            category: "appearance",
            keywords: "wallpaper background style colors colours theme dark light accents font"
        },
        {
            label: Tr.tr("Displays"),
            icon: "display_settings",
            description: Tr.tr("Resolution, scaling, arrangement, rotation"),
            category: "appearance",
            keywords: "display displays monitor screen resolution scale scaling arrangement rotation vrr refresh rate outputs"
        },
        {
            label: Tr.tr("Window blur"),
            icon: "blur_on",
            description: Tr.tr("Niri transparency, blur, video rules"),
            category: "appearance",
            keywords: "blur transparency opacity effects window rules rounded corners compositor"
        },
        // Biri
        {
            label: Tr.tr("Biri compositor"),
            icon: "view_quilt",
            description: Tr.tr("Floating PiP, display layout, input & capture"),
            category: "biri",
            keywords: "biri pip picture in picture float fullscreen sticky portrait vertical isolated display touchpad dwt capture gaps gap struts margin padding screen layout border"
        },
        {
            label: Tr.tr("Biri Shaders & FX"),
            icon: "auto_awesome",
            description: Tr.tr("Animated borders, light spill, screen/cursor shaders"),
            category: "biri",
            keywords: "shaders biri focus ring glow lightning rainbow ripple cursor crt effects light spill"
        },

        // Connectivity
        {
            label: Tr.tr("Network"),
            icon: "wifi",
            description: Tr.tr("Wi-Fi, ethernet"),
            category: "connectivity",
            keywords: "network wifi wi-fi ethernet lan wlan internet ip subnet dns"
        },
        {
            label: Tr.tr("VPN"),
            icon: "vpn_key",
            description: Tr.tr("WireGuard, OpenVPN, Tailscale, custom"),
            category: "connectivity",
            keywords: "vpn wireguard openvpn tailscale netbird warp cloudflare proxy tunnel security private"
        },
        {
            label: Tr.tr("Connected devices"),
            icon: "devices_other",
            description: Tr.tr("Bluetooth, pairing"),
            category: "connectivity",
            noFill: true,
            keywords: "bluetooth devices pairing pair connect headset headphones mouse keyboard controller"
        },
        {
            label: Tr.tr("Audio"),
            icon: "volume_up",
            description: Tr.tr("App volumes, sound devices"),
            category: "connectivity",
            keywords: "audio sound volume speaker microphone sink source output input apps devices"
        },

        // System
        {
            label: Tr.tr("Updates"),
            icon: "update",
            description: Tr.tr("System updates"),
            category: "system",
            keywords: "updates system upgrade package manager dnf pacman apt zypper"
        },
        {
            label: Tr.tr("Plugins"),
            icon: "extension",
            description: Tr.tr("Manage plugins"),
            category: "system",
            keywords: "plugins extensions addons modules components"
        },

        // Shell
        {
            label: Tr.tr("Panels"),
            icon: "dock_to_bottom",
            description: Tr.tr("Dashboard, taskbar, launcher, sidebar"),
            category: "shell",
            keywords: "panels taskbar dock bar dashboard launcher sidebar utilities drawers widgets statusbar gaps gap struts margin padding screen"
        },
        {
            label: Tr.tr("Apps"),
            icon: "apps",
            description: Tr.tr("Default apps, favourites, tiling rules"),
            category: "shell",
            keywords: "apps applications default favorites favourites hidden mime desktop terminal browser tiling tiled rules window"
        },
        {
            label: Tr.tr("Services"),
            icon: "build",
            description: Tr.tr("Screen off & lock, poll intervals, lyrics"),
            category: "shell",
            keywords: "services daemon background polling lyrics mpris notifications intervals screen lock auto-lock timeout dpms idle power sleep display standby power-off"
        },
        {
            label: Tr.tr("Language & region"),
            icon: "globe",
            description: Tr.tr("UI language, weather location, display units"),
            category: "shell",
            keywords: "language region locale weather units celsius fahrenheit format date time location city map coordinates gps"
        },
        {
            key: "calendars",
            label: Tr.tr("Calendars"),
            icon: "calendar_month",
            description: Tr.tr("Subscriptions, calendar files, reminders"),
            category: "shell",
            keywords: "calendars agenda events reminders sidebar dashboard clock ics ical webcal subscription google outlook apple nextcloud"
        },

        // About
        {
            label: Tr.tr("About"),
            icon: "info",
            description: Tr.tr("System information, credits"),
            category: "about",
            keywords: "about system info specs version quickshell niri kernel os credits caelestia"
        },
    ]
}
