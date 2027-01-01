# 键鼠共享的会话归属与退出

单设备共享与多设备工作区是两种路由方式，不应各自决定能否占用本机键鼠；本机同一时刻只能有一个输入所有者，多设备工作区内部仍可保留多个对端连接。

## 职责

| 模块 | 负责的事情 |
| --- | --- |
| `RemoteInputManager` | 每个对端的协议会话、输入通道及对应剪贴板资源，并持有本机统一的生命周期实例 |
| `RemoteInputLifecycle` | 决定哪个处理器可以启动，阻止重叠占用，统一取消与清理交接 |
| `RemoteInputCoordinator` | 单设备的发送，以及来自控制端的输入接收、按键翻译和注入 |
| `RemoteInputWorkspaceCoordinator` | 多设备连接、屏幕拓扑和输入路由，不再查询另一协调器的状态来决定启动权限 |
| 原生插件 | 执行采集、注入和释放，仅操作请求中指定的会话 |

生产环境两种处理器使用同一个 `RemoteInputManager.shared`，因此共享同一份输入归属；测试应给两种处理器注入同一个管理器，才能验证模式切换。

## 启动与切换

启动先经过统一的生命周期入口；两种模式同时请求时，仅一个能够取得输入归属，另一个收到已有会话的提示。

正在共享的工作区拒绝被控请求；所有目标离线后，工作区可以保留重连计划，但接受新的控制请求前必须先清除旧计划，因此旧对端重新上线不能把本机抢回控制端角色。

处理器保留各自的展示状态和路由数据，输入归属以生命周期模块为准；不要通过修改界面状态绕过启动入口，也不要在网络收包层另写一套忙碌判断。

## 退出与异步回调

停止立即作废当前任务代次，分离事件回调、清空待注入队列并释放原生键鼠；所有停止请求复用同一次清理，即使通知对端失败也要继续释放本机资源。

新的处理器必须等待旧资源清理完成；若原生启动尚未返回，停止操作先释放当前输入，迟到的启动再按原会话编号执行回滚，回滚完成后才允许新处理器占用键鼠。

连接、边缘释放、路由更新和粘贴准备等异步操作在返回后核对任务代次，失效操作不得重新启用状态或覆盖新会话的数据。

主控端无声无息地消失（睡眠、断网，连接没有关）时，被控端只能等 WebSocket 的 ping 超时，15 到 30 秒，这期间主控端按着的键一直按在被控端。手机控制有心跳截止（`_armManualDeadline`）；电脑之间的控制在指针停着时什么都不发，所以由 `RemoteInputControllerWatch` 看 UDP 通道：通道答过一次以后，指针在本机期间连续 3 秒没收到对方的保活（每秒四个），就按 WebSocket 关闭处理，调 `stopLocal`，原生层释放所有按住的键和鼠标键。没有 UDP 通道，或通道从没答过，仍由 WebSocket 决定。被控端停下后主控端看到连接关闭，走原来的目标断开流程。UDP 单独断了而 TCP 还通、又恰好指针在本机时也会这样停下，代价是重新开始一次共享。测试在 `test/remote_input_coordinator_test.dart`（“sink lets go once a heard controller lane goes quiet”）；真机上让主控电脑睡眠没测。

每个对端的停止、断线、拒绝、错误与移出工作区共用资源清理流程；`stopSession` 先将协议会话标记为停止，再关闭通道和清理剪贴板，并按会话编号合并重复清理。

## 锁定（指针留在本机）

打游戏、全屏演示时用：共享继续开着，指针不再穿过边。状态是 `RemoteInputWorkspaceSnapshot.captureLocked`，只由 `RemoteInputWorkspaceCoordinator.setCaptureLocked` 改，随工作区结束，不保存。不改协议，被控端看到的和指针一直在本机一样：武装状态下指针在本机时本来就不发输入，UDP 通道的保活照旧，所以上面 `RemoteInputControllerWatch` 的 3 秒失联判断不受锁定影响（通道的保活由通道自己的计时器发，不依赖原生采集；没有单独测试）。

