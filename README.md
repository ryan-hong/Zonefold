<p align="center">
  <img src="docs/images/icon.png" width="88" alt="">
</p>

<h1 align="center">Zonefold</h1>

<p align="center">
  <a href="#get-started"><img src="https://img.shields.io/badge/status-Pre--release-9a5700" alt="Pre-release"></a>
</p>

<p align="center">
  A free, open-source window tiler for macOS. Design a layout for each display, then hold <kbd>Shift</kbd> and drag windows into place.
</p>

<p align="center">
  <a href="#get-started">Get started</a> ·
  <a href="#layouts">Layouts</a> ·
  <a href="#controls">Controls</a> ·
  <a href="#troubleshooting">Troubleshooting</a>
</p>

![A window snaps to the left third with Shift-drag. Holding Command while dragging a second window from zone 2 to zone 3 makes it fill both zones.](docs/images/demo.gif)

In the **Thirds** preset, Shift-drag your notes into the left zone. Then Shift-drag your editor into the middle, hold **Command** as you cross into the right zone, and release the mouse to fill both.

## Get started

Build Zonefold on **macOS 14 or later** with the Xcode toolchain installed. There are no third-party dependencies.

```sh
git clone https://github.com/ryan-hong/Zonefold.git
cd Zonefold
./build.command
```

The script runs the tests, generates the icon, builds `Zonefold.app` in the project folder, and verifies its local signature. Quit any running copy before rebuilding.

1. Move `Zonefold.app` to **Applications** or leave it in the project folder. Open it from its final location.
2. Click **Open Settings** in Zonefold. In **System Settings → Privacy & Security → Accessibility**, turn on **Zonefold**. If it’s missing, click **+** and select the app you opened.
3. Choose a display and a preset. Hold **Shift** and drag a Finder window by its title bar. When the zone you want lights up, **release the mouse before releasing Shift**.

## Layouts

Pick one of eight presets for each display, or create a layout with up to nine zones. Adjust the gap between windows from 0 to 32 points.

| Center focus | Custom layout |
| :--- | :--- |
| [![Center focus preset with a wide middle zone and two narrow side zones](docs/images/layouts.png)](docs/images/layouts.png) | [![Layout editor in dark mode with the right column split into two stacked zones](docs/images/editor.png)](docs/images/editor.png) |
| Give your main window half the screen and keep a quarter on each side. | Split the right column to keep two smaller windows in view. |

To build the four-zone layout, choose **Center focus → Customize**, select zone **3**, then click **Split horizontally**. Drag a divider to resize both sides and click **Save & apply**.

You can also start from scratch with **New layout**. To combine neighboring zones, select one and choose **Merge with**. The zones must form a rectangle.

## Controls

| Action | How |
| :--- | :--- |
| Snap a window | Hold <kbd>Shift</kbd> and drag the title bar. Release the mouse over a zone. |
| Span zones | Keep <kbd>Shift</kbd> held and press <kbd>⌘ Command</kbd> before crossing a divider. |
| Cancel a snap | Release <kbd>Shift</kbd> first. |
| Undo the last snap | Choose **Undo Last Snap** from the menu bar. |
| Snap by number | <kbd>Control</kbd> + <kbd>Option</kbd> + <kbd>1</kbd> through <kbd>9</kbd> |
| Undo by keyboard | <kbd>Control</kbd> + <kbd>Option</kbd> + <kbd>0</kbd> |

Turn on **Number shortcuts** to use the last two controls. They’re off by default. If another app uses Shift-drag, change **Hold while dragging** to **Control** or **Option**.

Closing the settings window keeps tiling active. Click the Dock icon to reopen it, or press <kbd>⌘</kbd> + <kbd>,</kbd> while Zonefold is active. To pin it, right-click the Dock icon and choose **Options → Keep in Dock**. Use the menu bar icon to switch layouts, pause tiling, or quit.

## Troubleshooting

<details>
<summary><strong>No zones appear when I drag a window</strong></summary>

Choose **Preview Zones** from the menu bar. The selected display should show its layout for two seconds. Check the last drag result just below **Preview Zones**, confirm tiling is active, and try a Finder window. Zonefold ignores its own settings window.

If Accessibility access stopped working after a rebuild, remove the old Zonefold entry in **System Settings → Privacy & Security → Accessibility**, add the current app, then quit and reopen Zonefold.

</details>

<details>
<summary><strong>A window won’t fit its zone</strong></summary>

Zonefold skips full-screen and fixed-size windows. Some apps enforce a minimum window size. Try a larger zone or span two zones with Command.

</details>

## Privacy

Zonefold uses macOS Accessibility to move and resize other apps’ windows. Layouts and preferences stay on your Mac. Zonefold makes no network requests and collects no analytics.

## License

Zonefold is free and open source under the [GNU General Public License, version 3 only](LICENSE) (`GPL-3.0-only`).

You can use, modify and share Zonefold. If you distribute a modified version, you must license it under GPLv3 and identify your changes. If you distribute a compiled app, you must also make the corresponding source available to recipients as described in the license.
