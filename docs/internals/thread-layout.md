# 线程分工：主线程只管界面和信令

> **状态：2026-12-16 设计稿。C 已做完；A 做完了（文件、文件夹、安卓选的文件都在传输 isolate 里收发；限速放行挪进 worker 是可选的后续）；B 做了实时 isolate 宿主、键鼠的 UDP 和发送端路由、macOS 和 Linux 的捕获直达和被控端注入；Windows 的注入和捕获直达写了，还没在 Windows 上编译和测试，Windows 的捕获判断仍在窗口线程上。** 按 C → A → B 的顺序做，每做完一步，这页就改成「现在怎么工作」，量到的数写进 `docs/records/`。

起因和实测见 [2026-12-16 的记录](../records/2026-12-16-transfer-cpu-pointer.md)。一句话：接收端收文件时，CPU 大部分不是花在解密和校验上，而是花在把数据在线程之间搬来搬去、以及每次进度都重建整个界面上；而界面线程就是系统主线程，指针的注入也在上面，窗口一在前台，指针就掉帧。

## 原则

1. **主 isolate 只做界面和信令。** 握手、控制消息、状态机、数据库写入的决定留在这里；它从各条数据路径每秒最多收几次状态和进度。
2. **数据路径各在自己的线程。** 文件的数据面在传输 isolate；键鼠（以后也包括声音和麦克风）在实时 isolate；系统输入的捕获和注入在各平台的原生线程。
3. **数据不跨线程复制。** 跨线程只传控制、摘要和计数。一块数据从网络进来到写进磁盘，或者从磁盘读出到写进网络，都在同一个 isolate 里完成，缓冲区尽量复用。
4. **界面按需重建。** 进度这种高频的东西只重画它自己那一块，不让整页 `setState`。
5. **做完一步量一步。** 目标和测法见下。

为什么不能靠关掉 Flutter 的线程合并：三个桌面平台在 Flutter 3.41 上都默认把界面线程和平台线程合成一个，Windows 分开运行的模式已标为以后删除；而且就算分开，移动包在注入之前也还要经过 Dart 主 isolate，界面一忙照样排队。

## 现状

| 路径 | 现在在哪 | 问题 |
| --- | --- | --- |
| 收文件 | 两端都用 `/transfer` 时在传输 isolate 里校验、写盘、算校验；文件夹由传输 isolate 直接交给写文件夹的 isolate（见下面 A 的「收」和「文件夹」）；只走 `/chat` 的对端仍是旧路径：worker 解密后复制一份给主 isolate，主 isolate 写盘，`ParallelStreamingChecksum` 再复制一份给校验 isolate | 只走 `/chat` 的对端每帧还有两次多余的复制 |
| 发文件 | 两端都用 `/transfer` 时在传输 isolate 里读盘（文件夹由读文件夹的 isolate 直接交给它）、组帧、算校验、加密、写出（见下面 A 的「发」和「文件夹」），主 isolate 仍逐帧决定发哪一段；安卓上不能随意定位的文档（管道、虚拟文档）和只走 `/chat` 的对端仍由主 isolate 读，复制给 worker | 主 isolate 仍逐帧参与：界面一忙，链路就要等它 |
| 进度 | 每 100 ms 一个 `TransferSnapshot`，经 `ISocketEvent.onTransferUpdated` 发给所有监听者 | 设备列表页（整个窗口的外壳）每次 `setState`，浮岛和会话页也跟着重建 |
| 键鼠发送 | macOS 事件钩子在主线程的 run loop 上；Windows 钩子在自己的线程，但用 `PostMessage` 交回窗口线程；Linux 捕获线程把事件交回 GTK 主线程。三者都经方法通道 `onInputEvent` 进 Dart 主 isolate，再由 UDP 车道发出 | 主线程忙时事件排队，统计还看不到这一段 |
| 键鼠接收 | UDP 车道（`RemoteInputDatagrams`）在主 isolate，`RemoteInputPlatform.injectEvent` 经方法通道回到平台主线程注入 | 同上，窗口在前台时掉帧的直接原因 |
| 声音、麦克风 | 已在音频 isolate（`lib/audio/audio_media_isolate.dart`），有自己的 UDP 端点 | 只把排队时间报给主 isolate，不受界面影响 |

## 目标

在 2026-12-16 那对设备上（发送端 Mac 走 Wi-Fi，接收端 iMac 走有线）：

