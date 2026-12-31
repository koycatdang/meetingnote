import AppKit
import Sparkle
import SwiftUI

/// Updates through Sparkle: from the address in Info.plist, and only what is signed with the release key. One found by itself
/// is announced in the window and the menu bar, never by a window of its own; its notes are shown when the user asks.
@MainActor
final class Updater: NSObject, ObservableObject, SPUUpdaterDelegate, SPUStandardUserDriverDelegate {
    static let shared = Updater()
    /// The version to announce.
    @Published private(set) var found: String?
    private var hidden: String?     // closed by the user, until the next launch
    private var controller: SPUStandardUpdaterController?
    /// A build made without a release address has nothing to look at.
    let available = Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil

    func start() {
        guard available, controller == nil else { return }
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: self, userDriverDelegate: self)
        // at every launch too, not only once the interval has passed: this is the one place Sparkle allows it
        if let u = controller?.updater, u.automaticallyChecksForUpdates { u.checkForUpdatesInBackground() }
    }

    func check() { start(); controller?.checkForUpdates(nil) }
    var automatic: Bool {
        get { controller?.updater.automaticallyChecksForUpdates ?? false }
        set { objectWillChange.send(); controller?.updater.automaticallyChecksForUpdates = newValue }
    }
    func hide() { hidden = found; found = nil }
    private func announce(_ version: String) { if version != hidden { found = version } }

    nonisolated var supportsGentleScheduledUpdateReminders: Bool { true }
    nonisolated func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool { false }
    nonisolated func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        if !handleShowingUpdate { MainActor.assumeIsolated { announce(update.displayVersionString) } }
    }
    // downloaded silently: it is installed on quitting, or at once when the user asks
    nonisolated func updater(_ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem, immediateInstallationBlock immediateInstallHandler: @escaping () -> Void) -> Bool {
        MainActor.assumeIsolated { announce(item.displayVersionString) }
        return false
    }
    nonisolated func updater(_ updater: SPUUpdater, userDidMake choice: SPUUserUpdateChoice, forUpdate item: SUAppcastItem, state: SPUUserUpdateState) {
        if choice == .skip { MainActor.assumeIsolated { found = nil } }
    }

    // GitHub repeats its answer to "which release is the latest" for minutes, a new address each time gets a fresh one
    nonisolated func feedParameters(for updater: SPUUpdater, sendingSystemProfile sendingProfile: Bool) -> [[String: String]] {
        let now = String(Int(Date().timeIntervalSince1970))
        return [["key": "t", "value": now, "displayKey": "Time", "displayValue": now]]
    }
    // never in the middle of a meeting
    nonisolated func updater(_ updater: SPUUpdater, mayPerform updateCheck: SPUUpdateCheck) throws {
        if MainActor.assumeIsolated({ AppDelegate.model.busy }) { throw AppError(L("Đang ghi hoặc đang chép lời. Hãy kiểm tra bản cập nhật sau khi xong.")) }
    }
    nonisolated func updater(_ updater: SPUUpdater, shouldPostponeRelaunchForUpdate item: SUAppcastItem, untilInvokingBlock installHandler: @escaping () -> Void) -> Bool {
        MainActor.assumeIsolated {
            guard AppDelegate.model.busy else { return false }
            AppDelegate.model.whenIdle(installHandler)
            return true
        }
    }
    nonisolated func updater(_ updater: SPUUpdater, didAbortWithError error: Error) { Log.write("update: \(Log.code(error))") }
    nonisolated func updater(_ updater: SPUUpdater, willInstallUpdate item: SUAppcastItem) { Log.write("installing \(item.displayVersionString)") }
}

/// The announcement in the window. Not during a meeting.
@MainActor struct UpdateBar: View {
    @ObservedObject var updater = Updater.shared
    let busy: Bool
    var body: some View {
        if let v = updater.found, !busy {
            HStack(spacing: 10) {
                Label("Đã có MeetingNote \(v)", systemImage: "arrow.down.circle.fill").font(.callout.bold())
                Spacer()
                Button("Xem và cập nhật") { updater.check() }
                Button { updater.hide() } label: { Image(systemName: "xmark") }.buttonStyle(.borderless).help("Để sau").accessibilityLabel("Để sau")
            }.padding(.horizontal, 12).padding(.vertical, 8).background(Color.accentColor.opacity(0.15))
        }
    }
}
