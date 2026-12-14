# LiquidGlassRewind

Brings an iOS 26/27 "Liquid Glass" look to iOS 12.

- **Version:** 2.1.0
- **Requires:** iOS 12.x (arm64), jailbroken, PreferenceLoader
- **Package:** `com.es.jd.liquidglassrewind`
- **Not touched:** app icons and Settings icons (use a separate icon tweak)

## What it changes

**Home screen:** Dock, folders, Today widgets, Control Center, notification banners and the status bar (battery, Wi-Fi and signal icons).

**Inside apps:** switches, search fields, navigation / tool / tab bars, bar buttons, alerts and action sheets, and grouped lists like Settings.

**Extras:** a dark appearance for the home screen, an iOS 26-style popup with battery levels when AirPods connect, and a Performance Mode for older iPads.

## Settings

Open **Settings > LiquidGlassRewind**. Most changes apply instantly. Where a respring or reopening an app is needed, it says so below.

### Glass

| Setting | What it does |
| --- | --- |
| Clear / Tinted slider | Left is clearer glass, right is more tinted. Controls blur, tint, edge highlight and shadow together. |
| Control Center Background | Darkens the blur behind Control Center. |
| Full Blur on Tiles | Real blur behind every Control Center tile. Prettier, heavier on older iPads. |
| Compatibility Blur | Uses standard iOS blur if the Liquid Glass blur doesn't show. |

### Home screen

| Setting | What it does |
| --- | --- |
| Dock | Floating glass dock. |
| Control Center | Glass tiles. |
| Folders | Glass folder icons and opened folders. |
| Today Widgets | One glass card per widget. |
| Slider Icons | Colored sun and speaker icons on the brightness and volume sliders. |
| Notification Banners | Glass banners with larger corners. |
| iOS 26 Status Bar Icons | Battery pill, Wi-Fi and signal icons. Respring, then reopen apps. |
| Dark Appearance (Home Screen) | Darkens the dock, folders, widgets, banners and Control Center. Respring after changing. |

### Apps

Close and reopen an app after changing these.

| Setting | What it does |
| --- | --- |
| Switches | iOS 26 style switches. |
| Search Fields | Capsule search fields. |
| Navigation, Tool and Tab Bars | No hairline, soft fade at the content edge. |
| Glass Bar Buttons | Glass capsules behind bar buttons. |
| Alerts and Action Sheets | Larger rounded corners. |
| Rounded Grouped Lists | Inset, rounded cards in Settings-style lists. |

Apps stay light. For dark apps, use Eclipse, Noctis or Carbon alongside this tweak.

### AirPods

| Setting | What it does |
| --- | --- |
| AirPods Popup | Shows a card with battery rings when AirPods connect. |
| Preview Popup | Shows the card without AirPods, for testing. |

### Performance

| Setting | What it does |
| --- | --- |
| Performance Mode | Drops the glow layers and the extra edge blur. On automatically for devices with 1 GB of memory. |

## If something looks wrong

1. Turn on **Compatibility Blur** if the glass doesn't show.
2. Turn off **Full Blur on Tiles** or turn on **Performance Mode** if things are slow.
3. If one app misbehaves, turn off the matching item under **Apps**.
4. If SpringBoard crashes, use Safe Mode, then remove the tweak in Sileo.

Settings are stored in `/var/mobile/Library/Preferences/com.es.jd.liquidglassrewind.plist`.
