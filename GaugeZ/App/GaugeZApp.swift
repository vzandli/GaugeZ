import AppKit
import Combine
import SwiftUI

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = UsageStore()
    let updateManager = UpdateManager()

    private var edgePanelControllers: [EdgePanelController] = []
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private var usageWindow: NSWindow?
    private var settingsObserver: NSObjectProtocol?
    private var whatsNew: WhatsNewWindowController?
    private var cancellables = Set<AnyCancellable>()
    /// Gaugedock: the pill beside the Dock. Only while its setting is on.
    private var gaugedock: GaugedockController?

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Applied here, not from the Info.plist alone: the user's presence choice can make this
        // a regular app with a Dock tile, and the call overrides `LSUIElement` either way.
        applyPresence(store.appPresence)
        store.$appPresence
            .dropFirst()
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] presence in self?.applyPresence(presence) }
            .store(in: &cancellables)
        store.$appLanguage
            .dropFirst()
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.configureMainMenu()
                if self.statusItem != nil {
                    self.statusItem?.menu = self.makeMenu()
                }
            }
            .store(in: &cancellables)

        store.$displayMode.dropFirst().removeDuplicates().receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.updateQuietPlace() }.store(in: &cancellables)
        rebuildPanels()
        applyGaugedock()
        store.$gaugedockEnabled.dropFirst().removeDuplicates().receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.applyGaugedock() }.store(in: &cancellables)
        // The accounts it follows are the Claude accounts switched on in Providers.
        store.$enabledProviders.dropFirst().removeDuplicates().receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.applyGaugedock() }.store(in: &cancellables)
        store.$selectedDisplayID.dropFirst().removeDuplicates().receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.rebuildPanels() }.store(in: &cancellables)
        // Each controller already repositions itself on this notification. Tearing the panels
        // down is only needed when a display joins or leaves an all-displays setup; otherwise a
        // resolution change or display sleep would drop hover state and any pinned card.
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, self.store.selectedDisplayID == "all",
                      self.panelDisplayIDs != Self.currentDisplayIDs else { return }
                self.rebuildPanels()
            }
            .store(in: &cancellables)
        configureMainMenu()
        // The readings follow every change to the store, a beat later so a refresh of several
        // providers redraws the item once; the store's own clock ticks the countdowns.
        store.objectWillChange
            .debounce(for: .milliseconds(300), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in self?.updateStatusReadings() }
            .store(in: &cancellables)
        settingsObserver = NotificationCenter.default.addObserver(
            forName: .gaugezOpenSettings, object: nil, queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in self.openSettings() }
        }
        store.refresh()
        if store.isPreview {
            // Debug aid: GAUGEZ_DEBUG_WHATSNEW=1 shows this version's notes in preview mode.
            if ProcessInfo.processInfo.environment["GAUGEZ_DEBUG_WHATSNEW"] != nil,
               let note = ReleaseNotes.note(for: Self.marketingVersion) ?? ReleaseNotes.all.first {
                let controller = WhatsNewWindowController(version: note.version, defaults: UserDefaults(suiteName: "GaugeZ.preview")!)
                whatsNew = controller
                controller.showIfNeeded()
                if let window = NSApp.windows.first(where: { $0.title == "What's New in GaugeZ" }) { debugSnapshot(of: window, name: "whats-new") }
            }
            return
        }

        // What changed, once per version. A fresh install gets the introduction instead, and is
        // recorded as having seen this version so the notes do not appear on its second launch.
        let whatsNew = WhatsNewWindowController(version: Self.marketingVersion)
        self.whatsNew = whatsNew
        let firstLaunch = !UserDefaults.standard.bool(forKey: "hasSeenIntroduction") && whatsNew.lastSeenVersion == nil
        if firstLaunch {
            whatsNew.markSeen()
            openSettingsWindow()
        } else if !whatsNew.showIfNeeded(), !UserDefaults.standard.bool(forKey: "hasSeenIntroduction") {
            openSettingsWindow()
        }
    }

    /// Shows or takes away Gaugedock to match its setting, following the Claude accounts that
    /// are switched on.
    private func applyGaugedock() {
        guard store.gaugedockEnabled else {
            gaugedock?.close()
            gaugedock = nil
            return
        }
        if gaugedock == nil { gaugedock = GaugedockController(store: store) }
        let profiles: [ClaudeProfile]
        if let home = GaugedockController.debugHome {
            profiles = [ClaudeProfile(home: home)]
        } else if store.isPreview {
            // Preview data never reads this Mac's real sessions.
            profiles = []
        } else {
            profiles = store.visibleProviders.filter { $0.kind == .claude }.map { ClaudeProfile(provider: $0) }
        }
        gaugedock?.watch(profiles)
    }

    /// The displays the current panels were built for, so a screen-parameter change that
    /// leaves the set unchanged does not rebuild anything.
    private var panelDisplayIDs: Set<String> = []

    private static var currentDisplayIDs: Set<String> {
        Set(NSScreen.screens.map { DisplayChoice.identifier(for: $0) })
    }

    private func rebuildPanels() {
        for panel in edgePanelControllers { panel.close() }
        panelDisplayIDs = Self.currentDisplayIDs
        let ids: [String?] = store.selectedDisplayID == "all"
            ? NSScreen.screens.map { DisplayChoice.identifier(for: $0) } : [nil]
        edgePanelControllers = ids.map { EdgePanelController(store: store, updates: updateManager, displayID: $0) }
        for panel in edgePanelControllers { panel.show() }
    }

    @objc private func refreshProvider(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let provider = ProviderID(rawValue: raw) else { return }
        store.retry(provider)
    }

    static var marketingVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    /// Closing Settings must not take the rail with it, which is the default for a Dock app.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// The way back in when there is no Dock tile and no menu bar item: opening GaugeZ again
    /// from Applications or Spotlight while it is running lands here.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        openSettingsWindow()
        return true
    }

    private func applyPresence(_ presence: AppPresence) {
        NSApp.setActivationPolicy(presence.activationPolicy)
        if presence.wantsStatusItem {
            if statusItem == nil { configureStatusItem() }
        } else if let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }
        updateQuietPlace()
    }

    /// A scheduled update is announced quietly — on the rail and in the menu — whenever there
    /// is somewhere to announce it; with neither, Sparkle's own alert is let through.
    private func updateQuietPlace() {
        updateManager.hasMenuBarPresence = store.appPresence.wantsStatusItem || store.displayMode != .hidden
    }

    func applicationWillTerminate(_ notification: Notification) {
        statusItem = nil
        AntigravityStandaloneServer.shared.stop()
        if let settingsObserver {
            NotificationCenter.default.removeObserver(settingsObserver)
        }
    }

    @objc private func toggleNotch() {
        let expand = !edgePanelControllers.contains(where: \.isExpanded)
        for panel in edgePanelControllers { panel.setVisibility(expand) }
    }

    @objc private func refreshUsage() {
        store.refresh()
    }

    @objc private func checkForUpdates() {
        updateManager.checkForUpdates()
    }

    /// The SwiftUI Settings scene can only be opened from a SettingsLink, so GaugeZ hosts its
    /// settings in an ordinary window it can open from the menu bar and the edge panel.
    @objc func openSettings() {
        openSettingsWindow()
    }

    @objc func openSettingsWindow() {
        store.updateSystemSettings()
        let window = settingsWindow ?? makeSettingsWindow()
        settingsWindow = window
        window.center()
        present(window)
        debugSnapshot(of: window)
    }

    /// Brings one of GaugeZ's windows in front of every other app's windows. As an accessory
    /// (menu bar) app the process is rarely active, and since macOS 14 activation is cooperative:
    /// `makeKeyAndOrderFront` alone leaves the window behind the previously active app. Activate
    /// first, handing focus over from the current front app, then order the window in regardless.
    private func present(_ window: NSWindow) {
        window.collectionBehavior.insert(.moveToActiveSpace)
        if #available(macOS 14.0, *) {
            if let front = NSWorkspace.shared.frontmostApplication, front != .current {
                NSRunningApplication.current.activate(from: front, options: [.activateIgnoringOtherApps])
            } else {
                NSApp.activate()
            }
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    /// Debug aid: with GAUGEZ_DEBUG_SNAPSHOTS set, renders the settings window to a PNG.
    private func debugSnapshot(of window: NSWindow, name: String = "settings-window") {
        guard let directory = ProcessInfo.processInfo.environment["GAUGEZ_DEBUG_SNAPSHOTS"] else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(700))
            guard let view = window.contentView,
                  let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
            view.cacheDisplay(in: view.bounds, to: rep)
            guard let data = rep.representation(using: .png, properties: [:]) else { return }
            try? data.write(to: URL(fileURLWithPath: directory).appendingPathComponent("\(name).png"))
        }
    }

    @objc private func openUsage() {
        let rootView = UsageOverviewView(store: store).environment(\.locale, store.effectiveLocale)
        let window = usageWindow ?? NSWindow(contentViewController: NSHostingController(rootView: rootView))
        usageWindow = window
        window.title = String(localized: "GaugeZ Usage", bundle: .language)
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.isReleasedWhenClosed = false
        window.setContentSize(NSSize(width: 440, height: 620))
        window.center()
        present(window)
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    private func makeSettingsWindow() -> NSWindow {
        let rootView = SettingsView(store: store, updateManager: updateManager).environment(\.locale, store.effectiveLocale)
        let hosting = NSHostingController(rootView: rootView)
        let window = NSWindow(contentViewController: hosting)
        window.title = String(localized: "GaugeZ Settings", bundle: .language)
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.setContentSize(NSSize(width: 980, height: 680))
        window.minSize = NSSize(width: 900, height: 560)
        window.backgroundColor = NSColor(red: 0.048, green: 0.055, blue: 0.071, alpha: 1)
        return window
    }

    private func configureStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.menu = makeMenu()
        statusItem = item
        shownReadings = []
        updateStatusReadings()
    }

    private var statusIcon: NSImage? {
        let image = NSImage(named: "GaugeZMenuBar")
            ?? NSImage(systemSymbolName: "gauge.with.dots.needle.67percent", accessibilityDescription: "GaugeZ")
        image?.isTemplate = true
        image?.size = NSSize(width: 18, height: 18)
        return image
    }

    private var shownReadings: [MenuBarReadings.Reading] = []

    /// The chosen accounts' readings in place of the icon, or the icon when none are chosen.
    private func updateStatusReadings() {
        guard let item = statusItem, let button = item.button else { return }
        let readings = MenuBarReadings.readings(for: store.menuBarProviders, store: store)
        guard readings != shownReadings || button.image == nil else { return }
        shownReadings = readings
        if let image = MenuBarReadings.image(for: readings) {
            item.length = NSStatusItem.variableLength
            button.image = image
            button.imageScaling = .scaleNone
            button.setAccessibilityLabel(readings.map { "\($0.provider.displayName) \($0.text)" }.joined(separator: ", "))
            // Debug aid: with GAUGEZ_DEBUG_SNAPSHOTS set, the drawn readings land beside the panel shots.
            if let directory = ProcessInfo.processInfo.environment["GAUGEZ_DEBUG_SNAPSHOTS"],
               let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
               let png = rep.representation(using: .png, properties: [:]) {
                try? png.write(to: URL(fileURLWithPath: directory).appendingPathComponent("menubar.png"))
            }
        } else {
            item.length = NSStatusItem.squareLength
            button.image = statusIcon
            button.imageScaling = .scaleProportionallyDown
            button.setAccessibilityLabel("GaugeZ")
        }
    }

    /// Status-item shortcuts alone only work while that menu is open. A main menu makes Usage,
    /// Refresh, Settings, and Quit reachable in the regular windows, and is the app menu when
    /// GaugeZ shows a Dock tile.
    private func configureMainMenu() {
        let mainMenu = NSMenu()
        let appMenu = NSMenuItem(title: "GaugeZ", action: nil, keyEquivalent: "")
        appMenu.submenu = makeMenu()
        mainMenu.addItem(appMenu)
        NSApp.mainMenu = mainMenu
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self
        menu.addItem(withTitle: String(localized: "Show GaugeZ", bundle: .language), action: #selector(toggleNotch), keyEquivalent: "")
        menu.addItem(withTitle: String(localized: "Usage…", bundle: .language), action: #selector(openUsage), keyEquivalent: "u")
        menu.addItem(withTitle: String(localized: "Refresh Usage", bundle: .language), action: #selector(refreshUsage), keyEquivalent: "r")
        let providers = NSMenuItem(title: String(localized: "Refresh Provider", bundle: .language), action: nil, keyEquivalent: "")
        providers.submenu = NSMenu()
        menu.addItem(providers)
        let readings = NSMenuItem(title: String(localized: "Readings in Menu Bar", bundle: .language), action: nil, keyEquivalent: "")
        readings.submenu = NSMenu()
        readings.tag = Self.menuBarReadingsTag
        menu.addItem(readings)
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "Check for Updates…", bundle: .language), action: #selector(checkForUpdates), keyEquivalent: "")
        let settingsItem = menu.addItem(withTitle: String(localized: "Settings…", bundle: .language), action: #selector(openSettingsWindow), keyEquivalent: ",")
        settingsItem.image = nil
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "Quit GaugeZ", bundle: .language), action: #selector(quit), keyEquivalent: "q")

        for menuItem in menu.items {
            menuItem.target = self
            menuItem.image = nil
        }
        return menu
    }
}

extension AppDelegate: NSMenuDelegate {
    func menuWillOpen(_ menu: NSMenu) {
        syncMenuState(menu)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        syncMenuState(menu)
    }

    /// Marks the per-provider usage lines, which are rebuilt every time the menu opens.
    private static let usageLineTag = 900
    private static let menuBarReadingsTag = 901

    @objc private func toggleMenuBarReading(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let provider = ProviderID(rawValue: raw) else { return }
        store.setMenuBarReading(provider, shown: sender.state != .on)
    }

    /// One line per provider at the top of the menu: the headline reading, or why there is none.
    /// Clicking a line refetches that provider.
    private func rebuildUsageLines(in menu: NSMenu) {
        for item in menu.items where item.tag == Self.usageLineTag { menu.removeItem(item) }
        var index = 0
        for provider in store.visibleProviders {
            let snapshot = store.snapshot(for: provider)
            let reading: String
            if let window = snapshot.headlineWindow {
                reading = String.localizedStringWithFormat(String(localized: "%1$@%% left · %2$@", bundle: .language),
                                                           PercentCopy.text(window.remainingPercent), window.label)
            } else {
                reading = snapshot.health.shortLabel
            }
            let item = NSMenuItem(title: "\(provider.displayName) — \(reading)", action: #selector(refreshProvider(_:)), keyEquivalent: "")
            item.target = self
            item.tag = Self.usageLineTag
            item.representedObject = provider.rawValue
            item.toolTip = snapshot.headlineWindow?.resetsAt.map {
                String.localizedStringWithFormat(String(localized: "Resets %@", bundle: .language), ResetCopy.absolute($0))
            }
            menu.insertItem(item, at: index)
            index += 1
        }
        if index > 0 {
            let separator = NSMenuItem.separator()
            separator.tag = Self.usageLineTag
            menu.insertItem(separator, at: index)
        }
    }

    private func syncMenuState(_ menu: NSMenu) {
        rebuildUsageLines(in: menu)
        if let submenu = menu.items.first(where: { $0.tag == Self.menuBarReadingsTag })?.submenu {
            submenu.removeAllItems()
            for provider in store.visibleProviders {
                let item = submenu.addItem(withTitle: provider.displayName, action: #selector(toggleMenuBarReading(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = provider.rawValue
                item.state = store.menuBarProviderIDs.contains(provider.rawValue) ? .on : .off
            }
        }
        if let submenu = menu.items.first(where: { $0.submenu != nil && $0.tag != Self.menuBarReadingsTag })?.submenu {
            submenu.removeAllItems()
            for provider in store.visibleProviders {
                let item = submenu.addItem(withTitle: provider.displayName, action: #selector(refreshProvider(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = provider.rawValue
                item.isEnabled = !store.refreshing.contains(provider) && store.nextRetry(for: provider) == nil
            }
            submenu.autoenablesItems = false
        }
        if let toggleItem = menu.items.first(where: { $0.action == #selector(toggleNotch) }) {
            let isExpanded = edgePanelControllers.contains(where: \.isExpanded)
            toggleItem.title = isExpanded ? String(localized: "Hide GaugeZ", bundle: .language) : String(localized: "Show GaugeZ", bundle: .language)
        }
        if let updateItem = menu.items.first(where: { $0.action == #selector(checkForUpdates) }) {
            updateItem.title = updateManager.pendingUpdateVersion.map { String(localized: "Update to \($0) Available…", bundle: .language) } ?? String(localized: "Check for Updates…", bundle: .language)
        }
        for item in menu.items {
            item.image = nil
        }
    }
}