- iMac 以约 26 MB/s 收文件，窗口在前台时 Whisper 合计不超过一个核的 20%（现在 82–141%）。
- 传输期间 iMac 上的 Whisper 窗口在前台，指针和最小化时一样顺：人眼看，加上从硬件事件到注入完成的计时，p99 比空闲时多不超过 10 ms。
- 进度条全程平滑，看不出一档一档地跳。
- 有线千兆下文件传输不低于 100 MB/s（Windows 和 Mac 之间，10 月的数是 92 MiB/s，链路 94）。

## C：进度和界面（已做）

现在这样工作：

- `WsSvrManager.dispatchTransfer` 先把每个 `TransferSnapshot` 交给 `TransferProgress`（`lib/state/transfer_progress.dart`），再发给各页面。页面用 `changesShape` 判断：只有状态、最终路径、大小或错误变了才 `setState`，字节数的变化不重建页面。
- 显示进度的地方套一个 `TransferMotion`（`lib/widget/transfer_motion.dart`），它听 `TransferProgress`，算出平滑的进度（`ProgressMotion`），经 `TransferMotionScope` 交给下面的进度条、进度环和文字。它不按屏幕刷新率走，每走 0.3% 更新一次，最多每秒 25 次：按刷新率走时每帧都要重画整个窗口，绘制线程从 17% 涨到 50%。
- 用到它的：会话页的文件卡片、图片视频和音频卡片上的进度环、会话顶部的速度和百分比（`TransferFigures`）、浮岛的进度环；侧栏那一行的百分比直接听 `TransferProgress.percentOf`。浮岛只在状态、名字或整数百分比变了时更新。托盘开着时，外壳在每次报告后推一次托盘状态，没开就不推。
- 进度条（`WhisperProgressBar.following`）跟着值重画，不重建；传输的进度条不用扫过的高光，改成不动的光泽。

实测见[记录](../records/2026-12-16-transfer-cpu-pointer.md)「改了进度刷新之后」。接收端（iMac）还没有用新版本测过。

原来的计划：


- **进度不再广播给整页。** 在主 isolate 里为每个传输放一个可监听的进度值，`onTransferUpdated` 只更新它；只有状态变了（开始、暂停、完成、失败）才通知页面。设备列表页不再因为进度 `setState`。
- **进度条自己动。** 进度条是一个单独的绘制层（`RepaintBoundary` 加 `Ticker`），每帧往最新值平滑靠近，并按当前速度往前推，最多推到下一次报告的预期位置，所以报告之间不会停顿。每帧只重画这一小块，不重建任何列表。
- **文字低频。** 百分比只显示整数；速度和剩余时间每秒更新一次。
- **浮岛。** 保留，按同样的方式只订阅自己的进度。它用的地方多，整体怎么改以后单独做。
- **要改的地方。** `lib/page/deviceList.dart`、`lib/page/conversation.dart`、`lib/new_ui/shell/shell_island_sources.dart`，新的进度条放在 `lib/widget/`。进度条的动效写进 `DESIGN.md` 的组件规则，在 `docs/design/decisions.md` 记一行。
- **怎么量。** 窗口在前台时，在 iMac 上按线程采样，看主线程和绘制线程降了多少，指针顺不顺。

## A：文件数据面进传输 isolate（4–6 天）

协议不变，`/chat` 上的控制消息不变，没有 `/transfer` 能力的对端照旧走现在的路径。

- **收（已做）。** 单个文件在传输 isolate 里收：
  - 准备接收（`_sendFileTransferV3Ready`）时，两端都用 `/transfer`，就由 `file_transfer_worker_receive.dart` 在传输 isolate 里开一个 `FileReceiveSession`（`lib/socket/transfer_file_receive.dart`）。通道是发送方开始发时才建的，所以看的是双方能力，不是通道在不在。
  - 会话自己打开临时文件，先把已有的部分算进 SHA-256，然后逐帧按 `WireInputPolicy.validateFileData` 的规则查序号、偏移、长度和标志。查过的帧从解密出来的那块内存直接写盘、算校验，不再复制给主 isolate。什么时候落盘并请主 isolate 确认，用的是同一个 `IncomingAckClock`。
  - 主 isolate 只收几种消息：进度（最多每 100 ms 一次）；「到这里已落盘」（写数据库、发 `fileAck`）；「收完了，校验值是这个」（照旧核对后发布）；写盘出错；帧乱了序（关掉这个对端的 bulk 通道，和自己收到坏帧时一样）。这些都在这个传输的操作锁里处理，和暂停、取消、出错互斥。凡是主 isolate 原来要关文件的地方（`_closeReceivingTransferFile`），都先关传输 isolate 里的会话、等它写完。
  - 帧要是经 `/chat` 或别的通道到了主 isolate，主 isolate 转交给会话，由会话检查和写盘。
  - 帧的顺序规则（`ReceiveFrameOrder`）单独拿了出来，文件夹的路由用的是同一份。
  - 实测见 [2026-12-16 收文件进传输 isolate](../records/2026-12-16-receive-in-transfer-isolate.md)：每收 1 GiB，主线程从 8.3 降到 5.8 CPU 秒；整个进程没变（36–37），剩下的开销在传输 isolate 里，下一步用 profile 版找。
