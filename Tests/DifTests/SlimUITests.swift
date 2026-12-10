import XCTest
@testable import DifKit

/// "Stop Tracking and Add to .gitignore", which the Changes list offers now that there is no file tree.
final class UntrackTargetTests: XCTestCase {
    private func target(_ path: String, _ kind: FileChange.Kind) -> String? {
        let change = FileChange(path: path, oldPath: nil, kind: kind)
        return SlimUI.untrackTarget(for: ChangeRow(id: ChangeRow.fileID(change), depth: 0, kind: .file(change)))?.path
    }

    func testOnlyWhatGitTracksIsOffered() {
        XCTAssertEqual(target("a.txt", .modified), "a.txt")
        XCTAssertNil(target("a.txt", .untracked))
        XCTAssertNil(target("a.txt", .deleted))
        XCTAssertNil(target(".gitignore", .modified))
    }

    func testAFolderOfTrackedChangesIsOffered() {
        let rows = ChangeTree.rows(changes: [FileChange(path: "conf/a.json", oldPath: nil, kind: .modified),
                                             FileChange(path: "tmp/b.log", oldPath: nil, kind: .untracked)],
                                   flat: false, collapsed: [], filter: "", splitUnversioned: true)
        let folders = rows.filter { $0.file == nil }.compactMap { SlimUI.untrackTarget(for: $0)?.path }
        XCTAssertEqual(folders, ["conf"])
    }
}

/// What the slim edition leaves out of the commands, and the sidebar's keys dropping the projects down instead.
@MainActor
final class SlimCommandsTests: XCTestCase {
    func testWhatIsLeftOutHasNoCommand() {
        let ids = AppStore().defaultCommands.map(\.id)
        for gone in SlimUI.droppedCommands { XCTAssertFalse(ids.contains(gone), gone) }
        XCTAssertFalse(ids.contains { $0.hasPrefix("view.layout.") || $0.hasPrefix("term.") || $0 == "view.terminal" })
        XCTAssertTrue(ids.contains("view.projects"))
        XCTAssertTrue(ids.contains("view.changes"))
    }

    /// The commands are built once per set of shortcuts, and built again when the shortcuts change.
    func testCommandsFollowTheShortcuts() {
        let store = AppStore()
        let saved = store.settings.shortcuts
        defer { store.settings.shortcuts = saved }
        store.settings.shortcuts["view.projects"] = nil
        let before = store.shortcutLabel("view.projects")
        XCTAssertFalse(before.isEmpty)
        store.settings.shortcuts["view.projects"] = KeyLabel.describe(key: "j", modifiers: [.command, .option])
        XCTAssertEqual(store.shortcutLabel("view.projects"), "⌥⌘J")
        store.settings.shortcuts["view.projects"] = nil
        XCTAssertEqual(store.shortcutLabel("view.projects"), before)
    }
}
