import Combine
import Foundation

/// Windows with the same workspace ID share tab order and addresses. Each
/// session retains its own active tab and its own WebKit views.
@MainActor
final class WindowTabSync {
    private struct TabState: Equatable {
        let id: UUID
        let url: URL
        let group: UUID?
    }

    private struct Entry {
        let session: BrowserSession
        let subscription: AnyCancellable
        var states: [UUID: [TabState]]
    }

    private var entries: [ObjectIdentifier: Entry] = [:]
    private var isSyncing = false

    func register(_ session: BrowserSession) {
        let key = ObjectIdentifier(session)
        guard entries[key] == nil else { return }
        let subscription = session.changes.sink { [weak self, weak session] change in
            guard let self, let session else { return }
            switch change {
            case .tabs, .tab, .structure, .spaces:
                self.changed(session)
            default:
                break
            }
        }
        entries[key] = Entry(session: session, subscription: subscription, states: states(of: session))
    }

    func unregister(_ session: BrowserSession) {
        entries.removeValue(forKey: ObjectIdentifier(session))
    }

    private func states(of session: BrowserSession) -> [UUID: [TabState]] {
        Dictionary(uniqueKeysWithValues: session.spaces.map { space in
            (space.id, space.tabs.map { TabState(id: $0.workspaceSyncID, url: $0.url, group: $0.groupID) })
        })
    }

    private func changed(_ source: BrowserSession) {
        guard !isSyncing else { return }
        let key = ObjectIdentifier(source)
        guard let entry = entries[key] else { return }
        let current = states(of: source)
        let changedIDs = current.keys.filter { entry.states[$0] != current[$0] }
        guard !changedIDs.isEmpty else { return }
        isSyncing = true
        defer { isSyncing = false }
        for id in changedIDs {
            for other in entries.values where other.session !== source && other.states[id] != nil {
                other.session.syncTabs(in: id, from: source)
            }
        }
        for (id, var item) in entries {
            item.states = states(of: item.session)
            entries[id] = item
        }
    }
}
