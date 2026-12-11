import AppKit

struct Accessibility {
  private static var allowed: Bool { AXIsProcessTrustedWithOptions(nil) }

  /// Posted by the system whenever any app's Accessibility trust changes.
  static let changedNotification = Notification.Name("com.apple.accessibility.api")

  /// True while the app is quitting only to relaunch itself after an Accessibility
  /// grant. Lets `applicationWillTerminate` skip user-quit behaviors like
  /// "Clear history on quit" — this restart is invisible to the user, so their
  /// data must survive it.
  private(set) static var isRelaunching = false

  private static var changeObserver: NSObjectProtocol?
  private static var didScheduleRelaunch = false

  /// Whether ClipHub currently has working Accessibility access (needed to paste into
  /// other apps). TCC's cached answer can lag in both directions while the app runs —
  /// it stays false right after a grant and stays true right after a revoke — so a
  /// positive answer is cross-checked against the live AX connection AND the event-post
  /// preflight, the gate that actually governs pasting and refreshes most reliably.
  static var isTrusted: Bool {
    #if DEBUG
    if assumeTrustedForRendering { return true }
    #endif
    return AXIsProcessTrusted() && !connectionRejected && CGPreflightPostEventAccess()
  }

  #if DEBUG
  /// Debug-only: set by `--render-store` so offscreen App Store screenshots show the
  /// normal popup instead of the permission state.
  static var assumeTrustedForRendering = false
  #endif

  /// Whether this process's live AX connection is rejected. A process that was untrusted
  /// when it launched keeps a rejected connection even after the user grants access —
  /// only a relaunch refreshes it. `.apiDisabled` is the only result that means "rejected";
  /// any other error just means there was nothing to inspect. The short messaging timeout
  /// keeps a hung focused app from stalling us — a timeout surfaces as `.cannotComplete`.
  private static var connectionRejected: Bool {
    let systemWide = AXUIElementCreateSystemWide()
    AXUIElementSetMessagingTimeout(systemWide, 0.5)

    var value: CFTypeRef?
    let result = AXUIElementCopyAttributeValue(
      systemWide,
      kAXFocusedApplicationAttribute as CFString,
      &value
    )
    return result == .apiDisabled
  }

