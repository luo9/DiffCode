import AppKit

/// The slim edition of the interface: the Changes list on the left with the project and its branch above it, the diff
/// on the right. No sidebar, file tree, terminal or choice of layouts.
///
/// Everything it adds lives in this folder; the upstream files only call in, each such line marked `// Slim UI`, so
/// that merging upstream touches as little as possible. See docs/slim-ui.md.
@MainActor
enum SlimUI {
    /// Command ids that belong to what is left out.
    static let droppedCommands: Set<String> = ["view.files", "nav.locate", "view.ignoredFiles", "git.reviewHead",
                                             "nav.findInPath"]

    /// Called once a window is made: no sidebar, one floor plan, and a title bar as tall as the headers.
    static func install(on window: NSWindow, store: AppStore) {
        store.sidebarVisible = false
        if store.settings.layout != .compact {
            store.settings.layout = .compact
            store.settings.save()
        }
        // The empty toolbar upstream puts in for a taller title bar takes the clicks meant for the headers under it;
        // the title bar is made as tall by hand instead, at the height measured with the toolbar.
        window.toolbar = nil
        centerTrafficLights(in: window, height: store.titlebarHeight)
        let names: [Notification.Name] = [NSWindow.didResizeNotification, NSWindow.didBecomeKeyNotification,
                                          NSWindow.didExitFullScreenNotification, NSWindow.didEndLiveResizeNotification]
        // Kept for the window's life: the main window is closed and shown again, the same window.
        for name in names {
            NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak window, weak store] _ in
                MainActor.assumeIsolated {
                    guard let window, let store else { return }
                    centerTrafficLights(in: window, height: store.titlebarHeight)
                }
            }
        }
    }

    /// Where the project and branch buttons are in each window (by its store), for what drops down under them. Per
    /// window: a folder window can be in full screen, its buttons elsewhere than the main window's.
    struct Anchors {
        var project: CGRect?
        var branch: CGRect?
    }

    static var anchors: [ObjectIdentifier: Anchors] = [:]

    /// Under the branch button, where a click on it opens the branches and commit graph; nil while it is not shown.
    static func branchAnchor(in store: AppStore) -> CGPoint? {
        anchors[ObjectIdentifier(store)]?.branch.map { CGPoint(x: $0.minX, y: store.titlebarHeight + 2) }
    }

    /// Centres the traffic lights in a title bar `height` tall. AppKit lays them out afresh when the window is resized
    /// or leaves full screen, so this is done again then. In full screen they are AppKit's.
    static func centerTrafficLights(in window: NSWindow, height: CGFloat) {
        // AppKit's own views, by their names: a macOS that lays the title bar out otherwise is left alone, its lights
        // where AppKit puts them, rather than having some other view moved.
        guard !window.styleMask.contains(.fullScreen),
              let close = window.standardWindowButton(.closeButton),
              let container = close.superview?.superview, let frame = container.superview,
              String(describing: type(of: container)).contains("TitlebarContainer") else { return }
        container.frame = NSRect(x: 0, y: frame.bounds.height - height, width: frame.bounds.width, height: height)
        let buttons: [NSWindow.ButtonType] = [.closeButton, .miniaturizeButton, .zoomButton]
        for (index, type) in buttons.enumerated() {
            guard let button = window.standardWindowButton(type) else { continue }
            button.setFrameOrigin(NSPoint(x: 13 + CGFloat(index) * 20, y: ((height - button.frame.height) / 2).rounded()))
        }
    }

    /// Upstream's commands without what is left out: no floor plans, file tree or AI review (which runs in a terminal);
    /// the sidebar's keys drop the projects down.
    static func commands(_ commands: [AppCommand], store: AppStore) -> [AppCommand] {
        commands.compactMap { command in
            // Upstream's own filter for editions without a terminal reaches only part of its list: view.terminal slips by.
            if droppedCommands.contains(command.id) || command.id.hasPrefix("view.layout.") { return nil }
            if command.group == .terminal || command.id == "view.terminal" { return nil }
            switch command.id {
            case "nav.file":
                return AppCommand(id: command.id, title: L("Go to Changed File…", "查找改动文件…"), symbol: command.symbol,
                                  group: command.group, key: command.key, modifiers: command.modifiers, action: command.action)
            case "view.projects":
                return AppCommand(id: command.id, title: L("Switch Project…", "切换项目…"), symbol: "folder", group: command.group,
                                  key: command.key, modifiers: command.modifiers) { [weak store] in store?.toggleProjectSwitcher() }
            case "git.graph":
                // ⌥⌘B opens the graph under the branch button, as a click on it does, not in the window's corner.
                return AppCommand(id: command.id, title: command.title, symbol: command.symbol, group: command.group,
                                  key: command.key, modifiers: command.modifiers, separatorBefore: command.separatorBefore,
                                  isEnabled: command.isEnabled) { [weak store] in
                    guard let store else { return }
                    if store.popup != .gitGraph, let project = store.currentProject, let anchor = branchAnchor(in: store) {
                        store.toggleGitGraph(for: project, anchor: anchor)
                    } else {
                        command.action()
                    }
                }
            default:
                return command
            }
        }
    }

    /// What the file search goes through, so that it opens diffs and never a plain file over them: the files changed,
    /// or while comparing, those that differ.
    static func changes(of project: Project) -> [FileChange] {
        project.comparison != nil ? project.compareChanges : project.changedFiles
    }

    static func changeKinds(of project: Project?) -> [String: FileChange.Kind] {
        Dictionary((project.map(changes) ?? []).map { ($0.path, $0.kind) }, uniquingKeysWith: { first, _ in first })
    }

    /// A file picked in the search is shown in the Changes list too, also when the Log was up.
    static func showChangesList(of project: Project, in store: AppStore) {
        project.tab = .changes
        store.listVisible = true
    }

    /// Settings' note under the AI command: it only writes commit messages here, the review (in a terminal) being left out.
    static var aiCommandNote: String {
        L("Writes commit messages (✨ by Commit). It runs on this Mac; DiffCode stores no keys",
          "生成提交说明（提交按钮旁的 ✨）。命令在本机运行，DiffCode 不保存任何密钥")
    }

    /// "Stop Tracking and Add to .gitignore" in the Changes list, which had it in the file tree.
    static func addUntrackItem(_ row: ChangeRow, in project: Project, store: AppStore, to menu: NSMenu) {
        guard let target = untrackTarget(for: row) else { return }
        menu.addItem(ClosureMenuItem(L("Stop Tracking and Add to .gitignore…", "停止跟踪并添加到 .gitignore…")) { [weak store, weak project] in
            guard let store, let project else { return }
            store.untrack(target.path, isDirectory: target.isDirectory, in: project)
        })
        menu.addItem(.separator())
    }

    /// What it would take for a row: a changed file git tracks, or a folder of such files; not a deleted file, nor
    /// `.gitignore` itself.
    nonisolated static func untrackTarget(for row: ChangeRow) -> (path: String, isDirectory: Bool)? {
        if let file = row.file {
            guard file.kind != .untracked, file.kind != .deleted, file.path != ".gitignore" else { return nil }
            return (file.path, false)
        }
        for prefix in ["d:changes:", "d:staged:"] where row.id.hasPrefix(prefix) {
            return (String(row.id.dropFirst(prefix.count)), true)
        }
        return nil
    }
}

extension AppStore {
    /// The project button: drops the projects down, or puts them away.
    func toggleProjectSwitcher() {
        if popup == .projects { dismissPopup() } else { present(.projects) }
    }

    /// A project or group was picked in the dropdown: it closes, and the keyboard goes to the list.
    func closeProjectSwitcher() {
        guard popup == .projects else { return }
        dismissPopup(restoreFocus: false)
        if currentProject != nil { focusList() }
    }
}
