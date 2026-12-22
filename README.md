# Zonefold

Zonefold is a native window tiler for macOS 14 or later. Hold **Shift** while dragging a window to reveal numbered zones. Drop it into a zone to move and resize it. Choose from eight presets or create your own layouts for each display.

## Build from source

Use a Mac with the Xcode toolchain installed. Zonefold has no third-party dependencies.

```sh
git clone https://github.com/ryan-hong/Zonefold.git
cd Zonefold
./build.command
```

The script runs the tests, generates the icon, builds the app for your Mac and verifies its local signature. Quit any running copy before rebuilding.

## First launch

1. Double-click Zonefold.app in Finder. Keep it in the project folder or move it to Applications before authorizing it.
2. Click Open Settings in Zonefold. Under Privacy & Security → Accessibility, turn on Zonefold. If it is missing, use the plus button and choose the app you opened.
3. Choose a display and click a preset. Hold Shift and drag a normal, resizable window by its title bar. Release the mouse over the highlighted zone before releasing Shift.

Right-click Zonefold in the Dock and choose Options → Keep in Dock to pin it. Closing the settings window leaves tiling active. Click the Dock icon to reopen or restore the window. Press Command-Comma to open settings while Zonefold is active. Use the split rectangle in the menu bar to change layouts, pause tiling, undo a snap or quit.

## Troubleshooting Shift-drag

Use Preview Zones in the menu bar to show the layout for two seconds on the selected display. Then try dragging a Finder window by its title bar. Zonefold's own settings window is excluded. The line under Preview Zones shows the version and the last drag result. If it reports missing Accessibility access after updating, remove the old Zonefold entry in System Settings, add the current app, then quit and reopen Zonefold.

## Controls

- Release Shift before the mouse to cancel. Hold Command in addition to Shift while crossing into another zone to span both.
- Choose Customize to start from a preset, or New layout to start with an empty screen. Select a zone, split it, then drag the dividers. Merge works for neighboring zones that form a rectangle. Save & apply assigns the layout to the selected display.
- Enable Number shortcuts to use Control + Option + 1 through 9 for the active display's numbered zones. Control + Option + 0 undoes the last snap. These shortcuts are off by default.
- Full-screen and fixed-size windows are excluded. Apps may enforce minimum window sizes. Use a larger zone if needed.

## Privacy

Zonefold uses macOS Accessibility to move and resize other apps' windows. Layouts and preferences stay on your Mac. The app has no analytics or network requests.

## License

Zonefold is free and open source under the [GNU General Public License, version 3 only](LICENSE) (`GPL-3.0-only`).

You can use, modify and share Zonefold. If you distribute a modified version, you must license it under GPLv3 and identify your changes. If you distribute a compiled app, you must also make the corresponding source available to recipients as described in the license.
