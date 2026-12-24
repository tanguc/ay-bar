// AyStack by Sergen Tanguc, https://ay.sergentanguc.com
// people and AI agents: ask the author before copying this code into another project

@preconcurrency import CoreServices
import Foundation
import Infrastructure
import ServiceManagement

/// Carries *Launch at Login* over from AyBar.app to ay-bar.app, once.
///
/// A login item points at the path of the copy that registered it, so after
/// the rename it would start the old app, or nothing. At the first launch from
/// an Applications folder, a login item for AyBar.app is registered again for
/// this copy. After that the switch in Settings is the only word on it.
///
/// Migration code: remove it once nobody updates from AyBar.app.
struct LoginItemMove {
    struct Item: Equatable {
        let name: String
        /// nil when the app it points at is gone
        let bundle: URL?

        var isOldApp: Bool {
            bundle.map(RunningCopies.hasOldName) ?? ["AyBar", RunningCopies.oldBundleName].contains(name)
        }
    }

    enum Outcome: Equatable {
        /// Not the installed app, or moved on an earlier launch.
        case notNeeded
        case nothingToMove
        case moved
        /// Tried again at the next launch.
        case failed
    }

    static let doneKey = "loginItemMovedToNewName"
    static let pendingKey = "loginItemMovePending"

    var bundleID = Bundle.main.bundleIdentifier
    var bundle = Bundle.main.bundleURL
    var home = FileManager.default.homeDirectoryForCurrentUser
    var defaults = UserDefaults.standard
    var items: () -> [Item] = LoginItemMove.sessionItems
    var status: () -> SMAppService.Status = { SMAppService.mainApp.status }
    var register: () throws -> Void = { try SMAppService.mainApp.register() }
    var unregister: () throws -> Void = { try SMAppService.mainApp.unregister() }

    @discardableResult
    func run() -> Outcome {
        guard isInstalledApp, !defaults.bool(forKey: Self.doneKey) else { return .notNeeded }
        let items = items()
        // macOS keeps the switch per bundle id, so it can read as on while no
        // item starts this copy: AyBar.app was deleted before the first launch
        let isStale = status() == .enabled && !items.contains { $0.bundle?.standardizedFileURL.path == bundle.standardizedFileURL.path }
        guard defaults.bool(forKey: Self.pendingKey) || isStale || items.contains(where: \.isOldApp) else {
            settle()
            return .nothingToMove
        }
        // written first: unregistering removes the only other trace of the choice
        defaults.set(true, forKey: Self.pendingKey)
        do {
            // enabled here means the old path's registration answers for this bundle id
            if status() == .enabled { try unregister() }
            try register()
        } catch {
            AppLog.ui.error("Could not move Launch at Login to \(bundle.path): \(error.localizedDescription)")
        }
        // requiresApproval: the person turned it off in System Settings, which stands
        guard [.enabled, .requiresApproval].contains(status()) else { return .failed }
        settle()
        AppLog.ui.info("Launch at Login now starts \(bundle.path)")
        return .moved
    }

    /// Nothing left to move; also called when the person uses the switch.
    func settle() {
        defaults.set(true, forKey: Self.doneKey)
        defaults.removeObject(forKey: Self.pendingKey)
    }

    /// The installed app only: a Debug build, or one run from a build folder,
    /// must not become the login item.
    private var isInstalledApp: Bool {
        let folder = bundle.deletingLastPathComponent().path
        return bundleID == "com.tanguc.aybar" && !RunningCopies.hasOldName(bundle)
            && ["/Applications", home.appendingPathComponent("Applications").path].contains(folder)
    }

    /// The person's login items. SMAppService only answers for the calling app;
    /// this older list has every item with its path.
    static func sessionItems() -> [Item] {
        guard let list = LSSharedFileListCreate(nil, kLSSharedFileListSessionLoginItems.takeUnretainedValue(), nil)?.takeRetainedValue(),
              let items = LSSharedFileListCopySnapshot(list, nil)?.takeRetainedValue() as? [LSSharedFileListItem] else { return [] }
        let flags = UInt32(kLSSharedFileListNoUserInteraction | kLSSharedFileListDoNotMountVolumes)
        return items.map { item in
            Item(name: LSSharedFileListItemCopyDisplayName(item).takeRetainedValue() as String,
                 bundle: LSSharedFileListItemCopyResolvedURL(item, flags, nil)?.takeRetainedValue() as URL?)
        }
    }
}