- **发（已做读盘这一半）。** 两端都用 `/transfer`，源是普通路径（`PathFileTransferSource`）时，第一个窗口在传输 isolate 里开一个 `FileSendSession`（`lib/socket/transfer_file_send.dart`；引擎这边是 `file_transfer_worker_send.dart`）：
  - 会话自己打开文件，按主 isolate 给的偏移、长度和序号读出一帧、写好帧头，再在同一个 isolate 里加密写出。读缓冲区是复用的。
  - 发的时候还不知道校验值的，会话边读边算；跳过和重发的部分，读到时补上，算完整个文件再给出 SHA-256。
  - 主 isolate 的状态机原样不动：限速、序号、窗口、看门狗、停止，每帧只给传输 isolate 一条很小的「发这一段」（`WorkerFileFrame`）。它和别的帧一样走 `TransferChannelManager.sendFrame`：同样的在途限额，第一帧同样等通道建好。只有退回 `/chat` 时，才在主 isolate 读这一帧。
  - 读文件出错和通道出错分开报：读错照旧抛 `FileSystemException`，通道照旧可用。
  - 回环上，主 isolate 的采样（收发两端合计）从 2202 降到 658；发给 iMac 时，同一个程序里新旧两条路轮流跑，主线程每 GiB 少三分之一，整个进程少一成多（[记录](../records/2026-12-16-send-in-transfer-isolate.md)）。
  - 还没做的一半：`TransferPacer` 留在主 isolate（它要看 `LinkDelay`），以后可以只把允许的速率和窗口告诉 worker，由 worker 自己放行，主 isolate 就不必每帧都过问。
- **文件夹（已做）。** 读写文件夹的两个 isolate 不动，传输 isolate 直接和它们交换数据，主 isolate 只收控制消息。没有把读写搬进传输 isolate：它们用的是阻塞的文件调用，一个满是小文件的文件夹要连着开关上千个文件，放进传输 isolate 会卡住同一个 isolate 里的挂载读写和别的通道。
  - 收：准备接收时（`_sendFolderTransferReady`），在传输 isolate 里开一条 `FolderReceiveRoute`（`lib/socket/transfer_folder_receive.dart`），拿着写文件夹那个 isolate 的端口（`FolderReceiveSession.writer`）。路由按 `ReceiveFrameOrder` 查帧，把数据直接交给写入方。写入方从此把「收下了多少」和「落盘到哪」告诉路由，进度、检查点和结束照旧告诉主 isolate，确认也照旧由主 isolate 发。写入方收下一帧，路由才让通道接着读，所以网络不会跑得比磁盘快；写入方在等写入池时会攒着不放。重复的帧让主 isolate 再确认一次，和它自己收到时一样。
  - 发：读文件夹的 isolate 多接一种请求（`readFor`），从别的 isolate 来，答复也送回那里，数据前面留好帧头的位置。传输 isolate 的 `FileSendSession` 对文件夹就这样读（`FileSendSpec.folder`）。读到不可用的文件时，先告诉主 isolate，再交出数据，所以发送端结束时的统计不缺。读文件夹的 isolate 出错时，会告诉所有这样读过它的 isolate，不会让传输 isolate 一直等。
  - 回环上互传 512 MiB 的文件夹（240 个 2 MiB 加 2048 个 16 KiB），主 isolate 的采样从 1180 降到 428，速度从 183–196 升到 214–226 MiB/s（[记录](../records/2026-12-16-folder-in-transfer-isolate.md)）。
