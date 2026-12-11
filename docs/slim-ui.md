Slim UI（精简界面，仅 macOS）

左栏看 Changes / Log，右栏看 diff，项目和分支在左栏顶部。去掉了侧边栏、文件树、终端、多布局、顶部项目标签和标题栏右侧按钮。

```mermaid
block-beta
  columns 3
  title["● ● ●  项目 ▾ · 分支"] viewer["diff 表头"]:2
  list["Changes | Log\n变更列表\n提交框"] diff["diff"]:2
```

代码组织

- 新逻辑都在 `Sources/Dif/Slim/`：`SlimUI.swift`（窗口、命令、停止跟踪菜单）、`ProjectTitleBar.swift`（项目按钮、分支按钮、项目下拉）。
- 应用图标改为白底上的合并视图 diff（一行删除、一行增加），改动在 `Scripts/make-icon.swift`（标了 `// Slim UI`），打包时生成。
- `SlimStyle.swift`：Log 页的分区样式（搜索栏下方细线、提交列表与详情之间的深色分隔线、详情区用窗口底色：深色模式下更深，浅色模式下是白色）。
- 上游文件只留接入点，每处都标了 `// Slim UI`，用 `git grep -n "Slim UI"` 能列全。
- 例外是 `SidebarView.swift` 末尾的下拉视图，它要用该文件的私有成员，只能写在那里。下拉里 ↑↓ 只移动高亮、回车才切换项目，高度随搜索结果变化。
- 几处上游文件里的接入点：`Commands.swift` 按快捷键缓存命令列表（提示文字和菜单校验每次都要用）；`Store.swift` 不跑侧边栏里的内存读数定时器；`RootView.swift` 在需要授权的项目上方也放项目按钮。
- 被去掉的功能只是断开入口，代码保留：文件树、终端（`AppEnvironment.hasTerminal` 为 false）、多布局（固定 `compact`，侧边栏不在可显示区域里）、顶部项目标签（`usesTabs` 为 false，设置里去掉「布局」和「项目显示在」两行）。
- `ProxyRelay.swift`、`MermaidLayered.swift` 各有一处拆开的表达式，只是为了让本机 Swift 6.2.4 能编译。上游改到这两处时，用上游版本，编译不过再拆。

| 去掉的 | 替代 |
| --- | --- |
| 项目列表侧栏 | 左上角项目按钮或 `⌃⌘S` |
| 文件树 | `⇧⌘O`；停止跟踪移到变更列表右键 |
| 打开任意文件、在文件中查找 | `⇧⌘O`、双击 `⇧`、`⌘E` 只搜改动文件，选中打开 diff |
| 终端、AI 审查提交 | 无 |
| 布局选择、区域开关按钮 | 菜单、`⌘0`、`⇧⌘F12` |
| 快捷键、设置按钮 | `⌘/`、`⌘,` |

同步上游

```bash
git fetch upstream
git switch slim-ui
git merge upstream/main          # 用 merge，不用 rebase；rerere 会记住解过的冲突
Scripts/slim-check.sh            # 构建、测试、模拟点击
Scripts/build-app.sh             # 打包到 dist/DiffCode.app
```

解冲突的原则：接受上游的改动，再把带 `// Slim UI` 的那一行补回去。合并后看一眼上游新增的界面元素：

- 项目列表（`SidebarView`）新加的按钮会出现在下拉里。
- 新加的命令会出现在菜单里，不要的加进 `SlimUI.droppedCommands`。
- 新的标题栏、布局或终端相关改动，按需在 `SlimUI.install` 里关掉。

`slim-check.sh` 里的点击坐标按 1100×700 窗口写死；上游改了表头高度或按钮位置时，需要同步调整。失败的检查会重跑一次，两次都失败才算失败。

`SlimUI.centerTrafficLights` 依赖 AppKit 标题栏的视图层级（按类名确认是 `NSTitlebarContainerView` 才动手，否则保持系统默认位置）；每次升级 macOS 后看一眼红绿灯是否还和表头居中。