- **锁定** = 停掉原生采集（`stopCapture`，Windows 上钩子和 raw input 也卸掉），目标、传输通道和被控端会话都不动。没有设成“钩子还在、只忽略边缘”：Windows 的低级钩子在武装期间一直挂在系统输入路径上，锁定正是为了不碰这条路径。
- **解锁** = `_refreshCapture()`，用当时最新的路由映射重新采集。路由更新、目标重连、新目标接受都走 `_refreshCapture()`，锁定时它直接返回，所以这些变化只更新映射，解锁时一起生效。
- 指针在别的设备上（`activePeerId` 非空）时也能锁，这是采集层发 `lock` 原因的常态：贴边时第一个修饰键就会激活采集，等按到锁定组合键，Ctrl、Alt 已经发给对方了。所以 `_takePointerBack` 先把 `_pressedKeyFrames` 里还没松开的键补发成松开（`down: false`），再清掉活动路由、回到 `armed`。停整个会话时这件事由对方的 `stopInjection` 做，锁定不停会话，只能自己发。鼠标键没有补发：用键盘组合键触发时按着鼠标键的情况没处理。请求和路由事件走同一个串行队列，所以“锁定与跨出去同时发生”只会有一个先到；采集停下后已在路上的跨出事件在 `_routeInputEvent` 里丢掉。
- 解锁时原生启动失败按采集失败处理（`_failController`）。
- 快捷键由 `lib/helper/remote_input_lock_hotkey.dart` 通过 `hotkey_manager` 注册，只在工作区存活时持有。默认 `Ctrl+Alt+L`（macOS `⌃⌥L`），用户可以在设置里改，存在 `SharedPreferences` 的 `remote_input_lock_shortcut_v1`，值的类型和截图快捷键共用（`ScreenshotShortcut`，名字是历史遗留）。Linux Wayland 不注册（应用拿不到全局快捷键，宁可不在界面上声称有），设置里也不显示。界面入口见 `docs/design/surfaces.md` 的「键鼠」。
- 改快捷键（`configure`）与注册走同一个串行队列：先向系统注册新的，成功才保存；系统不给或保存失败就把旧的放回去，状态不变。共享没开时也会注册一下再放掉，只为知道系统肯不肯给。冲突检查分两层：本类只拒绝无效组合和快速发送的快捷键；和截图快捷键互斥由设置页的行（`settings_shortcut_rows.dart`）两边各查一次，避免两个类互相引用。录制时两个快捷键都暂停（`shortcutsPaused`），否则按到当前的会直接触发。

**采集层自己认锁定快捷键**。Windows 的键盘钩子在指针贴着共享边或指针在对方时会先拿走所有按键（`IsHookCursorAtCaptureEdge`、`hook_suppress_keyboard_`），在一台 Windows 11 上用模拟的钩子量过：钩子吞掉按键时系统快捷键一次都不触发（[记录](../records/2026-12-02-lock-hotkey-vs-keyboard-hook.md)）。所以：

- Dart 把快捷键用 `startCapture` 的 `lockHotkey` 传下去（“ctrl+alt+l”，小写、`+` 连接，修饰键是 ctrl、alt、shift、meta；键是字母、数字或 F1 到 F12；至少要有 ctrl、alt、meta 之一）。改了快捷键，协调器的 `lockHotkey` 设值会在指针在本机时重新开始采集（`_rearmCapture`），在对方时等下一次开始。
- Windows：`windows/runner/remote_input_hotkey.h` 解析和匹配，钩子里（`LowLevelKeyboardProc`）在退出快捷键旁边算一个 `lock` 标志，吞掉这个键，主线程的 `HandleLowLevelKeyboard` 发 `release` 原因 `lock` 并停采集。macOS：`macos/Runner/RemoteInputHotkey.swift`，`handleEvent` 里在退出快捷键之后判断，`emitCaptureRelease(reason: "lock")`。两处都是原生先停采集再通知，是为了松开快捷键时的按键松开事件不会在边上又把采集激活。Dart 收到 `lock` 原因走 `setCaptureLocked(true)`。
- 匹配只要求列出的修饰键都按着，多按别的修饰键不影响，和退出快捷键一致。键用的是字母的虚拟键（Windows）和物理键码（macOS）；非 QWERTY 键盘上和系统快捷键注册的是不是同一个键，没有核对。
- **Linux 没做**：没有能运行的环境，不敢提交没编译过的 6000 多行插件里的改动。贴边时锁定快捷键在 Linux 上可能没反应，不贴边时系统快捷键（X11）照常。

没做、也没验证：

