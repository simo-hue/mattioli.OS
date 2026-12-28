import SwiftUI
import WatchConnectivity
import WidgetKit
import UserNotifications
import WatchKit

@MainActor
final class WatchStore: NSObject, ObservableObject {
    @Published private(set) var journal = Journal()
    @Published private(set) var now = Date()
    @Published var error = false
    @Published var page = 0

    private let file = URL.applicationSupportDirectory.appending(path: "Evolve/journal.json")
    private let session = WCSession.default
    var snapshot: Snapshot? { journal.base.snapshot?.project(now, pending: journal.pending) }

    #if targetEnvironment(simulator)
    private let testSnapshot = ProcessInfo.processInfo.environment["EVOLVE_WATCH_TEST_SNAPSHOT"]
    #endif

    private var waitingForUnlock = false
    private func loadJournal() {
        do {
            if FileManager.default.fileExists(atPath: file.path) {
                journal = try JSONDecoder().decode(Journal.self, from: Data(contentsOf: file))
            }
            waitingForUnlock = false
        } catch {
            // Complete protection can make the outbox unavailable in background.
            // Never replace an unread journal with a fresh, empty one.
            waitingForUnlock = true
        }
    }

    override init() {
        super.init()
        #if targetEnvironment(simulator)
        // Launch a specific tab for UI testing without changing user data.
        if let tab = ProcessInfo.processInfo.environment["EVOLVE_WATCH_TAB"], let index = Int(tab),
           (0...2).contains(index) { page = index }
        // Keep UI tests isolated from the paired phone and the on-disk journal.
        if let testSnapshot {
            var sample = try? JSONDecoder().decode(Snapshot.self, from: Data(testSnapshot.utf8))
            sample?.day = Day.key()
            journal.base = Envelope(scope: "test", snapshot: sample)
            return
        }
        #endif
        do {
            var directory = file.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try directory.setResourceValues(values)
            loadJournal()
        } catch { self.error = true }
        session.delegate = self
        session.activate()
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let actions = [("action_done", L.done), ("action_snooze", L.snooze), ("action_skip", L.missed)]
        center.setNotificationCategories([UNNotificationCategory(identifier: "habit_actions",
            actions: actions.map { UNNotificationAction(identifier: $0.0, title: $0.1) },
            intentIdentifiers: [])])
    }

    @discardableResult
    private func persist(_ next: Journal) -> Bool {
        #if targetEnvironment(simulator)
        if testSnapshot != nil {
            journal = next
            return true
        }
        #endif
        do {
            try JSONEncoder().encode(next).write(to: file, options: [.atomic, .completeFileProtection])
        } catch {
            self.error = true
            return false
        }
        journal = next
        updateWidget()
        return true
    }

    func dismissWarning() {
        var next = journal
        next.warning = false
        persist(next)
    }

    @discardableResult
    func submit(_ edit: Edit, success: Bool = false) -> Bool {
        guard journal.base.snapshot != nil else { return false }
        var next = journal
        next.append(edit)
        guard persist(next) else { return false }
        WKInterfaceDevice.current().play(success ? .success : .click)
        send()
        pull()
        return true
    }

    func refresh() {
        now = .now
        if waitingForUnlock { loadJournal() }
        guard !waitingForUnlock, session.activationState == .activated else { return }
        accept(session.receivedApplicationContext)
        updateWidget()
        send()
    }

    private func accept(_ packet: [String: Any]) {
        guard !waitingForUnlock, let revision = packet["revision"] as? Double,
              revision > (journal.revision ?? 0),
              let data = packet["snapshot"] as? Data,
              let json = try? (data as NSData).decompressed(using: .zlib),
              let envelope = try? JSONDecoder().decode(Envelope.self, from: json as Data) else { return }
        let previousCount = journal.pending.count
        var next = journal
        next.receive(envelope)
        next.revision = revision
        if envelope.scope != journal.base.scope {
            page = 0
            UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        }
        if persist(next) {
            send()
            // Drain the next bounded batch without a 30-second pause on
            // reconnect. No progress means the phone needs time to retry.
            if !next.pending.isEmpty && next.pending.count < previousCount { pull() }
        }
    }

    func request() {
        refresh()
        pull()
    }

    private func pull() {
        guard !waitingForUnlock, session.activationState == .activated, session.isReachable,
              let value = try? journal.outbox() else { return }
        session.sendMessage(["outbox": value], replyHandler: { packet in
            Task { @MainActor in
                self.accept(packet)
            }
        }, errorHandler: { _ in }) // Offline delivery continues via application context.
    }

    private func send() {
        guard !waitingForUnlock, session.activationState == .activated, let value = try? journal.outbox(),
              session.applicationContext["outbox"] as? String != value else { return }
        do { try session.updateApplicationContext(["outbox": value]) }
        catch { NSLog("Watch edits queued (%ld)", (error as NSError).code) }
    }

    private func updateWidget() {
        let data = snapshot.flatMap { try? JSONEncoder().encode($0.summary) }
        guard Summary.defaults?.data(forKey: Summary.key) != data else { return }
        Summary.defaults?.set(data, forKey: Summary.key)
        WidgetCenter.shared.reloadAllTimelines()
    }
}

extension WatchStore: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        Task { @MainActor in self.request() }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        if session.isReachable { Task { @MainActor in self.request() } }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        Task { @MainActor in self.refresh() }
    }
}

// Reuse the mirrored iPhone reminder and category. Only an explicit snooze
// creates a local notification; never schedule a second recurring reminder.
extension WatchStore: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                             didReceive response: UNNotificationResponse) async {
        let content = response.notification.request.content
        guard let payload = content.userInfo["payload"] as? String else { return }
        let fields = payload.split(separator: "|")
        guard fields.count >= 2, fields[0] == "habit" else { return }
        let id = String(fields[1])
        let action = response.actionIdentifier
        let snooze = await MainActor.run {
            self.now = .now
            guard let habit = self.snapshot?.habits.first(where: { $0.id == id }) else { return false }
            if action == "action_snooze" { return true }
            self.page = 0
            if action == "action_done" || action == "action_skip" {
                self.submit(Edit(kind: "habit", id: habit.id, status: action == "action_done" ? "done" : "missed"))
            }
            return false
        }
        if snooze {
            try? await center.add(UNNotificationRequest(identifier: "later-" + id, content: content,
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: 600, repeats: false)))
        }
    }
}