- **安卓选的文件（已做）。** 系统选择器给的 `content://` 文档原来每帧都经平台通道读一段：Kotlin 每次打开文档、读、再把字节复制回 Dart 主 isolate。现在第一个窗口时在主 isolate 问一次 `openReadDescriptor`（`AndroidDocumentPickerPlugin.kt`）：Kotlin 打开文档，确认能随意定位（`lseek` 不报错、有大小）后用 `detachFd` 把描述符交出来。描述符跟着 `FileSendSpec.descriptor` 进传输 isolate，由 `FileDescriptorReader`（`lib/helper/file_descriptor_reader.dart`）用 libc 的 `pread` 按偏移读，会话关闭时关掉它。
  - 描述符只有一个主人：送进传输 isolate 之前谁送不出去谁关（`FileSendSpec.release`），送到之后归会话。不能随意定位的文档（管道、虚拟文档）Kotlin 返回空，照旧走平台通道。
  - `pread` 不是 leaf 调用：线程等磁盘的时候，其他 isolate（包括主 isolate）的垃圾回收照常进行。
  - 在两台模拟器上从系统选择器发了一个 3 MB 的文件，走的是 `/transfer`，读是在传输 isolate 的线程上做的，收到的 SHA-256 一致（[记录](../records/2026-12-16-android-content-uri-send.md)）。
- **缓冲。** 加解密本来就是就地进行的（`aead_engine.dart` 的 leaf FFI）。剩下的大块分配在 dart:io 内部：读 socket、拼 WebSocket 消息，`writeFrom` 遇到视图还会再复制一份。所以每帧上限（`fileTransferV3EmitFramePayloadSize`）降到了 128 KiB，让每块都留在新生代：回环上 CPU 少一半、速度翻倍，真机上两端各少四分之一（[记录](../records/2026-12-16-transfer-frame-size-gc.md)）。
- **风险。** 这里动的是数据安全：断点续传、取消时写到一半、Windows 上文件的共享方式、接收完在安卓上登记媒体库。靠现有的 `test/transfer_channel_integration_test.dart` 和续传、完整性测试兜底；状态从主 isolate 挪到 worker 的那部分（谁记着写到了哪里）属于决定发送和停止的状态机，按 AGENTS.md 要有测试覆盖。
- **怎么量。** iMac 按线程采样；1 GiB 实测速度；Windows 和 Mac 有线千兆实测。

## B：键鼠离开主线程（2–3 周）