- 原生这两处各自在 Windows 11（MSVC，`/W4 /WX`，只编译 `remote_input_plugin.cpp`，没有链接）和 macOS（整个工程 Debug 构建）上编译过；解析和匹配逻辑用临时的单独程序测过。没有在真机上按过快捷键，没有端到端地从贴边或指针在对方那里锁定过。
- 解锁时指针正停在边上会立刻能跨出去（`startCapture` 不要求先离开边缘）。
- 锁定和解锁的提示条只在 Whisper 自己的窗口里，全屏玩游戏时看不到；托盘在独占全屏的游戏上大概率也盖不住，没有别的提示方式。
- 没在 Linux 上运行；Windows、macOS 只编译过，没有手动操作过。

测试：`test/remote_input_workspace_coordinator_test.dart` 的 “capture lock” 一组（状态、守卫、失败路径、`lock` 原因的释放、指针在对方时锁定要松开按住的键、`lockHotkey` 传给采集并在变化时重新开始），`test/remote_input_lock_hotkey_test.dart`（何时注册、何时放掉、改快捷键的成功与回滚、按键到物理键的对应）。系统是否真的把组合键给了这个应用，只有真机才知道，没测。

## 手机手动控制

Android 手动控制复用 `RemoteInputCoordinator`、同一个 manager 和 `/input` 通道，与桌面工作区共享输入归属。`manual` 会话不启动桌面输入捕获，不依赖屏幕拓扑，也不启用会话级文件剪贴板联动。接收端支持 macOS、Windows 和 Linux；协议和平台行为详见[桌面接收端说明](../superpowers/specs/2026-10-06-mobile-controller-desktop-receivers.md)。

手机界面和输入逻辑的职责如下，文件均在 `lib/remote_input/`：

| 文件 | 职责 |
| --- | --- |
| `mobile_control_screen.dart` | 控制目标、启停、方向过渡、传感器订阅、亮屏、校准超时和页面生命周期 |
| `mobile_control_keyboard.dart` | 两页键盘布局、平台键帽、组合键选择和长按手势 |
| `mobile_pointer_settings.dart` | 三种速度设置、偏好保存和校准状态展示 |
| `mobile_input_controller.dart` | 输入排序、移动合并、按钮与修饰键状态、重复按键计时和统一释放 |
| `mobile_motion.dart`、`mobile_touchpad.dart` | 体感采样映射与触控手势识别 |

控制页创建并释放输入控制器。键盘和设置组件只展示当前状态并调用控制器，不各自创建会话或持有传感器订阅。设置弹层通过控制器通知重新读取页面的可用状态，打开弹层之后断连仍会禁用校准。

进入键盘、切换键盘页、切换鼠标模式或旋转屏幕前先重置输入。键盘长按识别和控制器共用 400ms 延迟，重复间隔保持 60ms；移动合并间隔和点击后的体感抑制也在控制器集中定义。修改布局时须保留切页、指针取消和失联后的重复按键清理。

一次只控制一台电脑。切换目标先释放旧会话，新目标需手动开始；后台、停止、断连或离开页面走统一清理。文字提交与按键共用有序队列，等待回复期间禁用其他输入，失败或超时保留草稿。心跳和接收超时由 coordinator 管理，不依赖组件是否显示。

[控制器测试](../../test/mobile_input_controller_test.dart)和[手动会话测试](../../test/manual_remote_input_test.dart)覆盖事件顺序、体感映射、修饰键释放、文字回复与失联清理。

## 验证与边界

[生命周期回归测试](../../test/remote_input_lifecycle_test.dart)覆盖同时启动、控制与被控互斥、清理期间交接、迟到原生启动回滚、旧边缘回调、重连计划取消、剪贴板清理和停止通知失败；现有测试继续覆盖输入顺序、队列上限和多屏路由。

这次调整不改变线上协议或平台原生接口，已发布客户端仍使用原有的握手与输入包；自动化测试与构建检查不替代双向截图、粘贴、跨屏和休眠唤醒的实机验收。

2026-09-11 验证：静态分析通过，全量测试 1641 项通过、3 项跳过；macOS arm64、x86_64 Release 构建及现有证书签名检查通过，Linux x86_64 的 55 项相关测试和 Release 构建通过，同步的 8 个源码与测试文件校验一致。

本轮没有执行 Windows 原生构建、跨机桌面操作验收或替换三台设备正在运行的应用；上述结果针对新代码与构建产物，不代表完整实机验证。

慢速粘贴的输入排队体验、临时图片的长期回收是独立的后续事项，不由会话归属模块代管。