  /// Watches for Accessibility changes while running. When the user turns the toggle on,
  /// TCC starts reporting this process as trusted, but its live AX connection stays
  /// rejected until the app restarts — pasting would silently fail and the permission
  /// UI would stay stuck. Relaunch once to pick up the fresh grant cleanly.
  static func observeChanges() {
    guard changeObserver == nil else {
      return
    }

    changeObserver = DistributedNotificationCenter.default().addObserver(
      forName: changedNotification,
      object: nil,
      queue: .main
    ) { _ in
      // tccd can lag the notification, so re-check a few times before giving up.
      for delay in [1.0, 3.0, 8.0] {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
          reconcileTrust()
        }
      }
    }
  }

  private static func reconcileTrust() {
    // The signals disagreeing means this process holds a stale trust state (a fresh
    // grant not yet effective, or a revocation the cached answers are masking) —
    // every variant repairs the same way: restart into a clean state.
    let stale = AXIsProcessTrusted() && (connectionRejected || !CGPreflightPostEventAccess())
    guard !didScheduleRelaunch, stale else {
      return
    }

    didScheduleRelaunch = true

    // Terminate only once the replacement instance is confirmed launched; otherwise
    // ask the user to restart manually — a visible ask beats the app silently
    // vanishing or pasting staying broken behind a green permission UI.
    launchReplacementInstance { launched in
      guard launched else {
        promptManualRestart()
        return
      }

      isRelaunching = true
      NSApp.terminate(nil)

      // If termination was deferred or canceled, re-arm the relaunch attempt so a later
      // notification can still self-repair (the replacement instance gives up and exits
      // on its own when this process outlives its wait). isRelaunching deliberately never
      // resets: while any relaunch-quit may still complete, wiping history via
      // "clear on quit" would be irreversible, so the flag stays latched.
      DispatchQueue.main.asyncAfter(deadline: .now() + 15) {
        didScheduleRelaunch = false
      }
    }
  }

  /// Fallback when a relauncher can't be spawned (translocated bundle, spawn failure):
  /// without a restart the fresh grant never reaches this process and pasting stays
  /// silently broken, so tell the user directly. Asked at most once per session.
  private static func promptManualRestart() {
    let alert = NSAlert()
    alert.messageText = "Restart ClipHub to Finish"
    alert.informativeText = "Accessibility is now enabled, but ClipHub needs to restart before it can paste. Quit ClipHub and open it again."
    alert.addButton(withTitle: "Quit ClipHub")
    alert.addButton(withTitle: "Later")
    NSApp.activate(ignoringOtherApps: true)

    if alert.runModal() == .alertFirstButtonReturn {
      // This quit exists only to complete the grant — protect the history.
      isRelaunching = true
      NSApp.terminate(nil)
    }
  }

  /// Opens System Settings → Privacy & Security → Accessibility.
  static func openSettings() {
    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
      NSWorkspace.shared.open(url)
    }
  }

  static func check() {
    guard !allowed else {
      return
    }
  }

  /// Requests Accessibility at launch when untrusted. This is what registers ClipHub
  /// in the Settings list (so the user only flips a toggle, never the "+" picker) and
  /// it self-heals after a `tccutil reset`. The system only shows the actual dialog
  /// when no decision is recorded yet — a denied or toggled-off entry stays quiet, and
  /// the in-app permission UI does the guiding. Our own self-restarts skip the request
  /// entirely so an intentional revoke never answers back with a prompt.
  static func promptIfNeeded() {
    guard !allowed else {
      return
    }

    guard !launchedAsReplacement else {
      return
    }

    let options = [
      kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true
    ] as CFDictionary
    AXIsProcessTrustedWithOptions(options)
  }

  /// Where a quitting instance tells its replacement which process to wait for.
  /// Launch arguments can't carry this: LaunchServices drops them for sandboxed callers.
  private static let handoffKey = "ClipHubRelaunchHandoff"

  /// True when this process was started by `launchReplacementInstance`.
  private(set) static var launchedAsReplacement = false

  /// Starts a second copy of ClipHub that takes over once this process exits. Uses
  /// LaunchServices rather than a shell helper so it works inside the App Sandbox.
  private static func launchReplacementInstance(completion: @escaping (Bool) -> Void) {
    let bundleURL = Bundle.main.bundleURL

    // A translocated copy (run straight from a quarantined download) has no stable
    // path to reopen — skip the auto-relaunch rather than risk quitting for good.
    guard !bundleURL.path.contains("/AppTranslocation/") else {
      completion(false)
      return
    }

    let defaults = UserDefaults.standard
    defaults.set(
      ["pid": Int(ProcessInfo.processInfo.processIdentifier), "at": Date().timeIntervalSince1970],
      forKey: handoffKey
    )

    let configuration = NSWorkspace.OpenConfiguration()
    configuration.createsNewApplicationInstance = true
    configuration.activates = false
    configuration.addsToRecentItems = false

    NSWorkspace.shared.openApplication(at: bundleURL, configuration: configuration) { app, error in
      DispatchQueue.main.async {
        let launched = app != nil && error == nil
        if !launched {
          defaults.removeObject(forKey: handoffKey)
        }
        completion(launched)
      }
    }
  }

  /// Called first thing at launch. A replacement instance started by
  /// `launchReplacementInstance` waits here (up to ~30s) for the old process to exit,
  /// so two copies never run side by side. If the old one never exits (its termination
  /// was canceled), the replacement quits instead of competing with the live app.
  static func waitForPreviousInstanceIfRelaunched() {
    let defaults = UserDefaults.standard
    guard let handoff = defaults.dictionary(forKey: handoffKey) else {
      return
    }
    defaults.removeObject(forKey: handoffKey)

    // A handoff older than a few seconds is a leftover (e.g. the old instance crashed
    // before launching us), not a request addressed to this launch.
    guard let pidValue = handoff["pid"] as? Int,
          let at = handoff["at"] as? Double,
          abs(Date().timeIntervalSince1970 - at) < 10 else {
      return
    }
    let pid = pid_t(pidValue)
    guard pid > 0, pid != ProcessInfo.processInfo.processIdentifier else {
      return
    }

    launchedAsReplacement = true

    // kill(pid, 0) only probes; EPERM still means "exists". Both instances share one
    // sandbox, which is allowed to signal itself.
    func isAlive() -> Bool { kill(pid, 0) == 0 || errno == EPERM }

    for _ in 0..<150 where isAlive() {
      usleep(200_000)
    }

    if isAlive() {
      exit(0)
    }
  }
}

enum AppSandbox {
  /// True when running inside the App Sandbox (always, for Mac App Store builds).
  static let isActive = ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil

  /// The user's real home folder. Inside the sandbox `NSHomeDirectory()` and `~` point
  /// at the app's container instead.
  static let realHomeDirectory = String(cString: getpwuid(getuid()).pointee.pw_dir)
}
