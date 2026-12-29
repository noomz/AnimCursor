import AnimCursorCore
import AnimCursorToys
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @ObservedObject var preferences: Preferences
    @ObservedObject var library: CharacterLibrary
    @ObservedObject var updates: Updates
    let renderer: ToyRenderer
    let canReplacePointer: Bool
    let add: ([URL]) -> Void

    var body: some View {
        TabView {
            CharactersTab(preferences: preferences, library: library, renderer: renderer, add: add)
                .tabItem { Label("Characters", systemImage: "face.smiling") }
            GeneralTab(preferences: preferences, updates: updates, canReplacePointer: canReplacePointer)
                .tabItem { Label("General", systemImage: "gearshape") }
        }
        .frame(width: 540, height: 560)
    }
}

private struct CharactersTab: View {
    @ObservedObject var preferences: Preferences
    @ObservedObject var library: CharacterLibrary
    let renderer: ToyRenderer
    let add: ([URL]) -> Void
    @State private var isPicking = false
    @State private var isTargeted = false

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 12) {
                    ForEach(library.entries) { entry in
                        Tile(entry: entry, renderer: renderer, look: preferences.look, isSelected: entry.id == preferences.characterID) {
                            preferences.characterID = entry.id
                        }
                        .contextMenu {
                            if case .pack(let pack) = entry {
                                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([pack.directory]) }
                                Button("Move to Trash", role: .destructive) { remove(entry, pack) }
                            }
                        }
                    }
                    addButton
                }
                .padding(16)
            }
            Divider()
            Form {
                Picker("Look", selection: $preferences.look) {
                    Text("Soft toy").tag(Look.softToy)
                    Text("Cartoon").tag(Look.cartoon)
                }
                .pickerStyle(.segmented)
                Picker("Bring a friend", selection: $preferences.friendID) {
                    Text("Nobody").tag(String?.none)
                    ForEach(library.entries) { Text($0.name).tag(String?.some($0.id)) }
                }
                Slider(value: $preferences.size, in: Preferences.sizes) { Text("Size") }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .frame(height: 160)
            Text("Drop a PNG, a GIF or an .animcursor folder anywhere here.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.bottom, 12)
        }
        .overlay {
            if isTargeted { RoundedRectangle(cornerRadius: 10).strokeBorder(Color.accentColor, lineWidth: 3).padding(4) }
        }
        .dropDestination(for: URL.self) { urls, _ in
            add(urls)
            return true
        } isTargeted: { isTargeted = $0 }
        .fileImporter(isPresented: $isPicking, allowedContentTypes: CharacterLibrary.importable, allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { add(urls) }
        }
    }

    private var addButton: some View {
        Button { isPicking = true } label: {
            VStack(spacing: 6) {
                Image(systemName: "plus").font(.title)
                Text("Add").font(.callout)
            }
            .frame(maxWidth: .infinity, minHeight: 124)
            .background(RoundedRectangle(cornerRadius: 14).strokeBorder(.tertiary, style: StrokeStyle(lineWidth: 1.5, dash: [5])))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
    }

    private func remove(_ entry: CharacterLibrary.Entry, _ pack: Pack) {
        do {
            try library.remove(pack)
            if preferences.characterID == entry.id { preferences.characterID = Preferences.defaultActor }
            if preferences.friendID == entry.id { preferences.friendID = nil }
        } catch {
            NSAlert(error: error).runModal()
        }
    }
}

private struct Tile: View {
    let entry: CharacterLibrary.Entry
    let renderer: ToyRenderer
    let look: Look
    let isSelected: Bool
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            VStack(spacing: 2) {
                Group {
                    switch entry {
                    case .toy(let toy): ToyPreview(toy: toy, look: look, renderer: renderer)
                    case .pack(let pack): SpritePreview(pack: pack)
                    }
                }
                .frame(width: 92, height: 92)
                Text(entry.name).font(.callout).lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 124)
            .background(RoundedRectangle(cornerRadius: 14).fill(isSelected ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.05)))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 2))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(entry.name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct SpritePreview: View {
    let pack: Pack
    @State private var sheet: SpriteSheet?

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { context in
            let time = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)
            if let sheet, let frame = sheet.cropped(sheet.cell(at: time, looping: true, yaw: .pi / 4)) {
                Image(decorative: frame, scale: 2).resizable().interpolation(.high).scaledToFit().padding(8)
            }
        }
        .task(id: pack) { sheet = try? SpriteSheet(pack.animation(for: .idle), in: pack.directory) }
    }
}

/// A live toy, standing still and looking around.
private struct ToyPreview: NSViewRepresentable {
    let toy: Toy
    let look: Look
    let renderer: ToyRenderer