- **实时 isolate（宿主和键鼠的 UDP、发送端路由已做）。** 现在这样：
  - `RealtimeIsolate`（`lib/realtime/realtime_isolate.dart`）是宿主：第一次用到时起来，打开本 isolate 的加密加速，把各条车道的排队报给主 isolate 的 `LinkDelay`，把日志行交给主 isolate 写。各功能是它的模块：主 isolate 一侧传一个顶层工厂函数过去（`attach`），消息按类型分给各模块。声音（`audio_media_isolate.dart`）是一个模块，原来的音频 isolate 就是它。
  - 键鼠模块（`lib/remote_input/realtime/`）：桌面上启动时就把键鼠的 UDP 端口开在那边（`RemoteInputDatagrams.open`）。控制端每个目标的车道（`RemoteInputLaneTransport`）和路由（`RemoteInputSourceRouter`，从工作区协调器里拆出来的）都在那边；WebSocket 留在主 isolate，该走它的包由那边交回来发。被控端的应答车道也在那边，健康状况每 250 ms 报一次。工作区协调器经 `RemoteInputRouting` 接口只在指针换手时发命令。
  - 不在桌面上、或者实时 isolate 起不来时，全部照旧留在主 isolate。`test/remote_input_lane_test.dart` 的真实套接字用例两种都跑。
  - macOS 的捕获直达（已做，还没在真实使用里验证）：事件钩子在自己的线程和 run loop 上（`RemoteInputCaptureThread.swift`），捕获的状态都在这个线程上读写，方法通道的开始、停止、暂停在主线程上同步交给它做；它不会反过来等主线程。光标的隐藏和显示是主线程的状态，捕获只是按顺序请主线程做。捕获到的事件经 FFI 回调（`RemoteInputFfi`，入口由 `ffiEntryPoints` 给出）直接交给实时 isolate 的 `NativeCallable.listener`；属于那边正在路由的会话就地路由，别的（比如会话页的单设备共享）交回主 isolate 的 `RemoteInputPlatform.inputEvents`。没有回调时（Windows、Linux 还没做）照旧走方法通道。几何改用 CoreGraphics，AppKit 的 `NSScreen` 只在主线程上用。
  - 被控端（macOS 已做，还没在真实使用里验证）：每个包的处理拆成了 `RemoteInputSinkPipeline`（`lib/remote_input/remote_input_sink_pipeline.dart`）：进入时按路由换到对应的显示器、滚动换算、按键翻译、粘贴前等文件、有上限的注入队列（移动和滚动在队列里合并）。原生能直接注入的平台，桌面会话的管道开在实时 isolate 里（`remote_input_realtime_sink.dart`）：UDP 的包直接进那边的合并器，WebSocket 的包由主 isolate 转过去，管道在那个线程上经 FFI 调 `RemoteInputFfi.injectEvent` 注入；Swift 一侧的注入状态由 `injectionLock` 守着，方法通道的开始、更新路由、停止也拿这把锁。管道要主 isolate 做的事（指针进出、粘贴等文件、文本结果、出错）发回来，由协调器照旧处理；从边缘离开仍由原生经方法通道报给主 isolate，主 isolate 问那边要序号再回给控制端。手机的会话（文本、心跳）和别的平台仍在主 isolate 跑同一个管道。`test/remote_input_lane_test.dart` 多了一种：管道在实时 isolate 里，注入换成把事件送回测试。
  - Linux（X11 已在 Arch KDE 上验证，Wayland 的 libei、Mutter 没测）：入口在 `linux/remote_input_ffi.cc`，和 macOS 同一个约定。捕获本来就在自己的线程上，`EmitInputEvent` 先交给 FFI 回调，实时 isolate 没要时照旧经主循环走方法通道。注入在实时 isolate 的线程上调 `InjectEvent`，它从头到尾拿着 `injection_mutex_`，X11 的 `XTest` 连接和 libei 的收发都在这把锁里（`XInitThreads` 在注册时调过）。从边缘离开等通知用 `g_main_context_invoke` 送回主循环。
  - Windows（写了，没在 Windows 上编译和测试）：入口在 `windows/runner/remote_input_ffi.cpp`。注入的状态由一把递归锁守着，方法通道的开始、改路由、注入、停止和解锁后的恢复都拿它；发给 Dart 的调用和无鼠标时画的光标窗口不在窗口线程上时用 `PostMessage` 交回窗口线程（`OnMainThread`）。注入里只有判断是不是按在 Whisper 自己标题栏按钮上的那一次 `SendMessageTimeout` 会等窗口线程，最多 100 ms。捕获事件经 FFI 直达实时 isolate，但 Raw Input、跨边判断和管理员窗口那套（边缘条、前台提示、透明覆盖窗）仍在窗口线程上：那些窗口属于窗口线程，挪走要先把它们和捕获拆开。
  - 还没做的：Windows 真机编译和测试；Windows 的捕获判断离开窗口线程。

原来的设计：现在的音频 isolate 改成实时 isolate：一个宿主，声音、麦克风和键鼠是它的模块，共用 UDP 端点、加密和 `LinkDelay`。键鼠的 UDP 车道、`RemoteInputLaneTransport`、`RemoteInputLaneMerger` 和每个事件的编解码挪进来。会话的开始和结束、工作区和布局（`RemoteInputCoordinator`、`RemoteInputWorkspaceCoordinator`）留在主 isolate，由它把会话密钥、路由告诉实时 isolate。端口号（键鼠默认 10002/udp，声音 10004）不变。
- **为什么放在一起。** 声音的工作（编解码一帧 20 ms 的音频）每次不到 1–2 ms，指针最多被挡这么久；声音有几十毫秒的缓冲，不怕被指针挡。放一起，调速器只看一份 `LinkDelay`，不用再经代理车道每 100 ms 转报一次声音的排队。做完后在同时放声音、传文件、动指针的情况下量一次，声音真的挡到指针再拆开。
- **原生捕获直达。** 各平台的捕获线程通过 Dart 原生端口（`dart_api_dl` 的 `Dart_PostCObject`）把事件直接投给实时 isolate，不再经过平台主线程和方法通道：
  - macOS 的事件钩子挪到自己的线程和 run loop。跨边缘的判断本来就在 Swift 里，跟着走。
  - Windows 的钩子线程直接投递，不再 `PostMessage` 回窗口。
  - Linux 已经有捕获线程，改投递的目标。
