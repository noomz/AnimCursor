import AnimCursorCore
import AnimCursorToys
import AppKit
import Combine
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let preferences = Preferences()
    private let library = CharacterLibrary()
    private let updates = Updates()
    private let pointer = SystemPointer()
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var renderer: ToyRenderer?
    private var overlay: Overlay?
    private var shown: (lead: String, friend: String?) = ("", nil)
    private var settings: NSWindow?
    private var subscriptions: Set<AnyCancellable> = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem.button?.image = NSImage(systemSymbolName: "cursorarrow.motionlines", accessibilityDescription: "AnimCursor")
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        do {
            let renderer = try ToyRenderer()
            self.renderer = renderer
            let lead = actor(preferences.characterID) ?? .toy(.mochi)
            shown = (preferences.characterID, preferences.friendID)
            overlay = Overlay(lead: lead, friend: preferences.friendID.flatMap(actor), style: style,
                              sleepAfter: preferences.sleepAfter, watchesTyping: preferences.watchesTyping, renderer: renderer, pointer: pointer)
            overlay?.start()
        } catch {
            show(PackError("AnimCursor needs a Mac with Metal graphics. \(error.localizedDescription)"))
            return NSApp.terminate(nil)
        }

        // @Published sends before the value changes, so read it on the next turn.
        preferences.objectWillChange.receive(on: RunLoop.main).sink { [weak self] in
            MainActor.assumeIsolated { self?.apply() }
        }.store(in: &subscriptions)
    }

    func applicationWillTerminate(_ notification: Notification) { overlay?.stop() }

    func application(_ application: NSApplication, open urls: [URL]) { add(urls) }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        openSettings()
        return false
    }

    private var style: Overlay.Style {
        .init(look: preferences.look, size: preferences.size, replacesPointer: preferences.replacesPointer, showsDot: preferences.showsDot,
              leavesPawPrints: preferences.leavesPawPrints,
              hopsOffText: preferences.hopsOffText,
              showsInCaptures: preferences.showsInCaptures)
    }

    private func apply() {
        guard let overlay else { return }
        if shown.lead != preferences.characterID, let lead = actor(preferences.characterID) { overlay.setLead(lead) }
        if shown.friend != preferences.friendID { overlay.setFriend(preferences.friendID.flatMap(actor)) }
        shown = (preferences.characterID, preferences.friendID)
        if overlay.style != style { overlay.style = style }
        if overlay.sleepAfter != preferences.sleepAfter { overlay.sleepAfter = preferences.sleepAfter }
        if overlay.watchesTyping != preferences.watchesTyping { overlay.watchesTyping = preferences.watchesTyping }
        if preferences.isPaused { overlay.stop() } else { overlay.start() }
        statusItem.button?.appearsDisabled = preferences.isPaused
    }

    private func actor(_ id: String) -> Actor? {
        do { return try library.actor(id: id) } catch {
            show(error)
            return nil
        }
    }

    private func add(_ urls: [URL]) {
        for url in urls {
            do {
                let id = try library.add(url)
                shown.lead = "" // Load the new copy even when this character is already showing.
                preferences.characterID = id
            } catch {
                show(error)
            }
        }
    }

    private func show(_ error: Error) {
        NSApp.activate()
        NSAlert(error: error).runModal()
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        library.reload()
        menu.removeAllItems()
        menu.addItem(item(preferences.isPaused ? "Resume" : "Pause", #selector(togglePause)))
        let yarn = item(overlay?.hasYarn == true ? "Put Yarn Away" : "Throw Yarn Ball", #selector(toggleYarn))
        yarn.isEnabled = !preferences.isPaused
        menu.autoenablesItems = false
        menu.addItem(yarn)
        menu.addItem(.separator())
        menu.addItem(submenu("Character", choices(#selector(chooseCharacter), current: preferences.characterID)))
        let none = item("Nobody", #selector(chooseFriend))
        none.state = preferences.friendID == nil ? .on : .off
        menu.addItem(submenu("Friend", [none, .separator()] + choices(#selector(chooseFriend), current: preferences.friendID)))
        menu.addItem(.separator())
        menu.addItem(item("Settings…", #selector(openSettings), key: ","))
        if updates.isAvailable { menu.addItem(item("Check for Updates…", #selector(checkForUpdates))) }
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit AnimCursor", action: #selector(NSApplication.terminate), keyEquivalent: "q"))
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    private func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = NSMenu()
        item.submenu?.items = items
        return item
    }

    private func choices(_ action: Selector, current: String?) -> [NSMenuItem] {
        library.entries.map { entry in
            let choice = item(entry.name, action)
            choice.representedObject = entry.id
            choice.state = entry.id == current ? .on : .off
            return choice
        }
    }

    @objc private func togglePause() { preferences.isPaused.toggle() }
    @objc private func toggleYarn() { overlay?.toggleYarn() }
    @objc private func chooseFriend(_ sender: NSMenuItem) { preferences.friendID = sender.representedObject as? String }
    @objc private func checkForUpdates() { updates.check() }

    @objc private func chooseCharacter(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? String { preferences.characterID = id }
    }

    @objc private func openSettings() {
        guard let renderer else { return }
        if settings == nil {
            let view = SettingsView(preferences: preferences, library: library, updates: updates, renderer: renderer,
                                    canReplacePointer: pointer.isSupported) { [weak self] in self?.add($0) }
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.title = "AnimCursor"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            settings = window
        }
        NSApp.activate()
        settings?.makeKeyAndOrderFront(nil)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
// Never visible, but it makes the usual shortcuts work in the settings window.
let mainMenu = NSMenu(), windowItem = NSMenuItem(), windowMenu = NSMenu(title: "Window")
windowMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose), keyEquivalent: "w")
windowItem.submenu = windowMenu
mainMenu.addItem(windowItem)
app.mainMenu = mainMenu
app.run()
