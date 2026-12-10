import SwiftUI

/// Slim UI: the list column's part of the title bar, beside the traffic lights: the project and its branch.
struct ProjectTitleBar: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        HStack(spacing: 8) {
            ProjectButton()
                .layoutPriority(1)
            if let project = store.currentProject, store.groupInView == nil, !project.needsAccess, !store.gitMissing {
                BranchButton(project: project)
            }
            Spacer(minLength: 0)
        }
        // Clear of the traffic lights.
        .padding(.leading, store.isFullScreen ? 10 : 82)
        .padding(.trailing, 8)
        .frame(height: store.titlebarHeight)
        .background { WindowDragArea() }
        .background(Color.difPanel)
        // The viewer's header ends in the same line below it, which so runs across the window.
        .padding(.bottom, 1)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.difHairline).frame(height: 1) }
    }
}

/// The project on screen (or the group), which drops the projects down. A dot says another project has changes.
private struct ProjectButton: View {
    /// Where it is in the window, for the dropdown to open under it.
    @MainActor static var frame: CGRect?
    @Environment(AppStore.self) private var store
    @State private var hovering = false

    var body: some View {
        let group = store.groupInView
        let project = store.currentProject
        let open = store.popup == .projects
        let changed = store.projects.contains { $0.id != project?.id && !$0.changedFiles.isEmpty }
        Button { store.toggleProjectSwitcher() } label: {
            HStack(spacing: 5) {
                if let group {
                    Image(systemName: "folder").font(.ui(size: 11, weight: .medium)).foregroundStyle(Color.difText2)
                    Text((group as NSString).lastPathComponent).font(.ui(size: 12.5, weight: .semibold))
                } else if let project {
                    ProjectAvatar(name: project.name, icon: project.icon, size: 18)
                        .onAppear { project.lookForIcon() }
                    Text(project.name).font(.ui(size: 12.5, weight: .semibold))
                }
                Image(systemName: "chevron.down").font(.ui(size: 8, weight: .bold)).foregroundStyle(Color.difText3)
                if changed {
                    Circle().fill(Color.difAccent).frame(width: 6, height: 6)
                }
            }
            .foregroundStyle(Color.difText)
            .lineLimit(1)
            .padding(.horizontal, 7)
            .frame(height: UI.s(28))
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(open ? Color.difSelection : (hovering ? Color.difHover : Color.clear)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(store.tip(L("Switch Project", "切换项目"), "view.projects"))
        .background(GeometryReader { proxy in
            Color.clear
                .onAppear { ProjectButton.frame = proxy.frame(in: .global) }
                .onChange(of: proxy.frame(in: .global)) { _, frame in ProjectButton.frame = frame }
        })
    }
}

/// The projects under the project button; with the list hidden, in the window's top left corner. A click outside
/// closes them.
struct ProjectSwitcherLayer: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        GeometryReader { window in
            let top = store.titlebarHeight + 2
            let most = max(0, window.size.height - top - 12)
            ZStack(alignment: .topLeading) {
                Color.black.opacity(0.06)
                    .contentShape(Rectangle())
                    .onTapGesture { store.dismissPopup() }
                dropdown
                    .frame(width: UI.s(320), height: min(most, max(UI.s(160), SidebarView.dropdownHeight(in: store))))
                    .popupPanel(cornerRadius: 12)
                    .offset(x: max(8, ProjectButton.frame?.minX ?? 8), y: top)
            }
        }
    }

    private var dropdown: SidebarView {
        var view = SidebarView()
        view.dropdown = true
        return view
    }
}

/// The branch beside the project. A click opens the branches and commit graph under it.
private struct BranchButton: View {
    let project: Project
    @Environment(AppStore.self) private var store
    @State private var hovering = false
    @State private var frame: CGRect = .zero

    var body: some View {
        let open = store.popup == .gitGraph && store.gitGraph.projectID == project.id
        let lit = hovering || open
        Button {
            store.toggleGitGraph(for: project, anchor: CGPoint(x: frame.minX, y: store.titlebarHeight + 2))
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "arrow.triangle.branch").font(.ui(size: 10, weight: .semibold))
                Text(project.branchLabel).font(.ui(size: 12)).lineLimit(1).truncationMode(.middle)
                if project.activity != nil {
                    ProgressView().controlSize(.mini).scaleEffect(0.7).frame(width: UI.s(10), height: UI.s(10))
                } else {
                    if project.status.ahead > 0 { Text("↑\(project.status.ahead)").font(.ui(size: 11, weight: .medium)).fixedSize() }
                    if project.status.behind > 0 { Text("↓\(project.status.behind)").font(.ui(size: 11, weight: .medium)).fixedSize() }
                }
                if let operation = project.status.operation {
                    Text(operation.title).font(.ui(size: 11, weight: .medium)).foregroundStyle(Color.orange).lineLimit(1).fixedSize()
                }
            }
            .foregroundStyle(lit ? Color.difText : Color.difText2)
            .padding(.horizontal, 6)
            .frame(height: UI.s(28))
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(lit ? Color.difHover : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(store.tip(L("Branches and commit graph", "分支与提交树"), "git.graph"))
        .background(GeometryReader { proxy in
            Color.clear
                .onAppear { frame = proxy.frame(in: .global) }
                .onChange(of: proxy.frame(in: .global)) { _, value in frame = value }
        })
    }
}
