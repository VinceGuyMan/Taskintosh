import AppKit
import Combine

public final class RunningAppWatcher: ObservableObject {
    public static let shared = RunningAppWatcher()

    @Published public private(set) var taskItems: [TaskItem] = []
    @Published public private(set) var frontmostPID: pid_t?

    private var cancellables = Set<AnyCancellable>()
    private let workspace = NSWorkspace.shared

    public init() {
        refreshRunningApps()
        setupNotificationObservers()
    }

    /// Full refresh of all running regular GUI applications.
    public func refreshRunningApps() {
        let frontmost = workspace.frontmostApplication
        self.frontmostPID = frontmost?.processIdentifier
        let selfPID = NSRunningApplication.current.processIdentifier

        let running = workspace.runningApplications.filter { app in
            // Only regular GUI applications, exclude background daemons, agents, and self
            app.activationPolicy == .regular && app.processIdentifier != selfPID
        }

        self.taskItems = running.map { app in
            let isFront = (app.processIdentifier == frontmost?.processIdentifier)
            return TaskItem(
                id: "\(app.bundleIdentifier ?? "app")-\(app.processIdentifier)",
                title: app.localizedName ?? "Application",
                icon: app.icon,
                pid: app.processIdentifier,
                bundleIdentifier: app.bundleIdentifier,
                isActive: isFront,
                isMinimized: app.isHidden,
                windowNumber: nil,
                runningApp: app
            )
        }
    }

    /// Overrides the current task items for testing or snapshot generation.
    public func setTaskItemsForTesting(_ items: [TaskItem]) {
        self.taskItems = items
    }

    private func setupNotificationObservers() {
        let center = workspace.notificationCenter

        let notifications: [NSNotification.Name] = [
            NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification,
            NSWorkspace.didActivateApplicationNotification,
            NSWorkspace.didDeactivateApplicationNotification,
            NSWorkspace.didHideApplicationNotification,
            NSWorkspace.didUnhideApplicationNotification
        ]

        for notif in notifications {
            center.publisher(for: notif)
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in
                    self?.refreshRunningApps()
                }
                .store(in: &cancellables)
        }
    }

    /// Handles a click on a task item.
    /// If inactive, brings to front. If already frontmost, minimizes/hides according to era behavior.
    public func handleTaskItemClick(_ item: TaskItem, behavior: ClickActiveAction = .minimize) {
        guard let app = item.resolveApp() else {
            refreshRunningApps()
            return
        }

        let isCurrentFront = (app.processIdentifier == frontmostPID)

        if isCurrentFront {
            if behavior == .minimize {
                minimizeApp(item)
            }
        } else {
            restoreApp(item)
        }
        refreshRunningApps()
    }

    /// Brings an application to the foreground, unhides it, and unminimizes its windows.
    public func restoreApp(_ item: TaskItem) {
        guard let app = item.resolveApp() else { return }

        // 1. Accessibility API unminimization (if granted)
        setWindowsMinimized(false, for: app.processIdentifier, raise: true)

        // 2. Unhide if hidden
        if app.isHidden && !app.unhide() {
            setApplicationHidden(false, for: app.processIdentifier)
        }

        // 3. Activate application ignoring other apps
        app.activate(options: [.activateIgnoringOtherApps])

        // 4. Send reopen Apple Event via NSWorkspace to restore minimized windows without requiring Accessibility permissions
        if let bundleURL = app.bundleURL {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            config.addsToRecentItems = false
            NSWorkspace.shared.openApplication(at: bundleURL, configuration: config, completionHandler: nil)
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
            self?.refreshRunningApps()
        }
    }

    /// Minimizes or hides an application.
    public func minimizeApp(_ item: TaskItem) {
        guard let app = item.resolveApp() else { return }

        // If Accessibility is enabled, minimize windows via AXUIElement
        if WindowAccessibilityBridge.shared.isAccessibilityTrusted {
            setWindowsMinimized(true, for: app.processIdentifier)
        }

        // Primary hide, with fallback if macOS blocks app.hide()
        if !app.hide() && WindowAccessibilityBridge.shared.isAccessibilityTrusted {
            setApplicationHidden(true, for: app.processIdentifier)
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            self?.refreshRunningApps()
        }
    }

    /// Terminates/quits an application.
    public func terminateApp(_ item: TaskItem) {
        guard let app = item.resolveApp() else { return }
        app.terminate()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            self?.refreshRunningApps()
        }
    }

    /// Minimizes/hides all running applications (Show Desktop).
    public func minimizeAllWindows() {
        for item in taskItems {
            guard let app = item.resolveApp() else { continue }
            if WindowAccessibilityBridge.shared.isAccessibilityTrusted {
                setWindowsMinimized(true, for: app.processIdentifier)
            }
            if !app.hide() && WindowAccessibilityBridge.shared.isAccessibilityTrusted {
                setApplicationHidden(true, for: app.processIdentifier)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            self?.refreshRunningApps()
        }
    }

    private func setWindowsMinimized(_ minimized: Bool, for pid: pid_t, raise: Bool = false) {
        let appRef = AXUIElementCreateApplication(pid)
        var value: AnyObject?
        guard AXUIElementCopyAttributeValue(appRef, kAXWindowsAttribute as CFString, &value) == .success,
              let windows = value as? [AXUIElement] else { return }

        let minimizedValue: CFBoolean = minimized ? kCFBooleanTrue : kCFBooleanFalse
        for window in windows {
            AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, minimizedValue)
            if raise {
                AXUIElementPerformAction(window, kAXRaiseAction as CFString)
            }
        }
    }

    private func setApplicationHidden(_ hidden: Bool, for pid: pid_t) {
        let appRef = AXUIElementCreateApplication(pid)
        let hiddenValue: CFBoolean = hidden ? kCFBooleanTrue : kCFBooleanFalse
        AXUIElementSetAttributeValue(appRef, kAXHiddenAttribute as CFString, hiddenValue)
    }
}
