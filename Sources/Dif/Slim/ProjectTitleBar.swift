import SwiftUI

/// Slim UI: the list column's part of the title bar, beside the traffic lights: the project and its branch.
struct ProjectTitleBar: View {
    /// Without the panel and the line under it: over a notice that fills the window, where there is no list.
    var bare = false
    @Environment(AppStore.self) private var store

    var body: some View {
        // A long name takes at most three fifths of the row, cut in the middle, so the branch always shows: its name
        // as far as it fits, and its icon whatever happens.
        GeometryReader { row in
            HStack(spacing: 8) {
                WidthCap(most: max(UI.s(80), row.size.width * 0.6)) { ProjectButton() }
                    .layoutPriority(1)
                if let project = store.currentProject, store.groupInView == nil, !project.needsAccess, !store.gitMissing {
                    BranchButton(project: project)
                }
                Spacer(minLength: 0)
            }
            .frame(height: row.size.height)
        }
        // Clear of the traffic lights.
        .padding(.leading, store.isFullScreen ? 10 : 82)
        .padding(.trailing, 8)
        .frame(height: store.titlebarHeight)
        .background { WindowDragArea() }
        .background(bare ? Color.clear : Color.difPanel)
        // The viewer's header ends in the same line below it, which so runs across the window.
        .padding(.bottom, bare ? 0 : 1)
        .overlay(alignment: .bottom) { if !bare { Rectangle().fill(Color.difHairline).frame(height: 1) } }
    }
}

/// The project on screen (or the group), which drops the projects down. A dot says another project has changes.
private struct ProjectButton: View {
    @Environment(AppStore.self) private var store
    @State private var hovering = false

    var body: some View {
        let group = store.groupInView
        let project = store.currentProject
        let open = store.popup == .projects
        // The dot: how many other projects have changes, said in the tooltip, which a dot alone would not.
        let changed = store.projects.filter { $0.id != project?.id && !$0.changedFiles.isEmpty }.count
        Button { store.toggleProjectSwitcher() } label: {
            HStack(spacing: 5) {
                if let group {
                    Image(systemName: "folder").font(.ui(size: 11, weight: .medium)).foregroundStyle(Color.difText2)
                    Text((group as NSString).lastPathComponent).font(.ui(size: 12.5, weight: .semibold))
                        .truncationMode(.middle)
                } else if let project {
                    ProjectAvatar(name: project.name, icon: project.icon, size: 18)
                        // Each project picked, not only the first: the avatar stays on screen when the project changes.
                        .task(id: project.id) { project.lookForIcon() }
                    Text(project.name).font(.ui(size: 12.5, weight: .semibold))
                        .truncationMode(.middle)
                }
                Image(systemName: "chevron.down").font(.ui(size: 8, weight: .bold)).foregroundStyle(Color.difText3)
                if changed > 0 {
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
        .help([group ?? project?.url.displayPath,
               changed == 0 ? nil : changed == 1 ? L("Another project has changes", "另有 1 个项目有改动")
                                                 : L("\(changed) other projects have changes", "另有 \(changed) 个项目有改动"),
               store.tip(L("Switch Project", "切换项目"), "view.projects")]
            .compactMap { $0 }.joined(separator: "\n"))
        .background(GeometryReader { proxy in
            Color.clear
                .onAppear { SlimUI.anchors[ObjectIdentifier(store), default: .init()].project = proxy.frame(in: .global) }
                .onChange(of: proxy.frame(in: .global)) { _, frame in SlimUI.anchors[ObjectIdentifier(store), default: .init()].project = frame }
                // With the list hidden the dropdown takes the window's top left corner, as its layer says.
                .onDisappear { SlimUI.anchors[ObjectIdentifier(store)]?.project = nil }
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
            let most = max(UI.s(80), window.size.height - top - 12)
            ZStack(alignment: .topLeading) {
                Color.black.opacity(0.06)
                    .contentShape(Rectangle())
                    .onTapGesture { store.dismissPopup() }
                dropdown(most: most)
                    .frame(width: UI.s(320))
                    .popupPanel(cornerRadius: 12)
                    .offset(x: max(8, SlimUI.anchors[ObjectIdentifier(store)]?.project?.minX ?? 8), y: top)
            }
        }
    }

    /// As tall as its rows, a search's included, up to `most`.
    private func dropdown(most: CGFloat) -> SidebarView {
        var view = SidebarView()
        view.dropdown = true
        view.dropdownMaxHeight = most
        return view
    }
}

/// The branch beside the project. A click opens the branches and commit graph under it.
private struct BranchButton: View {
    let project: Project
    @Environment(AppStore.self) private var store
    @State private var hovering = false

    var body: some View {
        let open = store.popup == .gitGraph && store.gitGraph.projectID == project.id
        let lit = hovering || open
        Button {
            store.toggleGitGraph(for: project, anchor: SlimUI.branchAnchor(in: store) ?? CGPoint(x: 0, y: store.titlebarHeight + 2))
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "arrow.triangle.branch").font(.ui(size: 10, weight: .semibold)).fixedSize()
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
        .help(project.branchLabel + "\n" + store.tip(L("Branches and commit graph", "分支与提交树"), "git.graph"))
        .background(GeometryReader { proxy in
            Color.clear
                .onAppear { SlimUI.anchors[ObjectIdentifier(store), default: .init()].branch = proxy.frame(in: .global) }
                .onChange(of: proxy.frame(in: .global)) { _, value in SlimUI.anchors[ObjectIdentifier(store), default: .init()].branch = value }
                .onDisappear { SlimUI.anchors[ObjectIdentifier(store)]?.branch = nil }
        })
    }
}

/// Its content as wide as it wants up to `most`, and no wider: unlike `.frame(maxWidth:)`, which grows to its limit.
private struct WidthCap: Layout {
    var most: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = min(proposal.width ?? most, most)
        return subviews.first?.sizeThatFits(ProposedViewSize(width: width, height: proposal.height)) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
    }
}
