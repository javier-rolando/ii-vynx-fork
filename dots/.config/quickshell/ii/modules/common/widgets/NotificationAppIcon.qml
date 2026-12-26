import qs.modules.common
import qs.modules.common.functions
import qs.services
import Qt5Compat.GraphicalEffects
import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Notifications

MaterialShape { // App icon
    id: root
    property string appIcon: ""
    property string summary: ""
    property var body: ""
    property var urgency: NotificationUrgency.Normal
    property bool isUrgent: urgency === NotificationUrgency.Critical
    property string image: ""
    property var notificationBodies: []
    property real materialIconScale: 0.57
    property real appIconScale: 0.8
    property real smallAppIconScale: 0.49
    property real materialIconSize: implicitSize * materialIconScale
    property real appIconSize: implicitSize * appIconScale
    property real smallAppIconSize: implicitSize * smallAppIconScale
    // `notify-send -i <name>` arrives as an image-path hint, which the server turns into
    // image://icon/<name>. Shell senders pass Material Symbol names there, which no icon
    // theme has, so draw those as a glyph instead of the missing-icon checkerboard.
    readonly property string themedImageName: image.startsWith("image://icon/") ? image.slice(13).split("?")[0] : ""
    readonly property bool imageIsGlyph: themedImageName !== "" && Quickshell.iconPath(themedImageName, true) === ""
    // A phone app's icon file lands after its first notification; image://icon would cache
    // image-missing for that path for the shell's life, a file:// URL reloads by revision.
    readonly property bool appIconFromPhone: appIcon.startsWith(`${IiLinkService.iconDir}/`)
    property int appIconRevision: 0
    readonly property string appIconSource: appIconFromPhone
        ? `file://${appIcon}?v=${appIconRevision}`
        : Quickshell.iconPath(appIcon, "image-missing")

    Connections {
        target: IiLinkService
        enabled: root.appIconFromPhone
        function onAppIconReady(pkg, path) {
            if (path === root.appIcon)
                root.appIconRevision++;
        }
    }

    function lowerBodies() {
      return notificationBodies.length > 0
      ? notificationBodies.map(b => (b || "").toLowerCase())
      : [body?.toLowerCase() || ""]
    }

    property bool isTwitchNotification: lowerBodies().length > 0 && lowerBodies().every(b => b.includes("from twitch"))
    property bool isKickNotification: lowerBodies().length > 0 && lowerBodies().every(b => b.includes("from kick"))
    // kick-live-watcher sends the bundled kick.svg via the image-path hint
    // directly (not the "from kick" body-text isKickNotification above was
    // written for), identified the same way as elsewhere in this file:
    // Quickshell resolves image-path hints through the image://icon/
    // provider, so root.image looks like "image://icon//abs/path/kick.svg"
    // rather than a plain path — match by suffix, not equality.
    readonly property bool isKickImageAsset: root.image.toString().endsWith("assets/icons/kick.svg")

    implicitSize: 38 * scale
    property list<var> urgentShapes: [
        MaterialShape.Shape.VerySunny,
        MaterialShape.Shape.SoftBurst,
    ]
    shape: isUrgent ? urgentShapes[Math.floor(Math.random() * urgentShapes.length)] : MaterialShape.Shape.Circle

    color: isUrgent ? Appearance.colors.colPrimaryContainer : Appearance.colors.colSecondaryContainer
    Loader {
        id: materialSymbolLoader
        // Twitch/Kick notifications often carry no appIcon/image hint at
        // all (e.g. a plain Betterbird "from Twitch" text notification) —
        // without this exclusion this Loader and appIconLoader below were
        // BOTH active simultaneously and painted on top of each other.
        active: ((root.appIcon == "" && root.image == "") || root.imageIsGlyph) && !root.isTwitchNotification && !root.isKickImageAsset
        anchors.fill: parent
        sourceComponent: MaterialSymbol {
            text: {
                if (root.imageIsGlyph)
                    return root.themedImageName;
                const defaultIcon = NotificationUtils.findSuitableMaterialSymbol("")
                const guessedIcon = NotificationUtils.findSuitableMaterialSymbol(root.summary)
                return (root.urgency == NotificationUrgency.Critical && guessedIcon === defaultIcon) ?
                    "priority_high" : guessedIcon
            }
            anchors.fill: parent
            color: isUrgent ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colOnSecondaryContainer
            iconSize: root.materialIconSize
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
    }
    Loader {
        id: appIconLoader
        // Twitch/Kick get routed here (a small badge icon) instead of
        // notifImageLoader below (a big cropped photo) — neither has a
        // proper image of their own to crop that way, just a logo.
        active: root.isTwitchNotification || root.isKickImageAsset || (root.image == "" && root.appIcon != "")
        anchors.centerIn: parent
        sourceComponent: IconImage {
            id: appIconImage
            implicitSize: root.appIconSize
            asynchronous: false
            // Betterbird's own notification for a "from Twitch" email
            // carries its own (mail-client) appIcon, not a Twitch one —
            // override it. Neither Twitch nor Kick have a logo in the
            // installed icon theme we're happy with, so both are bundled
            // assets (recolored into DynamicTheme by
            // recolor_notif_svg_assets() in recolor_icons.py) instead of a
            // theme-name lookup.
            source: root.isTwitchNotification
                ? (Config.options.appearance.icons.enableThemed
                    ? `${Directories.home}/.local/share/icons/DynamicTheme/notif-images/vynx-notif-twitch.svg`
                    : Quickshell.shellPath("assets/icons/twitch.svg"))
                : root.isKickImageAsset
                ? (Config.options.appearance.icons.enableThemed
                    ? `${Directories.home}/.local/share/icons/DynamicTheme/notif-images/vynx-notif-kick.svg`
                    : Quickshell.shellPath("assets/icons/kick.svg"))
                : root.appIconSource
        }
    }
    Loader {
        id: notifImageLoader
        // Excludes our own Kick asset — that's handled by appIconLoader
        // above instead (see isKickImageAsset).
        active: root.image != "" && !root.isKickImageAsset && !root.imageIsGlyph
        anchors.fill: parent
        sourceComponent: Item {
            anchors.fill: parent
            StyledImage {
                id: notifImage
                anchors.fill: parent
                readonly property int size: parent.width

                source: root.image
                fillMode: Image.PreserveAspectCrop
                // Notification images can be arbitrary screenshots or remote
                // previews. Do not put every transient notification image in
                // Qt's global image cache; sourceSize in StyledImage keeps the
                // decoded surface bounded to this icon as well.
                cache: false
                antialiasing: true
                asynchronous: !source.toString().startsWith("image://icon/")
                // A photo (a sender's avatar) takes the icon's round shape, not a square.
                layer.enabled: true
                layer.effect: OpacityMask {
                    maskSource: Rectangle {
                        width: notifImage.width
                        height: notifImage.height
                        radius: width / 2
                    }
                }
            }
            Loader {
                id: notifImageAppIconLoader
                active: root.appIcon != ""
                anchors.bottom: parent.bottom
                anchors.right: parent.right
                sourceComponent: IconImage {
                    implicitSize: root.smallAppIconSize
                    asynchronous: false
                    source: root.appIconSource
                }
            }
        }
    }
}