- **原生注入。** 实时 isolate 经 FFI 把事件放进每个平台的注入线程：macOS 用 `CGEventPost`；Windows 用 `SendInput`，锁屏服务那条路不变；Linux 的 XTest 在注入线程上用自己的 `Display` 连接，libei 和 Mutter 的连接也归这个线程。
- **控制留在方法通道。** 开始和停止捕获、更新路由这些低频控制仍从主 isolate 走方法通道。
- **退回。** UDP 不可用时，移动包照旧经 WebSocket，由主 isolate 转交。这条路少见，不为它单独做优化。
- **拆文件（macOS 已做）。** 键鼠的 Swift 代码已从 `macos/Runner/MainFlutterWindow.swift` 拆出来：`RemoteInputPlugin.swift`（方法通道、状态、路由），扩展 `RemoteInputCapture.swift`（事件钩子和跨边缘）、`RemoteInputInjection.swift`（注入和从边缘离开）、`RemoteInputKeyboard.swift`（虚拟键盘、快捷键过滤、键码）、`RemoteInputGeometry.swift`（显示器和边缘），以及和声音共用的 `RemoteInputTrace.swift`。只是搬家：行为不变，`private` 改成了模块内可见，因为 Swift 的 `private` 跨不了文件。
- **顺序。** macOS 先做（两台测试机都是 Mac），再做 Windows、Linux。安卓只当触控板，手势本来就在界面线程上，不在范围内。
- **补上计时（macOS 发送端和接收端已做）。** 发送端按硬件事件自己的时间戳计时（macOS `CGEvent` 的 timestamp，Windows `MSLLHOOKSTRUCT.time`，Linux 输入事件的时间），接收端记下注入完成的时间，写进 `remote_input_lane`。这样以后统计能看到现在看不到的那两段。
  - macOS 的捕获用 `eventWallMicros`（`RemoteInputCapture.swift`）把事件上的时间换成墙上时间。这个时间有的系统是开机以来的纳秒，有的是 mach 计数；两种读法里取不到十秒前的那个，都不像就用当下时间，和原来一样。所以发送端的 `wait` 从此包括钩子回调之前在主线程上等的时间。
  - 接收端每注入完一个移动，`RemoteInputManager.noteInjected` 记一次，接收端那一行多出 `injectP50Ms`…`injectMaxMs`：从发送端的时间到注入完，比这次会话最快的一次多等了多久。合并过的移动按其中最早的一个算。`wait` 和 `inject` 两组都有 p99。
  - Windows 和 Linux 的发送端还是回调里打的时间，做到它们时再换。
- **堆是共用的。** 用 `Isolate.spawn` 开的 isolate 和主 isolate 共用一个堆，回收时同组的 isolate 都要停一下。2026-12-16 量到：每帧 512 KiB 时，接收端主 isolate 的采样里将近一半是 `GCOldSpace`（[记录](../records/2026-12-16-transfer-frame-size-gc.md)），所以先把帧降到了 128 KiB。Flutter 里开不了另一个 isolate 组（发布版不支持 `Isolate.spawnUri`），所以实时 isolate 同样会被回收停住。动手前量过一次（[记录](../records/2026-12-16-gc-pauses-other-isolate.md)）：新生代回收确实把同组的别的 isolate 一起停住；在真实的程序里给 iMac 发文件时，这样的回收每秒四次左右，最长 1.4 ms，所以先按 Dart 的实时 isolate 做。B 做完要专门量：指针会不会被回收打断。如果会，就把收 UDP 和注入都放到原生线程上，Dart 只管会话和路由。
- **macOS 量过的效果。** iMac 当被控端、窗口在前台、同时收 1 GiB 时，光标间隔超过 33 ms 的次数从改前的 321 降到 68，p95 从 39 ms 降到 13 ms；被控端统计到注入完成的最长 24 ms，剩下的长间隔在注入之后，原因还没查清（[记录](../records/2026-12-16-pointer-realtime-isolate-effect.md)）。
- **怎么量。** 窗口在前台、传着文件，人眼看；新的计时看 p99。

## 不变的

- 协议、`TransferPacer` 的调速逻辑、`/chat` 回退路径、音频 isolate 现在的行为。

## 已定

- 2026-12-16：浮岛保留，C 里按新方式接进度，整体以后再改。
- 2026-12-16：键鼠和声音、麦克风放在同一个实时 isolate，理由见 B。
- 2026-12-16：原则 1–4 写进了 AGENTS.md 的 Code Organization，新代码先遵守。

## 不考虑的

- **换成 Rust 写核心。** 实测里必要的解密和校验只占一个核的 6–8%，浪费在复制和界面重建上，换语言也要做同样的拆分。代价是每个平台和 CI 多一套工具链，协议逻辑要在两种语言里各维护一份。A、B、C 做完还达不到目标，再拿数据讨论。
- **只靠关掉线程合并。** 理由见上面的原则。
