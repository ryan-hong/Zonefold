import SwiftUI
import ApplicationServices

final class Studio: ObservableObject {
    @Published var prefs: Preferences {
        didSet {
            if let data = try? JSONEncoder().encode(prefs) { UserDefaults.standard.set(data, forKey:"layouts.v1") }
            changed?()
        }
    }
    @Published var screens = NSScreen.screens
    @Published var display = NSScreen.screens.first?.zoneID ?? ""
    @Published var trusted = AXIsProcessTrusted()
    @Published var conflict = false
    @Published var paused = false { didSet { changed?() } }
    var changed: (() -> Void)?
    var active: Layout { prefs.layout(for:display) }

    init() {
        if let data = UserDefaults.standard.data(forKey:"layouts.v1"),
           var saved = try? JSONDecoder().decode(Preferences.self,from:data) {
            saved.custom = saved.custom.filter { $0.valid }
            prefs = saved
        } else { prefs = Preferences() }
    }
    func refresh() {
        screens = NSScreen.screens
        if !screens.contains(where:{ $0.zoneID == display }) { display = screens.first?.zoneID ?? "" }
        changed?()
    }
    func grant() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String:true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        if let url = URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
    func select(_ layout: Layout, on screen: String) { prefs.assignments[screen] = layout.id }
    func save(_ layout: Layout) {
        var copy = prefs
        if let i = copy.custom.firstIndex(where: { $0.id == layout.id }) { copy.custom[i] = layout }
        else { copy.custom.append(layout) }
        copy.assignments[display] = layout.id
        prefs = copy
    }
}

private let ocean = Color(red:0.055, green:0.42, blue:0.78)
private let sky = Color(red:0.27, green:0.81, blue:0.98)
private let ink = Color(red:0.055, green:0.112, blue:0.196)

private struct Miniature: View {
    let layout: Layout
    let active: Bool
    var body: some View {
        GeometryReader { geo in
            ForEach(Array(layout.zones.enumerated()),id: \.offset) { _, r in
                RoundedRectangle(cornerRadius:2)
                    .fill(active ? ocean : Color.secondary.opacity(0.7))
                    .frame(width:max(1, r.width*geo.size.width-2), height:max(1,r.height*geo.size.height-2))
                    .position(x:r.midX*geo.size.width, y:r.midY*geo.size.height)
            }
        }.frame(width:35,height:22)
    }
}

private struct CanvasView: View {
    @Binding var layout: Layout
    @Binding var selected: Int
    var editing: Bool
    var beforeChange: (Layout) -> Void
    @State private var dragStart: Layout?
    @State private var hover: Int?
    @State private var handle: Int?

    var body: some View {
        GeometryReader { g in
            ZStack(alignment:.topLeading) {
                ForEach(Array(layout.zones.enumerated()), id:\.offset) { i, r in
                    let active = editing ? selected == i : (hover ?? 0) == i
                    let w = g.size.width*r.width
                    let h = g.size.height*r.height
                    let fontSize: CGFloat = min(19, h * 0.31, w * 0.3)
                    let badgeSize: CGFloat = min(36, h * 0.58, w * 0.7)
                    ZStack {
                        RoundedRectangle(cornerRadius:10)
                            .fill(active ? sky.opacity(0.27) : Color.white.opacity(0.085))
                        RoundedRectangle(cornerRadius:10)
                            .strokeBorder(active ? sky : Color.white.opacity(0.24),lineWidth:active ? 2 : 1)
                        VStack(spacing:5) {
                            Text(String(i+1))
                                .font(.system(size:fontSize,weight:.semibold,design:.rounded))
                                .foregroundStyle(active ? ink : Color.white)
                                .frame(width:badgeSize,height:badgeSize)
                                .background(active ? sky : Color.white.opacity(0.13),in:RoundedRectangle(cornerRadius:10))
                            if h > 91 && w > 96 {
                                Text("\(Int((r.width*100).rounded()))% × \(Int((r.height*100).rounded()))%")
                                    .font(.system(size:11, weight:.medium)).monospacedDigit()
                                    .foregroundStyle(Color.white.opacity(0.77))
                            }
                        }
                    }
                    .frame(width:max(1,w-8),height:max(1,h-8))
                    .position(x:r.midX*g.size.width,y:r.midY*g.size.height)
                    .onTapGesture { if editing { selected = i } }
                    .onHover { if $0 { hover = i } else if hover == i { hover = nil } }
                    .accessibilityLabel("Zone \(i+1)")
                }
                if editing {
                    ForEach((dragStart ?? layout).seams) { s in
                        let v = s.vertical
                        let mid = (s.end+s.start)/2
                        let distance = (s.end-s.start)*(v ? g.size.height : g.size.width)
                        let current = layout.seams.first { $0.id == s.id } ?? s
                        // Offset crossing handles slightly so both stay reachable.
                        let shift: CGFloat = v ? 0.08 : -0.08
                        let grip = mid + (s.end-s.start)*shift
                        Capsule().fill(handle == s.id ? sky : Color.white.opacity(0.85))
                            .frame(width:v ? 4: min(28,distance*0.5),height:v ? min(28,distance*0.5):4)
                            .frame(width:v ? 14:distance*0.96,height:v ? distance*0.96:14)
                            .contentShape(Rectangle())
                            .position(x:(v ? current.edge:grip)*g.size.width,y:(v ? grip:current.edge)*g.size.height)
                            .onHover { inside in
                                if inside { handle = s.id; (v ? NSCursor.resizeLeftRight : NSCursor.resizeUpDown).set() }
                                else if handle == s.id { handle = nil; NSCursor.arrow.set() }
                            }
                            .gesture(DragGesture(minimumDistance:1,coordinateSpace:.named("zones")).onChanged { event in
                                if dragStart == nil { dragStart = layout; beforeChange(layout) }
                                guard var trial = dragStart else { return }
                                let delta = v ? event.translation.width/g.size.width : event.translation.height/g.size.height
                                trial.move(s,to:((s.edge+delta)*100).rounded()/100)
                                if trial.valid { layout = trial }
                            }.onEnded { _ in dragStart = nil })
                    }
                }
            }.coordinateSpace(.named("zones"))
        }
        .padding(9)
        .background(LinearGradient(colors:[ink,Color(red:0.08,green:0.18,blue:0.27)],
                                   startPoint:.bottomTrailing,endPoint:.topLeading),in:RoundedRectangle(cornerRadius:18))
    }
}

