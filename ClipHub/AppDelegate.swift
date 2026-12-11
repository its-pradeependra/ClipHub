import Defaults
import KeyboardShortcuts
import SwiftUI

class AppDelegate: NSObject, NSApplicationDelegate {
  var panel: FloatingPanel<ContentView>!

  @objc
  private lazy var statusItem: NSStatusItem = {
    let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    statusItem.behavior = .removalAllowed
    statusItem.button?.image = Defaults[.menuIcon].image
    statusItem.button?.imagePosition = .imageLeft
    return statusItem
  }()

  private var isStatusItemDisabled: Bool {
    Defaults[.ignoreEvents] || Defaults[.enabledPasteboardTypes].isEmpty
  }

  private var statusItemVisibilityObserver: NSKeyValueObservation?

  func applicationWillFinishLaunching(_ notification: Notification) { // swiftlint:disable:this function_body_length
    // Must run before anything touches shared state (history store, hotkeys). Not any
    // earlier (e.g. App.init): the instance that launched us only learns the launch
    // succeeded once we check in with LaunchServices, and it won't quit until then.
    Accessibility.waitForPreviousInstanceIfRelaunched()

    #if DEBUG
    probeSandboxIfRequested()
    #endif

    // Bridge FloatingPanel via AppDelegate.
    AppState.shared.appDelegate = self

    // Menu-bar icon shows a menu (Clipboard / Clear / Preferences / About / Quit).
    // The clipboard popup opens via its menu item or the global shortcut.
    statusItem.menu = buildStatusMenu()

    Clipboard.shared.onNewCopy { History.shared.add($0) }
    Clipboard.shared.start()
    ScreenshotWatcher.shared.startIfEnabled()

    Task {
      for await _ in Defaults.updates(.clipboardCheckInterval, initial: false) {
        Clipboard.shared.restart()
      }
    }

    statusItemVisibilityObserver = observe(\.statusItem.isVisible, options: .new) { _, change in
      if let newValue = change.newValue, Defaults[.showInStatusBar] != newValue {
        Defaults[.showInStatusBar] = newValue
      }
    }

    Task {
      for await value in Defaults.updates(.showInStatusBar) {
        statusItem.isVisible = value
      }
    }

    Task {
      for await value in Defaults.updates(.menuIcon, initial: false) {
        statusItem.button?.image = value.image
      }
    }

    synchronizeMenuIconText()
    Task {
      for await value in Defaults.updates(.showRecentCopyInMenuBar) {
        if value {
          statusItem.button?.title = AppState.shared.menuIconText
        } else {
          statusItem.button?.title = ""
        }
      }
    }

    Task {
      for await _ in Defaults.updates(.ignoreEvents) {
        statusItem.button?.appearsDisabled = isStatusItemDisabled
      }
    }

    Task {
      for await _ in Defaults.updates(.enabledPasteboardTypes) {
        statusItem.button?.appearsDisabled = isStatusItemDisabled
      }
    }
  }

  func applicationDidFinishLaunching(_ aNotification: Notification) {
    migrateUserDefaults()
    disableUnusedGlobalHotkeys()

    // Request Accessibility upfront so the user grants it at launch
    // instead of being interrupted during their first paste.
    Accessibility.promptIfNeeded()
    Accessibility.observeChanges()

    panel = FloatingPanel(
      contentRect: NSRect(origin: .zero, size: Defaults[.windowSize]),
      identifier: Bundle.main.bundleIdentifier ?? "com.kayease.ClipHub",
      statusBarButton: statusItem.button,
      onClose: { AppState.shared.popup.reset() }
    ) {
      ContentView()
    }

    #if DEBUG
    renderSettingsPreviewsIfRequested()
    renderPopupPreviewsIfRequested()
    renderStoreScreenshotsIfRequested()
    #endif
  }

