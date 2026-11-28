import AppKit

/// Represents an item displayed on the taskbar (application or window).
public struct TaskItem: Identifiable, Equatable, Hashable {
    public let id: String
    public var title: String
    public var icon: NSImage?
    public let pid: pid_t
    public let bundleIdentifier: String?
    public var isActive: Bool
    public var isMinimized: Bool
    public var windowNumber: Int?
    public var runningApp: NSRunningApplication?

    public init(
        id: String,
        title: String,
        icon: NSImage? = nil,
        pid: pid_t,
        bundleIdentifier: String? = nil,
        isActive: Bool = false,
        isMinimized: Bool = false,
        windowNumber: Int? = nil,
        runningApp: NSRunningApplication? = nil
    ) {
        self.id = id
        self.title = title
        self.icon = icon
        self.pid = pid
        self.bundleIdentifier = bundleIdentifier
        self.isActive = isActive
        self.isMinimized = isMinimized
        self.windowNumber = windowNumber
        self.runningApp = runningApp
    }

    /// Resolves the original NSRunningApplication, using PID lookup only when no handle was retained.
    public func resolveApp() -> NSRunningApplication? {
        if let app = runningApp {
            guard !app.isTerminated,
                  app.processIdentifier == pid,
                  matchesExpectedIdentity(app) else { return nil }
            return app
        }

        guard let app = NSRunningApplication(processIdentifier: pid),
              !app.isTerminated,
              matchesExpectedIdentity(app) else { return nil }
        return app
    }

    private func matchesExpectedIdentity(_ app: NSRunningApplication) -> Bool {
        guard let bundleIdentifier else { return true }
        return app.bundleIdentifier == bundleIdentifier
    }

    public static func == (lhs: TaskItem, rhs: TaskItem) -> Bool {
        lhs.id == rhs.id &&
        lhs.title == rhs.title &&
        lhs.isActive == rhs.isActive &&
        lhs.isMinimized == rhs.isMinimized
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
        hasher.combine(isActive)
        hasher.combine(isMinimized)
    }
}
