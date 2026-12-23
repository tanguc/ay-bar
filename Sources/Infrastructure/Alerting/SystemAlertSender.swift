import Foundation
import UserNotifications

/// A notification as plain values
struct SystemNotification: Sendable, Equatable {
    let title: String
    let body: String
    let category: String
    /// What its button opens
    var link: URL?
}

/// What ay-bar needs of macOS's notification center, so a test can stand in for it.
protocol NotificationPosting: Sendable {
    func status() async -> UNAuthorizationStatus
    /// Asks the person; returns once they answered
    func ask() async throws -> Bool
    func add(_ notification: SystemNotification) async throws
    /// Adds a category with one button unless macOS has it already
    func register(_ category: String, button: String) async
}

/// System alert sender using macOS UNUserNotificationCenter. macOS asks the
/// person about notifications when the first one is sent, and nobody waits for
/// the answer: the notification follows it, or is dropped.
public final class SystemAlertSender: AlertSender, @unchecked Sendable {
    /// `nil` when nothing can be shown, as in a program without a bundle id
    private let center: @Sendable () -> (any NotificationPosting)?

    public convenience init() {
        self.init {
            guard Bundle.main.bundleIdentifier != nil else {
                AppLog.notifications.warning("No bundle identifier - alerts unavailable")
                return nil
            }
            return SystemNotificationCenter()
        }
    }

    init(center: @escaping @Sendable () -> (any NotificationPosting)?) {
        self.center = center
    }

    public func send(title: String, body: String, categoryIdentifier: String) async throws {
        guard let center = center() else { return }
        try await post(SystemNotification(title: title, body: body, category: categoryIdentifier), to: center)
    }

    /// The button's id — the app opens `userInfo["link"]` when it is pressed.
    public static let linkAction = "OPEN_LINK"

    func send(title: String, body: String, categoryIdentifier: String, button: String, link: URL) async throws {
        guard let center = center() else { return }
        // A category's buttons are fixed, so each button title gets its own.
        let category = "\(categoryIdentifier).\(button)"
        await center.register(category, button: button)
        try await post(SystemNotification(title: title, body: body, category: category, link: link), to: center)
    }

    private func post(_ notification: SystemNotification, to center: any NotificationPosting) async throws {
        guard await center.status() == .notDetermined else { return try await center.add(notification) }
        // refreshes wait for their alerts, and the person may answer much later
        Task {
            do {
                let granted = try await center.ask()
                AppLog.notifications.info("Alert permission: \(granted ? "granted" : "denied")")
                if granted { try await center.add(notification) }
            } catch {
                AppLog.notifications.error("Alert authorization error: \(error.localizedDescription)")
            }
        }
    }
}

private struct SystemNotificationCenter: NotificationPosting {
    private var center: UNUserNotificationCenter { .current() }

    func status() async -> UNAuthorizationStatus { await center.notificationSettings().authorizationStatus }
    func ask() async throws -> Bool { try await center.requestAuthorization(options: [.alert, .sound, .badge]) }

    func add(_ notification: SystemNotification) async throws {
        let content = UNMutableNotificationContent()
        content.title = notification.title
        content.body = notification.body
        content.sound = .default
        content.categoryIdentifier = notification.category
        if let link = notification.link { content.userInfo = ["link": link.absoluteString] }
        try await center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }

    func register(_ category: String, button: String) async {
        var categories = await center.notificationCategories()
        guard !categories.contains(where: { $0.identifier == category }) else { return }
        categories.insert(UNNotificationCategory(
            identifier: category,
            actions: [UNNotificationAction(identifier: SystemAlertSender.linkAction, title: button, options: [])],
            intentIdentifiers: []
        ))
        center.setNotificationCategories(categories)
    }
}
