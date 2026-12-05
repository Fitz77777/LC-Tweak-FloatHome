# FloatHome

给 LiveContainer 用的极简悬浮球插件：屏幕上常驻一个深色半透明圆点，中间一圈细白环，**点一下退出当前容器回到 LiveContainer**；多任务窗口在前台时，同时隐藏 LiveContainer 自己的多任务快捷栏与窗口栏，只留下这个圆点。双击圆点会把它展开成一条 App 长条，列出正在运行的 App。

## 功能

| 场景 | 小白点 | 单击 | 双击 | 长按 |
| --- | --- | --- | --- | --- |
| LiveContainer 首页 | 显示 | 无动作（轻微反馈） | 圆点展开为 App 长条 | 打开设置 |
| 多任务任务窗口在前台 | 显示；同时隐藏快捷栏与窗口栏并铺满 | 最小化任务窗口，回首页，进程保留 | 圆点展开为 App 长条 | 打开设置 |
| 经典单任务 Guest | 显示 | 退出容器，回 LiveContainer 首页 | 没有其他运行中的容器，仅反馈 | 打开设置 |
| 插件总开关关闭 | 缩小为设置入口点 | 无动作 | 无动作 | 打开设置 |
| LiveProcess 子进程 | 不创建 | — | — | — |

- 小白点可拖动，松手自动吸附左右边缘，位置会记住。
- 整体透明度 0.9，不自动淡化。
- 双击后圆点会以弹簧动画长成一条竖向长条，运行中的 App 以图标列表展示；点图标切换，点右上角 X 关闭任务。
- 长条打开时点空白处、底部箭头或圆点原来的位置即可收起。
- 为了区分单击和双击，单击退出会有约 0.3 秒延迟。
- 支持深色/浅色模式、减少动态效果、VoiceOver。
- 设置页只有一个总开关，以及版本和操作说明。

## 明确隐藏的范围

- 隐藏：LiveContainer 的多任务**快捷栏**（右侧/左侧悬浮 Dock）和多任务**窗口栏**（标题、关闭/最大化/最小化/画中画按钮、缩放手柄、边框圆角），并把窗口最大化铺满。
- 不隐藏：LiveContainer 底部的「源 / App / 模块 / 设置」导航、导航栏、状态栏和 App 列表。
- 有运行任务时快捷栏保持隐藏（包括 LC 首页）；双击小白点展开自绘的 App 长条；没有任务时恢复 LC 原生状态。

## 隐藏是怎么做的

- 快捷栏：拦截 `showDock` / `showDockFromHidden` / `toggleDockVisibility`，同时**直接隐藏 LC 的 SwiftUI Dock 宿主视图**。即使 LC 从 Swift 直接调用 showDock、绕过 Objective-C 方法替换，宿主视图挂到窗口时也会立即被隐藏。
- 窗口栏：在 `DecoratedAppSceneViewController` 创建并完成视图搭建时立即隐藏标题栏、窗口按钮和缩放手柄，并把窗口最大化，避免打开 App 时先看到窗口栏。
- 兜底：保留 0.5 秒周期检查，处理边缘手势唤出、窗口重建或 LC 版本差异。
- 窗口自身的“放大到全屏”动画仍由 LC 执行。要连这段过渡也去掉，需要进一步接管窗口 layout / scene 几何，复杂度更高，暂未引入。

## App 被系统终止后的恢复

LiveContainer 在 App 被系统终止后，有时会把终止窗口继续留在多任务 Dock 里。之后再点运行，LC 只会把那个“App 已终止”的旧窗口置前并返回，不会启动新进程；只能杀掉 LC 才能恢复。

FloatHome 会检测这种残留窗口：如果多任务窗口的 `isAppRunning` 已经为 NO，并且持续约 1 秒（从未见过运行的窗口给 5 秒宽限），就调用 LC 自己的 `closeWindow` 手动关闭流程，并补一次 `appTerminationCleanUp`，把窗口、Dock 条目和容器注册一起释放。之后直接回 LC 的 App 列表重新运行即可，不需要杀 LC。

这个恢复只覆盖虚拟窗口多任务；iPad 原生系统窗口使用另一套 `MultitaskWindowManager`。

## 安装

有两种用法，按需要选择：

### A. 只在经典单任务 Guest 里用（不需要开发者开关）

1. 在 LiveContainer 的 Tweaks 页面新建插件文件夹 `FloatHome`，导入 `FloatHome-<版本>.dylib`（当前为 `FloatHome-1.0.1.dylib`；文件名带版本号不影响加载，也可以先重命名为 `FloatHome.dylib`）。
2. 执行 LC 的签名操作。
3. 在目标 App 的设置里选择 `FloatHome` 插件文件夹，并确保该 App 没有禁用 TweakLoader。
4. 以经典单任务模式启动，Guest 内出现小白点；单击回 LC 首页，长按进设置。

### B. 宿主 + 多任务隐藏（推荐完整用法）

1. 先用 A 的方式得到**已签名**的 FloatHome dylib。
2. 把签名后的 dylib 复制到 LiveContainer 的全局插件目录：
   - 私有安装：`LiveContainer/Documents/Tweaks/`
   - 共享 App Group 安装：`LiveContainer/Tweaks/`
3. 打开 LiveContainer 的隐藏开发者选项：设置页连续点击版本号 5 次，打开 **Load Tweaks to LiveContainer Itself**。
4. 完全退出并重新打开 LiveContainer。
5. 首页出现小白点。打开一个多任务窗口后，快捷栏和窗口栏会被收起，只剩小白点；双击圆点会展开运行中 App 的长条。

