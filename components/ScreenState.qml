import Quickshell

PersistentProperties {
    required property ShellScreen modelData

    // Drawer visibilities
    property bool bar
    property bool osd
    property bool session
    property bool launcher
    property bool dashboard
    property bool utilities
    property bool sidebar
    property bool displaySelect
    property bool soundPanel
    property bool shaderSelect
    property bool clipboardRequested
    property bool wallpaperRequested
    property bool calendar
    property bool hotkeys
    property bool tutorial

    // Active drop-in plugin panel IDs per slot
    property string pluginLeft
    property string pluginRight
    property string pluginOverlay

    // Dashboard state
    property int dashboardTab
    property date dashboardDate: new Date()
}
