import SwiftUI
import ApplicationServices

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let studio = Studio()
    private let keys = HotKeys()
    private lazy var tiling = Tiling()
    private var status: NSStatusItem!
    private var editor: NSWindow?
    private var polling: Timer?
    private var canUndo = false
    private var keyCount = -1

    func applicationDidFinishLaunching(_ note: Notification) {
        status = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        status.button?.image = NSImage(systemSymbolName:"rectangle.split.2x1",accessibilityDescription:"Zonefold")
        status.button?.toolTip = "Zonefold"
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        status.menu = menu
        studio.changed = { [weak self] in self?.synchronize() }
        tiling.windows.historyChanged = { [weak self] available in self?.canUndo = available }
        keys.action = { [weak self] number in self?.tiling.shortcut(number) }
        synchronize()
        polling = Timer.scheduledTimer(withTimeInterval:1.5,repeats:true) { [weak self] _ in
            guard let self else { return }
            let trusted = AXIsProcessTrusted()
            if trusted != self.studio.trusted {
                self.studio.trusted = trusted
                self.synchronize()
            }
        }
        openStudio()
    }
    func applicationDidChangeScreenParameters(_ note: Notification) { studio.refresh() }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openStudio()
        return false
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    private func synchronize() {
        let enabled = studio.trusted && !studio.paused
        tiling.preferences = studio.prefs
        tiling.listen(enabled)
        let maxZones = studio.screens.map { studio.prefs.layout(for:$0.zoneID).zones.count }.max() ?? 0
        let count = enabled && studio.prefs.shortcuts ? maxZones : 0
        if count != keyCount {
            keyCount = count
            let ok = keys.configure(count)
            if studio.conflict == ok { DispatchQueue.main.async { self.studio.conflict = !ok } }
        }
        status?.button?.appearsDisabled = !enabled
    }
    @objc func openStudio() {
        if editor == nil {
            let view = NSHostingView(rootView:StudioView(model:studio))
            let win = NSWindow(contentRect:NSRect(x:0,y:0,width:872,height:630),
                               styleMask:[.titled,.closable,.resizable,.miniaturizable],backing:.buffered,defer:false)
            win.isReleasedWhenClosed = false
            win.title = "Zonefold"
            win.contentView = view
            win.contentMinSize = NSSize(width:804,height:570)
            win.setContentSize(NSSize(width:872,height:630))
            win.center()
            win.setFrameAutosaveName("Zonefold Studio")
            editor = win
        }
        if editor?.isMiniaturized == true { editor?.deminiaturize(nil) }
        NSApp.activate()
        editor?.makeKeyAndOrderFront(nil)
    }
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func item(_ title: String, _ action: Selector?, _ symbol: String? = nil) -> NSMenuItem {
            let it = menu.addItem(withTitle:title,action:action,keyEquivalent:"")
            it.target = self
            if let symbol { it.image = NSImage(systemSymbolName:symbol,accessibilityDescription:nil) }
            return it
        }
        _ = item("Layouts & Settings…",#selector(openStudio),"slider.horizontal.3")
        if !studio.trusted { _ = item("Allow Accessibility…",#selector(grant),"accessibility") }
        _ = item("Preview Zones",#selector(previewZones),"rectangle.dashed")
        let state = !studio.trusted ? "Accessibility access required" : studio.paused ? "Paused" : tiling.status
        let version = Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? ""
        item(version + " · " + state,nil).isEnabled = false
        menu.addItem(.separator())
        for (index,screen) in studio.screens.enumerated() {
            let label = item("\(index+1) · \(screen.localizedName)",nil)
            label.isEnabled = false
            let id = screen.zoneID
            let active = studio.prefs.layout(for:id)
            let parent = item(active.name,nil,"display")
            let sub = NSMenu()
            for layout in studio.prefs.all {
                let row = sub.addItem(withTitle:layout.name,action:#selector(selectLayout(_:)),keyEquivalent:"")
                row.target = self
                row.representedObject = [id,layout.id]
                row.state = layout.id == active.id ? .on : .off
            }
            parent.submenu = sub
        }
        menu.addItem(.separator())
        item("Undo Last Snap",#selector(undo),"arrow.uturn.backward").isEnabled = canUndo && studio.trusted
        _ = item(studio.paused ? "Resume Tiling" : "Pause Tiling",#selector(pause),studio.paused ? "play":"pause")
        menu.addItem(.separator())
        _ = item("Quit Zonefold",#selector(quit),"power")
    }
    @objc private func previewZones() {
        let screen = studio.screens.first { $0.zoneID == studio.display } ?? NSScreen.main
        if let screen { tiling.preview(on:screen) }
    }
    @objc private func grant() { studio.grant() }
    @objc private func pause() { studio.paused.toggle() }
    @objc private func undo() { tiling.windows.undo() }
    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func selectLayout(_ sender:NSMenuItem) {
        guard let pair = sender.representedObject as? [String],pair.count == 2 else { return }
        studio.display = pair[0]
        studio.prefs.assignments[pair[0]] = pair[1]
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
let bar = NSMenu()
let appMenu = NSMenu(title:"Zonefold")
appMenu.addItem(withTitle:"About Zonefold",action:#selector(NSApplication.orderFrontStandardAboutPanel(_:)),keyEquivalent:"")
appMenu.addItem(.separator())
appMenu.addItem(withTitle:"Layouts & Settings…",action:#selector(AppDelegate.openStudio),keyEquivalent:",").target = delegate
appMenu.addItem(.separator())
appMenu.addItem(withTitle:"Hide Zonefold",action:#selector(NSApplication.hide(_:)),keyEquivalent:"h")
appMenu.addItem(withTitle:"Hide Others",action:#selector(NSApplication.hideOtherApplications(_:)),keyEquivalent:"h").keyEquivalentModifierMask = [.command,.option]
appMenu.addItem(withTitle:"Show All",action:#selector(NSApplication.unhideAllApplications(_:)),keyEquivalent:"")
appMenu.addItem(.separator())
appMenu.addItem(withTitle:"Quit Zonefold",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
let appMenuEntry = NSMenuItem(); bar.addItem(appMenuEntry); appMenuEntry.submenu = appMenu
let edit = NSMenu(title:"Edit")
for (title,key,sel) in [("Undo","z","undo:"),("Cut","x","cut:"),("Copy","c","copy:"),("Paste","v","paste:"),("Select All","a","selectAll:")] {
    edit.addItem(withTitle:title,action:NSSelectorFromString(sel),keyEquivalent:key)
}
let editEntry = NSMenuItem(); bar.addItem(editEntry); editEntry.submenu = edit
let winMenu = NSMenu(title:"Window")
winMenu.addItem(withTitle:"Minimize",action:#selector(NSWindow.performMiniaturize(_:)),keyEquivalent:"m")
winMenu.addItem(withTitle:"Zoom",action:#selector(NSWindow.performZoom(_:)),keyEquivalent:"")
winMenu.addItem(withTitle:"Close",action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
let winMenuEntry = NSMenuItem(); bar.addItem(winMenuEntry); winMenuEntry.submenu = winMenu
app.mainMenu = bar
app.windowsMenu = winMenu
app.run()