> 该开发者开关会把全局 Tweaks 目录里的**所有**插件都加载进 LiveContainer 宿主，不只 FloatHome。若宿主无法启动，用「文件」App 删除全局目录里的 FloatHome dylib 后重启。

> 如果全局目录里的 dylib 没有签名、或 LC 的签名工具不覆盖全局目录，Guest 可能加载失败。此时回到 A 的方式，或在 LC 中重新签名后再复制。

## 使用

- **单击**：退出当前容器，返回 LiveContainer。
  - 经典单任务模式：LiveContainer 会重启一次进程，当前 App 被结束，数据保留。
  - 多任务模式：当前任务窗口被最小化，进程继续在后台运行。
  - 已经在 LiveContainer 首页时没有可退出的容器，只给一次轻微反馈。
  - 为了区分双击，单击动作会延迟到双击判定失败后执行（约 0.3 秒）。
- **双击**：圆点展开为一条竖向 App 长条，列出正在运行的多任务 App。
  - 点 App 图标：切换并显示该任务，长条收起。
  - 点图标右上角的 X：直接关闭该任务，行会消失、长条自动缩短。
  - 点空白处、点底部箭头或圆点原来的位置：收起长条。
  - 只在 LC 多任务模式下有效；经典单任务 Guest 内没有其他运行中的容器，只给一次反馈。
- **长按**：打开 FloatHome 设置（总开关、版本、操作说明）。
- **拖动**：移动位置，松手吸附到最近的屏幕边缘。
- 关闭总开关后小白点缩成一个小入口点，长按仍能打开设置，避免关掉后无法恢复。

## 构建

版本号唯一来源是仓库根目录的 `VERSION`（当前 `1.0.1`）。每次构建都会：

- 把版本号编译进 dylib（设置页和启动日志会显示）；
- 默认输出文件名带上版本号。

需要 macOS + Xcode 的 iPhoneOS SDK：

```sh
sh Build/build.sh
sh Tests/verify.sh dist/FloatHome-1.0.1.dylib
```

也可以显式指定输出路径，但文件名必须包含当前版本号：

```sh
sh Build/build.sh dist/FloatHome-1.0.1.dylib
```

在没有 iOS SDK 的机器上可以跑一次仅语法检查（使用 `Tests/stubs` 里的最小桩，不产出二进制）：

```sh
sh Tests/syntax-check.sh
```

GitHub Actions（macOS 15）：

- 推送到 `main`：编译并上传 artifact `FloatHome-<版本>`（内含 `FloatHome-<版本>.dylib`），不会自动发布 Release。
- 推送 **与 `VERSION` 一致的 tag**（例如 `1.0.1`）：自动创建 Release，附件名为 `FloatHome-1.0.1.dylib`。tag 与 `VERSION` 不一致时会拒绝发布。

## 兼容性与限制

- iOS 16.0+，arm64，仅支持 LiveContainer 的经典单任务与虚拟窗口多任务。
- iPad 的 `nativeWindow` 系统窗口模式：小白点留在 LiveContainer 主窗口，不会跟随独立系统窗口，因此不接管其界面。
- 多任务隐藏依赖 LiveContainer 的 `MultitaskDockManager` / `DecoratedAppSceneViewController` 运行时接口。LiveContainer 升级后若接口变化，插件会**失败即不接管**：小白点仍可用，但不会隐藏任何界面。
- LiveProcess 子进程内不创建 UI，避免同一屏幕出现两个小白点。
- 若同时安装了 LCFloatingMenu（检测到 `FMManager`），FloatHome 会保持休眠，避免双悬浮球。
- 经典单任务 Guest 内没有其他运行中的容器，双击只会给一次反馈；可切换的 App 列表只在 LC 多任务模式下可用。
- App 长条是模态的：打开时会略微压暗并拦截 App 触摸，收起后恢复。
- X 直接关闭任务，不做二次确认；如果只想返回首页请用单击。
- 为了区分单击和双击，单击退出会有约 0.3 秒延迟。
- 快捷栏的侧边手势仍可能被 LiveContainer 短暂唤出，周期检查会再次收起。
- 真机上的触感、玻璃观感、旋转和窗口几何仍需安装后验收；CI 编译通过不等于真机行为正确。

## 真机验收清单

- [ ] LiveContainer 首页能看到小白点，长按能打开设置，单击只给反馈。
- [ ] 经典 Guest 单击后回到 LiveContainer 首页，重新启动 Guest 后小白点重新出现；双击只给反馈。
- [ ] 多任务打开一个 App 后，快捷栏、标题栏、窗口按钮和缩放手柄消失，窗口铺满。
- [ ] 多任务下单击小白点回到首页，任务仍在后台，快捷栏保持隐藏；双击小白点能展开 App 长条并切回任务。
- [ ] App 长条展开/收起有弹簧动画；点图标能切换，点 X 能关闭任务并缩短长条，点空白或底部箭头能收起。
- [ ] 关闭总开关后 LC 原生界面恢复，小白点变成小入口点；再次长按能打开并重新开启。
- [ ] 底部「源 / App / 模块 / 设置」导航在任何状态下都不受影响。
- [ ] 旋转、横屏、深色模式、减少动态效果下位置与外观正常。
- [ ] 同一时间只有一个小白点。

## 卸载

1. 删除 FloatHome dylib（`FloatHome-1.0.1.dylib`，或你重命名后的 `FloatHome.dylib`；也可以改成 `.disabled` 后缀）。
2. 关闭 **Load Tweaks to LiveContainer Itself**（可选）。
3. 完全重启 LiveContainer。

## 许可

MIT。LiveContainer 内部的类名和选择器仅作为运行时兼容接口使用。