  #if DEBUG
  /// Debug-only: `ClipHub --probe-sandbox` records what the current process may do
  /// (Accessibility, event posting, screenshot folder access) to
  /// <container>/tmp/sandbox-probe.txt and exits before any app state starts.
  private func probeSandboxIfRequested() {
    guard CommandLine.arguments.contains("--probe-sandbox") else {
      return
    }

    let systemWide = AXUIElementCreateSystemWide()
    AXUIElementSetMessagingTimeout(systemWide, 0.5)
    var focused: CFTypeRef?
    let axResult = AXUIElementCopyAttributeValue(systemWide, kAXFocusedApplicationAttribute as CFString, &focused)

    let realHome = String(cString: getpwuid(getuid()).pointee.pw_dir)
    let desktop = (realHome as NSString).appendingPathComponent("Desktop")
    let lines = [
      "sandboxed=\(AppSandbox.isActive)",
      "AXIsProcessTrusted=\(AXIsProcessTrusted())",
      "AXFocusedApplication.result=\(axResult.rawValue)",
      "CGPreflightPostEventAccess=\(CGPreflightPostEventAccess())",
      "Accessibility.isTrusted=\(Accessibility.isTrusted)",
      "screencapture.location=\(UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location") ?? "nil")",
      "desktop.readable=\((try? FileManager.default.contentsOfDirectory(atPath: desktop)) != nil)",
      "kill.self=\(kill(getpid(), 0))"
    ]
    let out = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("sandbox-probe.txt")
    try? lines.joined(separator: "\n").write(to: out, atomically: true, encoding: .utf8)
    exit(0)
  }

  private func renderPopupPreviewsIfRequested() {
    guard let flagIndex = CommandLine.arguments.firstIndex(of: "--render-popup"),
          CommandLine.arguments.count > flagIndex + 1 else {
      return
    }
    let dir = URL(fileURLWithPath: CommandLine.arguments[flagIndex + 1])
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

    Task { @MainActor in
      try? await AppState.shared.history.load()
      try? await Task.sleep(for: .seconds(1))

      for (suffix, appearanceName) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
        let root = WindowsClipboardPreview()
          .environment(AppState.shared)
          .modelContainer(Storage.shared.container)
        let hosting = NSHostingView(rootView: AnyView(root))
        hosting.frame = NSRect(x: 0, y: 0, width: 340, height: 500)
        hosting.appearance = NSAppearance(named: appearanceName)

        let window = NSWindow(
          contentRect: hosting.frame,
          styleMask: [.borderless],
          backing: .buffered,
          defer: false
        )
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        try? await Task.sleep(for: .milliseconds(300))

        if let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) {
          hosting.cacheDisplay(in: hosting.bounds, to: rep)
          if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: dir.appendingPathComponent("popup-\(suffix).png"))
          }
        }

        // Missing-Accessibility centered state.
        let permissionRoot = AccessibilityPermissionState(onContinueWithoutPaste: {})
          .frame(width: 340, height: 380)
          .background(Color(nsColor: .windowBackgroundColor))
        let permissionHost = NSHostingView(rootView: AnyView(permissionRoot))
        permissionHost.frame = NSRect(x: 0, y: 0, width: 340, height: 380)
        permissionHost.appearance = NSAppearance(named: appearanceName)
        let permissionWindow = NSWindow(contentRect: permissionHost.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        permissionWindow.contentView = permissionHost
        permissionHost.layoutSubtreeIfNeeded()
        try? await Task.sleep(for: .milliseconds(200))
        if let rep = permissionHost.bitmapImageRepForCachingDisplay(in: permissionHost.bounds) {
          permissionHost.cacheDisplay(in: permissionHost.bounds, to: rep)
          if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: dir.appendingPathComponent("permission-\(suffix).png"))
          }
        }

        // Revealed-card variant.
        let revealRoot = WindowsRevealedPreview().modelContainer(Storage.shared.container)
        let revealHost = NSHostingView(rootView: AnyView(revealRoot))
        revealHost.frame = NSRect(x: 0, y: 0, width: 356, height: 320)
        revealHost.appearance = NSAppearance(named: appearanceName)
        let revealWindow = NSWindow(contentRect: revealHost.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        revealWindow.contentView = revealHost
        revealHost.layoutSubtreeIfNeeded()
        try? await Task.sleep(for: .milliseconds(200))
        if let rep = revealHost.bitmapImageRepForCachingDisplay(in: revealHost.bounds) {
          revealHost.cacheDisplay(in: revealHost.bounds, to: rep)
          if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: dir.appendingPathComponent("reveal-\(suffix).png"))
          }
        }
      }
      NSApp.terminate(nil)
    }
  }
  #endif

  #if DEBUG
  /// Debug-only: `ClipHub --render-settings <dir>` renders every settings tab
  /// to PNG files (light + dark) and exits. Used to verify UI design offscreen.
  private func renderSettingsPreviewsIfRequested() {
    guard let flagIndex = CommandLine.arguments.firstIndex(of: "--render-settings"),
          CommandLine.arguments.count > flagIndex + 1 else {
      return
    }
    let dir = URL(fileURLWithPath: CommandLine.arguments[flagIndex + 1])
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
      for tab in ClipHubSettingsTab.allCases {
        for (suffix, appearanceName) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
          let root = ClipHubSettingsRootView(initialTab: tab)
            .environment(AppState.shared)
            .modelContainer(Storage.shared.container)
          let hosting = NSHostingView(rootView: AnyView(root))
          hosting.frame = NSRect(x: 0, y: 0, width: 720, height: 600)
          hosting.appearance = NSAppearance(named: appearanceName)

          let window = NSWindow(
            contentRect: hosting.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
          )
          window.contentView = hosting
          hosting.layoutSubtreeIfNeeded()

          guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else { continue }
          hosting.cacheDisplay(in: hosting.bounds, to: rep)
          if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: dir.appendingPathComponent("\(tab.rawValue)-\(suffix).png"))
          }
        }
      }
      NSApp.terminate(nil)
    }
  }
  #endif

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    panel.toggle(height: AppState.shared.popup.height)
    return true
  }

  func applicationWillTerminate(_ notification: Notification) {
    // "Clear on quit" means the user's quit — not the invisible self-restart
    // after an Accessibility grant, which must not touch their history.
    if Defaults[.clearOnQuit] && !Accessibility.isRelaunching {
      AppState.shared.history.clear()
    }
  }

  private func migrateUserDefaults() {
    if Defaults[.migrations]["2024-07-01-version-2"] != true {
      // Start 2.x from scratch.
      Defaults.reset(.migrations)

      // Inverse hide* configuration keys.
      Defaults[.showFooter] = !UserDefaults.standard.bool(forKey: "hideFooter")
      Defaults[.showSearch] = !UserDefaults.standard.bool(forKey: "hideSearch")
      Defaults[.showTitle] = !UserDefaults.standard.bool(forKey: "hideTitle")
      UserDefaults.standard.removeObject(forKey: "hideFooter")
      UserDefaults.standard.removeObject(forKey: "hideSearch")
      UserDefaults.standard.removeObject(forKey: "hideTitle")

      Defaults[.migrations]["2024-07-01-version-2"] = true
    }

    // The following legacy defaults are no longer used
    // and should be removed in 3.x.
    // - LaunchAtLogin__hasMigrated
    // - avoidTakingFocus
    // - saratovSeparator
    // - maxMenuItemLength
    // - maxMenuItems
  }

  @MainActor private func buildStatusMenu() -> NSMenu {
    let menu = NSMenu()

    let clipboardItem = NSMenuItem(title: "Clipboard", action: #selector(menuOpenClipboard), keyEquivalent: "")
    clipboardItem.target = self
    // Show the current global popup shortcut (e.g. ⌘⇧C) next to the item.
    clipboardItem.setShortcut(for: .popup)
    menu.addItem(clipboardItem)

    menu.addItem(.separator())

    let clearItem = NSMenuItem(title: "Clear", action: #selector(menuClear), keyEquivalent: "")
    clearItem.target = self
    menu.addItem(clearItem)

    menu.addItem(.separator())

    let prefsItem = NSMenuItem(title: "Preferences…", action: #selector(menuPreferences), keyEquivalent: ",")
    prefsItem.target = self
    menu.addItem(prefsItem)

    let aboutItem = NSMenuItem(title: "About ClipHub", action: #selector(menuAbout), keyEquivalent: "")
    aboutItem.target = self
    menu.addItem(aboutItem)

    menu.addItem(.separator())

    let quitItem = NSMenuItem(title: "Quit ClipHub", action: #selector(menuQuit), keyEquivalent: "q")
    quitItem.target = self
    menu.addItem(quitItem)

    return menu
  }

  @MainActor @objc private func menuOpenClipboard() {
    // Open the clipboard popup from the menu-bar menu.
    panel.toggle(height: AppState.shared.popup.height, at: .statusItem)
  }

  @MainActor @objc private func menuClear() {
    AppState.shared.history.clear()
  }

  @MainActor @objc private func menuPreferences() {
    AppState.shared.openPreferences()
  }

  @MainActor @objc private func menuAbout() {
    AppState.shared.openAbout()
  }

  @MainActor @objc private func menuQuit() {
    NSApp.terminate(nil)
  }

  private func synchronizeMenuIconText() {
    // onChange is @Sendable and may fire off-main; self is only touched inside main.async below.
    nonisolated(unsafe) let unsafeSelf = self
    _ = withObservationTracking {
      AppState.shared.menuIconText
    } onChange: {
      DispatchQueue.main.async {
        if Defaults[.showRecentCopyInMenuBar] {
          unsafeSelf.statusItem.button?.title = AppState.shared.menuIconText
        }
        unsafeSelf.synchronizeMenuIconText()
      }
    }
  }

  private func disableUnusedGlobalHotkeys() {
    let names: [KeyboardShortcuts.Name] = [.delete, .pin]
    KeyboardShortcuts.disable(names)

    NotificationCenter.default.addObserver(
      forName: Notification.Name("KeyboardShortcuts_shortcutByNameDidChange"),
      object: nil,
      queue: nil
    ) { notification in
      if let name = notification.userInfo?["name"] as? KeyboardShortcuts.Name, names.contains(name) {
        KeyboardShortcuts.disable(name)
      }
    }
  }
}

#if DEBUG
// Debug-only: `ClipHub enable-testing --render-store <dir>` fills an in-memory history
// (enable-testing keeps the real store untouched) with sample clips, renders the popup
// states used for App Store screenshots at 4x, and exits.
extension AppDelegate {
  func renderStoreScreenshotsIfRequested() {
    let args = CommandLine.arguments
    guard let flagIndex = args.firstIndex(of: "--render-store"),
          args.count > flagIndex + 1,
          args.contains("enable-testing") else {
      return
    }
    let dir = URL(fileURLWithPath: args[flagIndex + 1])
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    Accessibility.assumeTrustedForRendering = true

    Task { @MainActor in
      Self.seedDemoHistory()
      try? await AppState.shared.history.load()
      AppState.shared.history.all.forEach { $0.ensureThumbnailImage() }
      try? await Task.sleep(for: .seconds(1))

      let popupSize = NSSize(width: 360, height: 640)
      @MainActor func popup() -> AnyView {
        AnyView(WindowsClipboardPreview()
          .environment(AppState.shared)
          .modelContainer(Storage.shared.container))
      }

      for (suffix, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
        AppState.shared.history.searchQuery = ""
        try? await Task.sleep(for: .milliseconds(800))
        await Self.snapshot(popup(), size: popupSize, appearance: appearance,
                            to: dir.appendingPathComponent("popup-\(suffix).png"))

        await Self.snapshot(AnyView(WindowsRevealedPreview().modelContainer(Storage.shared.container)),
                            size: nil, appearance: appearance,
                            to: dir.appendingPathComponent("reveal-\(suffix).png"))

        // Typing sequence for the app preview video.
        for (step, query) in ["", "m", "me", "mee", "meet"].enumerated() {
          AppState.shared.history.searchQuery = query
          try? await Task.sleep(for: .milliseconds(800))
          await Self.snapshot(popup(), size: popupSize, appearance: appearance,
                              to: dir.appendingPathComponent("typing-\(step)-\(suffix).png"))
        }

        AppState.shared.history.searchQuery = "meet"
        try? await Task.sleep(for: .milliseconds(800))
        await Self.snapshot(popup(), size: NSSize(width: 360, height: 300), appearance: appearance,
                            to: dir.appendingPathComponent("search-\(suffix).png"))
      }
      NSApp.terminate(nil)
    }
  }

  @MainActor
  private static func seedDemoHistory() {
    // Newest first. (text, source app bundle id, pin key)
    let samples: [(String, String, String?)] = [
      ("Meeting moved to 4:30 pm, Conference Room B", "com.apple.mail", nil),
      ("https://kayease.com", "com.apple.Safari", nil),
      ("Thanks! I'll send the final designs by Friday.", "com.apple.MobileSMS", nil),
      ("Team meetup notes: Q1 roadmap & launch plan", "com.apple.Notes", nil),
      ("git commit -m \"Fix login redirect\"", "com.apple.Terminal", nil),
      ("Flight AI 302 · Gate 14 · Boarding 18:05", "com.apple.Notes", nil),
      ("let total = items.reduce(0) { $0 + $1.price }", "com.apple.dt.Xcode", nil),
      ("Best regards,\nKayease Team", "com.apple.mail", "b"),
      ("221B Baker Street, London NW1 6XE", "com.apple.Maps", "c")
    ]
    let now = Date.now
    for (index, sample) in samples.enumerated() {
      let content = HistoryItemContent(type: NSPasteboard.PasteboardType.string.rawValue,
                                       value: sample.0.data(using: .utf8))
      let item = HistoryItem(contents: [content])
      item.application = sample.1
      item.pin = sample.2
      item.lastCopiedAt = now.addingTimeInterval(TimeInterval(-90 * index))
      item.firstCopiedAt = item.lastCopiedAt
      item.title = item.generateTitle()
      Storage.shared.context.insert(item)
    }
    try? Storage.shared.context.save()
  }

  @MainActor
  private static func snapshot(_ view: AnyView, size: NSSize?, appearance: NSAppearance.Name, to url: URL) async {
    let host = NSHostingView(rootView: view)
    host.appearance = NSAppearance(named: appearance)
    // nil size: use the view's own fitting size, so there is no empty margin.
    let size = size ?? host.fittingSize
    host.frame = NSRect(origin: .zero, size: size)
    host.appearance = NSAppearance(named: appearance)
    let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
    window.contentView = host
    host.layoutSubtreeIfNeeded()
    try? await Task.sleep(for: .milliseconds(500))

    let scale = 4
    guard let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: Int(size.width) * scale, pixelsHigh: Int(size.height) * scale,
      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
      colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    ) else { return }
    rep.size = size
    host.cacheDisplay(in: host.bounds, to: rep)
    try? rep.representation(using: .png, properties: [:])?.write(to: url)
  }
}
#endif
