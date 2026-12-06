import Testing
import AppKit
import UserNotifications
import CMUXMobileCore

#if canImport(cmux_DEV)
@testable import cmux_DEV
#elseif canImport(cmux)
@testable import cmux
#endif

/// Cross-device notification dismiss-sync: the mobile `notification.dismiss`
/// and `notification.reconcile` host verbs, dismiss tombstones, the
/// superseded-banner dismiss buffer, and the authoritative phone badge count.
///
/// Serialized because every case mutates process-wide singletons
/// (`TerminalNotificationStore.shared`, `UserDefaults.standard`); each restores
/// the prior state in a `defer`, but they must not interleave.
@MainActor
@Suite(.serialized)
struct NotificationDismissSyncTests {

    // MARK: - notification.dismiss (cross-device dismiss-sync)

    // MARK: - notification.reconcile (foreground sweep) + unread badge count

    /// markRead leaves a dismiss tombstone, but a later markUnread resurrects
    /// the entry: a currently-unread id must never be reported handled, or the
    /// reconcile sweep would clear a banner the user explicitly un-read.
    @Test func reconcileUnreadEntryBeatsStaleDismissTombstone() throws {
        let store = TerminalNotificationStore.shared
        let previousNotifications = store.notifications
        defer { store.replaceNotificationsForTesting(previousNotifications) }

        let notification = TerminalNotification(
            id: UUID(), tabId: UUID(), surfaceId: UUID(),
            title: "Resurrected", subtitle: "", body: "body",
            createdAt: Date(timeIntervalSince1970: 1_778_000_000), isRead: false
        )
        store.replaceNotificationsForTesting([notification])
        store.markRead(id: notification.id) // records a dismiss tombstone
        #expect(
            store.reconcileHandledNotificationIDs(deliveredIDs: [notification.id])
                == [notification.id.uuidString]
        )

        store.markUnread(id: notification.id)

        #expect(store.reconcileHandledNotificationIDs(deliveredIDs: [notification.id]) == [])
    }

    /// Dismiss tombstones are write-through persisted: a notification dismissed
    /// and fully removed before a Mac relaunch must still reconcile as handled
    /// afterwards, or a phone whose silent dismiss push was dropped would keep
    /// the stale banner forever.
    @Test func dismissTombstonesSurviveStoreReload() throws {
        let store = TerminalNotificationStore.shared
        let previousNotifications = store.notifications
        let tombstoneKey = TerminalNotificationStore.dismissedTombstoneDefaultsKey
        let previousTombstones = UserDefaults.standard.stringArray(forKey: tombstoneKey)
        defer {
            store.replaceNotificationsForTesting(previousNotifications)
            if let previousTombstones {
                UserDefaults.standard.set(previousTombstones, forKey: tombstoneKey)
            } else {
                UserDefaults.standard.removeObject(forKey: tombstoneKey)
            }
            store.reloadDismissedTombstonesForTesting()
        }

        let notification = TerminalNotification(
            id: UUID(), tabId: UUID(), surfaceId: UUID(),
            title: "Cleared before relaunch", subtitle: "", body: "body",
            createdAt: Date(timeIntervalSince1970: 1_778_000_000), isRead: false
        )
        store.replaceNotificationsForTesting([notification])
        store.markRead(id: notification.id) // records a persisted tombstone
        store.replaceNotificationsForTesting([]) // the entry leaves the store entirely

        // The behavior-test analogue of a Mac relaunch: drop the in-memory ring
        // so the next reconcile must re-read the persisted copy.
        store.reloadDismissedTombstonesForTesting()

        #expect(
            store.reconcileHandledNotificationIDs(deliveredIDs: [notification.id])
                == [notification.id.uuidString]
        )
    }

    /// Superseded phone-banner dismissals are deferred behind the (throttled)
    /// replacement push: the buffer must accumulate ids across throttled
    /// supersedes, dedupe replays, and hand everything over exactly once when
    /// the replacement push finally goes out.
    @Test func supersededPhoneDismissBufferAccumulatesAndFlushesOnce() {
        var buffer = SupersededPhoneDismissBuffer()
        let key = SupersededPhoneDismissBuffer.key(tabId: UUID(), surfaceId: UUID())

        buffer.stash(ids: ["a"], forKey: key)
        buffer.stash(ids: ["b", "a"], forKey: key) // replayed "a" kept once

        #expect(buffer.flush(forKey: key) == ["a", "b"])
        #expect(buffer.flush(forKey: key) == [])
    }

    @Test func supersededPhoneDismissBufferIsBoundedAndPerKey() {
        var buffer = SupersededPhoneDismissBuffer()
        let hot = SupersededPhoneDismissBuffer.key(tabId: UUID(), surfaceId: UUID())
        let other = SupersededPhoneDismissBuffer.key(tabId: UUID(), surfaceId: nil)

        buffer.stash(ids: (0..<70).map { "n-\($0)" }, forKey: hot)
        buffer.stash(ids: ["x"], forKey: other)

        let flushed = buffer.flush(forKey: hot)
        #expect(flushed.count == SupersededPhoneDismissBuffer.capacityPerKey)
        #expect(flushed.first == "n-6") // oldest evicted past the cap
        #expect(flushed.last == "n-69")
        #expect(buffer.flush(forKey: other) == ["x"]) // keys independent
    }

    /// Tab-scoped read/clear operations must drain every surface key under the
    /// tab (after them no surface in the tab has an unread entry), while other
    /// tabs' stashes stay put; clear-all/mark-all-read drain everything.
    @Test func supersededPhoneDismissBufferTabAndGlobalFlush() {
        var buffer = SupersededPhoneDismissBuffer()
        let tabA = UUID()
        let tabB = UUID()
        buffer.stash(ids: ["a1"], forKey: SupersededPhoneDismissBuffer.key(tabId: tabA, surfaceId: UUID()))
        buffer.stash(ids: ["a2"], forKey: SupersededPhoneDismissBuffer.key(tabId: tabA, surfaceId: nil))
        buffer.stash(ids: ["b1"], forKey: SupersededPhoneDismissBuffer.key(tabId: tabB, surfaceId: UUID()))

        #expect(buffer.flush(matchingTabId: tabA).sorted() == ["a1", "a2"])
        #expect(buffer.flush(matchingTabId: tabA) == []) // drained exactly once

        #expect(buffer.flushAll() == ["b1"])
        #expect(buffer.flushAll() == [])
    }

    /// The phone badge counts unread notification entries only. Workspace-level
    /// manual unread indicators feed the Mac Dock badge but have no phone banner,
    /// so they must not inflate the phone count.
    @Test func phoneBadgeCountsNotificationEntriesNotWorkspaceIndicators() throws {
        let store = TerminalNotificationStore.shared
        let previousNotifications = store.notifications
        defer { store.replaceNotificationsForTesting(previousNotifications) }

        let tabId = UUID()
        store.replaceNotificationsForTesting([]) // also clears manual unread state
        let dockCountBefore = store.unreadCount

        store.markUnread(forTabId: tabId) // workspace indicator, no entry
        defer { store.markRead(forTabId: tabId) }

        #expect(store.unreadCount == dockCountBefore + 1)
        #expect(store.unreadNotificationCount == 0)
    }
}