    func makeNSView(context: Context) -> ToyPreviewView { ToyPreviewView(toy: toy, renderer: renderer) }
    func updateNSView(_ view: ToyPreviewView, context: Context) { view.look = look }
}

private final class ToyPreviewView: NSView {
    var look = Look.softToy
    private let toy: Toy
    private let renderer: ToyRenderer
    private let metal: CAMetalLayer
    private var link: CADisplayLink?
    private var scene = Scene(pointer: CGPoint(x: 1000, y: 1000))

    init(toy: Toy, renderer: ToyRenderer) {
        self.toy = toy
        self.renderer = renderer
        metal = renderer.makeLayer()
        super.init(frame: .zero)
        wantsLayer = true
        layer?.addSublayer(metal)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override func viewDidMoveToWindow() {
        link?.invalidate()
        link = window == nil ? nil : displayLink(target: self, selector: #selector(tick))
        link?.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: 30, preferred: 30)
        link?.add(to: .main, forMode: .common)
    }

    /// Clicks belong to the button around this view.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    @objc private func tick() {
        guard let window, window.occlusionState.contains(.visible) else { return }
        scene.update(pointer: CGPoint(x: 1000, y: 1000), clicked: false, gesture: nil, bounds: CGRect(x: 0, y: 0, width: 4000, height: 4000), dt: 1 / 30)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        metal.fit(side: bounds.width * 1.3, scale: window.backingScaleFactor)
        metal.position = CGPoint(x: bounds.midX, y: bounds.midY + 4)
        CATransaction.commit()
        var pose = Pose(scene.lead, shape: toy.shape)
        pose.yaw = 1.15
        pose.look.x = 0
        renderer.draw(toy, pose, look, on: metal)
    }
}

private struct GeneralTab: View {
    @ObservedObject var preferences: Preferences
    @ObservedObject var updates: Updates
    let canReplacePointer: Bool
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled
    @State private var canFindCaret = Caret.isAllowed

    var body: some View {
        Form {
            Section("Pointer") {
                Picker("The character", selection: $preferences.replacesPointer) {
                    Text("Replaces the pointer").tag(true)
                    Text("Walks beside the pointer").tag(false)
                }
                .disabled(!canReplacePointer)
                if canReplacePointer {
                    Toggle("Show a dot where clicks land", isOn: $preferences.showsDot)
                        .disabled(!preferences.replacesPointer)
                } else {
                    Text("This version of macOS does not let AnimCursor hide the pointer.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                Toggle("Leave paw prints", isOn: $preferences.leavesPawPrints)
                Picker("Falls asleep after", selection: $preferences.sleepAfter) {
                    Text("10 seconds").tag(10.0)
                    Text("30 seconds").tag(30.0)
                    Text("1 minute").tag(60.0)
                    Text("5 minutes").tag(300.0)
                }
            }
            Section("Typing") {
                Toggle(isOn: $preferences.watchesTyping) {
                    Text("Wake up when I type")
                    Text("AnimCursor only counts key presses. It never sees which keys.")
                }
                Toggle("Jump away from the text I type", isOn: $preferences.hopsOffText)
                    .disabled(!preferences.watchesTyping)
                if preferences.watchesTyping, !canFindCaret {
                    LabeledContent {
                        Button("Allow Access…") { Caret.requestAccess() }
                    } label: {
                        VStack(alignment: .leading) {
                            Text("The eyes follow the pointer for now. To follow the text cursor, AnimCursor needs Accessibility access.")
                            if Caret.isAddedByHand { Text("In System Settings, click + below the list and choose AnimCursor.") }
                        }
                        .font(.callout).foregroundStyle(.secondary)
                    }
                }
            }
            Section("App") {
                let isPointer = canReplacePointer && preferences.replacesPointer
                Toggle(isOn: isPointer ? .constant(true) : $preferences.showsInCaptures) {
                    Text("Show in screenshots and recordings")
                    Text(isPointer ? "Always on while the character replaces the pointer." : "Characters always hide while you choose a window or an area with the macOS screenshot tool.")
                }
                .disabled(isPointer)
                Toggle("Open at login", isOn: $opensAtLogin)
                    .onChange(of: opensAtLogin) { _, on in setLogin(on) }
                if updates.isAvailable {
                    Toggle("Check for updates automatically", isOn: $updates.checksAutomatically)
                }
            }
        }
        .formStyle(.grouped)
        .onReceive(Caret.accessChanges) { canFindCaret = Caret.isAllowed }
    }

    private func setLogin(_ on: Bool) {
        guard on != (SMAppService.mainApp.status == .enabled) else { return }
        do {
            try on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
        } catch {
            NSAlert(error: error).runModal()
        }
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }
}
