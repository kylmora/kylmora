import Foundation
import Testing
@testable import Kylmora

@Suite("Window workspace copies")
@MainActor
struct WindowWorkspaceTests {
    @Test("Linked windows synchronize tab changes in both directions and select independently")
    func synchronizesTabs() {
        let original = TestSession.make().0
        original.newTab(url: URL(string: "https://example.com")!)
        let copy = BrowserSession(database: nil, sessionStore: TestSession.make().1,
                                  initialSnapshot: original.focusedWorkspaceSnapshot())
        let sync = WindowTabSync()
        sync.register(original)
        sync.register(copy)
        let selected = original.activeTab
        copy.selectTab(copy.activeSpace.tabs[0])
        #expect(original.activeTab === selected)
        original.newTab(url: URL(string: "https://example.org")!)
        #expect(copy.activeSpace.tabs.count == 3)
        copy.closeTab(copy.activeSpace.tabs[1])
        #expect(original.activeSpace.tabs.count == 2)
        copy.activeSpace.tabs[0].load(URL(string: "https://example.net")!)
        #expect(original.activeSpace.tabs[0].url == URL(string: "https://example.net"))
        #expect(original.activeTab?.url == URL(string: "https://example.org"))
    }

    @Test("A new window copies the focused workspace and keeps its selection independent")
    func copiesFocusedWorkspace() {
        let original = TestSession.make().0
        original.newTab(url: URL(string: "https://example.com")!)
        let snapshot = original.focusedWorkspaceSnapshot()
        let store = SessionStore(fileURL: FileManager.default.temporaryDirectory
            .appending(path: "kylmora-window-test-\(UUID()).json"))
        let copy = BrowserSession(database: nil, sessionStore: store, initialSnapshot: snapshot)
        #expect(copy.activeSpace.name == original.activeSpace.name)
        #expect(copy.activeSpace.tabs.map(\.url) == original.activeSpace.tabs.map(\.url))
        #expect(copy.activeTab?.url == original.activeTab?.url)
        copy.closeTab(copy.activeTab!)
        #expect(original.activeSpace.tabs.count == 2)
        #expect(copy.activeSpace.tabs.count == 1)
    }
}