struct StudioView: View {
    @ObservedObject var model: Studio
    @State private var draft = Layout.presets[0]
    @State private var editing = false
    @State private var selected = 0
    @State private var history = [Layout]()
    @State private var removing = false

    private func start(copy: Bool, blank: Bool = false) {
        draft = blank ? Layout.presets.last! : model.active
        if copy {
            draft.id = UUID().uuidString
            draft.name = blank ? "Layout \(model.prefs.custom.count+1)" : draft.name + " copy"
        }
        selected = 0
        history = []
        editing = true
    }
    private func split(_ vertical: Bool) {
        var next = draft
        if let i = next.split(selected,vertical:vertical) {
            history.append(draft); draft = next; selected = i
        }
    }

    private var sidebar: some View {
        VStack(alignment:.leading,spacing:13) {
            HStack(spacing:9) {
                Image(systemName:"rectangle.split.2x1.fill").font(.title2).foregroundStyle(ocean)
                Text("Zonefold").font(.system(size:19,weight:.bold,design:.rounded))
            }.padding(.leading,9).padding(.top,6)
            ScrollView {
                VStack(alignment:.leading,spacing:3) {
                    heading("Presets")
                    ForEach(Layout.presets) { row($0) }
                    heading("My layouts").padding(.top,9)
                    ForEach(model.prefs.custom) { row($0) }
                    Button { start(copy:true,blank:true) } label: {
                        Label("New layout",systemImage:"plus.circle").foregroundStyle(.tint)
                            .frame(maxWidth:.infinity,alignment:.leading).padding(10).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }
        }.padding(12).frame(width:210).background(.thinMaterial).disabled(editing)
    }
    private func heading(_ title: String) -> some View {
        Text(title).foregroundStyle(.secondary).font(.system(size:12,weight:.semibold))
            .padding(.leading,9).padding(.bottom,4)
    }
    private func row(_ l: Layout) -> some View {
        let active = model.active.id == l.id
        return Button { model.select(l,on:model.display) } label: {
            HStack(spacing:10) {
                Miniature(layout:l,active:active)
                Text(l.name).fontWeight(active ? .semibold : .regular).lineLimit(1)
                Spacer(minLength:1)
                if active { Image(systemName:"checkmark").font(.caption.bold()).foregroundStyle(.tint) }
            }.padding(.horizontal,9).frame(height:38)
                .background(active ? ocean.opacity(0.15) : .clear,in:RoundedRectangle(cornerRadius:8))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).help(l.name)
    }
    private var settings: some View {
        VStack(spacing:12) {
            HStack {
                Picker("Hold while dragging",selection:$model.prefs.trigger) {
                    ForEach(Trigger.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented).frame(maxWidth:385)
                Spacer()
            }
            HStack {
                Text("Window gap")
                Slider(value:$model.prefs.gap,in:0...32,step:1).frame(width:168)
                Text("\(Int(model.prefs.gap)) pt").foregroundStyle(.secondary).monospacedDigit()
                Spacer()
                Toggle("Number shortcuts",isOn:$model.prefs.shortcuts).toggleStyle(.switch).controlSize(.small)
            }
            HStack {
                Text(model.conflict ? "A shortcut is already in use. Number shortcuts are inactive." :
                      "⌃⌥ 1–9 tiles the active window by zone number.  ⌃⌥ 0 undoes the last snap.")
                    .font(.caption).foregroundStyle(model.conflict ? Color.orange : Color.secondary)
                Spacer()
            }
        }
    }

    private var editControls: some View {
        VStack(alignment:.leading,spacing:16) {
            HStack {
                Button { split(true) } label: { Label("Split vertically",systemImage:"rectangle.split.2x1") }
                    .disabled(draft.zones.count >= Layout.limit || draft.zones[selected].width < Layout.minimum*2)
                Button { split(false) } label: { Label("Split horizontally",systemImage:"rectangle.split.1x2") }
                    .disabled(draft.zones.count >= Layout.limit || draft.zones[selected].height < Layout.minimum*2)
                let neighbors = draft.zones.indices.filter { draft.canMerge(selected,$0) }
                Menu("Merge with") {
                    ForEach(neighbors,id:\.self) { i in
                        Button("Zone \(i+1)") {
                            history.append(draft)
                            selected = draft.merge(selected,i) ?? 0
                        }
                    }
                }.fixedSize().disabled(neighbors.isEmpty)
                Spacer()
                Button {
                    guard let last = history.popLast() else { return }
                    selected = 0
                    draft.zones = last.zones
                } label: { Image(systemName:"arrow.uturn.backward") }.disabled(history.isEmpty).help("Undo edit")
            }
            Text("Select a zone to split or merge it. Drag a divider to resize the zones on either side.")
                .foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancel") { editing = false }.keyboardShortcut(.cancelAction)
                Button("Save & apply") {
                    draft.name = String(draft.name.trimmingCharacters(in:.whitespacesAndNewlines).prefix(48))
                    draft.sortZones()
                    model.save(draft)
                    editing = false
                }.keyboardShortcut(.defaultAction).disabled(draft.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || !draft.valid)
            }
        }
    }
    private var banner: some View {
        HStack(spacing:10) {
            Image(systemName:model.trusted ? "pause.circle" : "accessibility").font(.title2)
            Text(model.trusted ? "Window tiling is paused." : "Allow Zonefold in Accessibility so it can move and resize windows.")
                .fixedSize(horizontal:false,vertical:true)
            Spacer()
            Button(model.trusted ? "Resume" : "Open Settings") {
                if model.trusted { model.paused = false } else { model.grant() }
            }
        }.padding(12).background(ocean.opacity(0.11),in:RoundedRectangle(cornerRadius:10))
    }

    var body: some View {
        HStack(spacing:0) {
            sidebar
            Divider()
            VStack(alignment:.leading,spacing:15) {
                HStack {
                    Image(systemName:"display").foregroundStyle(.secondary)
                    Picker("Display",selection:$model.display) {
                        ForEach(Array(model.screens.enumerated()),id:\.element.zoneID) { i,screen in
                            Text("\(i+1) · \(screen.localizedName)").tag(screen.zoneID)
                        }
                    }.labelsHidden().fixedSize().disabled(editing)
                    Spacer()
                    if model.trusted && !model.paused {
                        Circle().fill(.green).frame(width:7,height:7)
                        Text("Active").foregroundStyle(.secondary).font(.caption)
                    }
                }
                if !model.trusted || model.paused { banner }
                HStack {
                    if editing {
                        TextField("Layout name",text:$draft.name).font(.title2.weight(.semibold))
                        Spacer()
                        Text("\(draft.zones.count) of 9 zones").foregroundStyle(.secondary)
                    } else {
                        Text(model.active.name).font(.system(size:23,weight:.bold,design:.rounded)).lineLimit(1)
                        Spacer()
                        if model.prefs.custom.contains(where: { $0.id == model.active.id }) {
                            Button("Edit") { start(copy:false) }
                            Menu {
                                Button("Duplicate") { start(copy:true) }
                                Button("Delete…",role:.destructive) { removing = true }
                            } label: { Image(systemName:"ellipsis.circle") }.fixedSize()
                        } else { Button("Customize") { start(copy:true) } }
                    }
                }.frame(height:30)
                CanvasView(layout:editing ? $draft : .constant(model.active),selected:$selected,editing:editing) { history.append($0) }
                    .frame(minHeight:194,maxHeight:.infinity)
                if editing { editControls }
                else {
                    VStack(alignment:.leading,spacing:4) {
                        Text("Hold \(model.prefs.trigger.rawValue) and drag a window by its title bar.").fontWeight(.semibold)
                        Text("Release the mouse to snap. Add ⌘ to span zones, or let go of \(model.prefs.trigger.rawValue) to cancel.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    Divider()
                    settings
                }
            }.padding(.horizontal,25).padding(.vertical,19)
        }.tint(ocean).frame(minWidth:804,minHeight:570)
            .background(Color(nsColor:.windowBackgroundColor))
            .alert("Delete this layout?",isPresented:$removing) {
                Button("Delete",role:.destructive) { model.prefs.remove(model.active.id) }
                Button("Cancel",role:.cancel) {}
            } message: { Text("Displays using this layout will switch to Halves.") }
    }
}
