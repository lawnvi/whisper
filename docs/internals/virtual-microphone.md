# 手机当电脑的麦克风

手机（目前只有安卓）把自己的麦克风送给一台电脑，电脑上任何应用都能选一个叫 "Whisper Microphone" 的麦克风录到它。电脑这一端叫虚拟麦克风，目前有 macOS 和 Linux；Windows 不做（自带虚拟麦克风要微软签名的内核驱动）。可行性实测见 [docs/records/2026-12-14-virtual-microphone-probe.md](../records/2026-12-14-virtual-microphone-probe.md)。

## 走现有的声音组

麦克风就是一个声音组：手机是来源，电脑是唯一的播放端。传输、加密、时钟同步、掉线后由来源接回（[audio-group-recovery.md](audio-group-recovery.md)）都和放声音一样。不同之处只有两处：

- **用途**：offer 和 update 带 `purpose: "microphone"`（`AudioGroupPurpose`，`lib/audio/audio_protocol.dart`）。播放端按用途决定播到哪：声音放到默认输出，麦克风只能放进虚拟麦克风（`VirtualMicrophone.outputFor`）；这台没有虚拟麦克风就回 `groupReject`（`unsupported`），**绝不放到扬声器**。不认识的 purpose 解析时直接报错，不当成声音。
- **能力**：旧版播放端不认识 `purpose`，会照常外放。所以手机只把麦克风发给资料里有 `virtualMicrophoneSinkV1` 的设备；电脑只在虚拟麦克风开着时报这一项（每次发资料前查一次）。

格式是 `AudioStreamFormat.microphone`：Opus，48 kHz 单声道，20 ms 一帧，64 kbps。播放端的音量增益不作用在麦克风上。

播放端在延迟报告（`latencyReport`）里带 `inUse`：此刻有没有应用在用虚拟麦克风录音。手机据此显示"使用中"或"没有应用在用"。旧版播放端不带，手机看到的是"不知道"，不是"没有"。

报告本来一秒一次，带的还是上一次查到的值。为了「自动」（见手机这一端），电脑收着麦克风时 `VirtualMicrophone.watchInUse` 每 250 ms 查一次，一变就立刻补发一份报告（`AudioGroupCoordinator` 里放麦克风的地方起它，播放换掉或停了它自己停）。没有新消息，所以 0.0.63 的电脑也能配合「自动」，只是慢一两秒。

## 电脑这一端：`VirtualMicrophone`

`lib/audio/virtual_microphone.dart` 只认四件事，都在声音的平台通道上，各系统的原生代码自己决定由什么组成：

| 方法 | 含义 |
|---|---|
| `virtualMicrophoneState` | `unsupported` / `off` / `on` |
| `virtualMicrophoneEnable` | 打开或关闭，返回之后的状态 |
| `virtualMicrophoneFeed` | 开着时，往哪个输出放（`startPlayback` 的 `outputDevice`） |
| `virtualMicrophoneInUse` | 有没有应用在录 |

没有实现的系统（Windows、安卓）回 `MissingPluginException`，Dart 当作 `unsupported`。

**同一时间只收一台手机。** 默认谁先连上收谁，别的回 `busy`。设置里「用哪台手机」（`VirtualMicrophonePhoneRow`，存在 `virtualMicrophonePhone`）选了一台后，`AudioGroupCoordinator._handleOffer` 对别的手机一律回 `busy`：各版本的手机见到 `busy` 都会停，不认识的原因反而会让旧手机一直等着重连。选的那台也写进这台电脑的资料（`WirePeerProfile.microphonePhone`，只在开着时有），新版手机先看这一项，不是自己就不发请求，按钮变淡、点了说明原因；旧版手机不认这个字段，照常发、被拒。换了选择时，正在放进来的那台被 `disconnectPlaybackAsSink` 断开（`_letGoOfUnpickedPhone`），资料随即广播给所有连着的设备。选的那台被从设备里删掉后，打开设置时这一项自己回到「任意一台」，否则别的手机永远进不来。

### macOS：Core Audio 驱动

`macos/WhisperMicrophone/WhisperMicrophone.c` 是一个 AudioServerPlugIn，里面两个设备共用一个时钟和一个 16384 帧的环形缓冲：可见的输入设备 "Whisper Microphone"，和隐藏的输出设备（只能按 UID `com.vireen.whisper.microphone.feed` 找到）。Whisper 用 AVAudioEngine 往隐藏设备里放，声音一两个 IO 周期后从输入设备出来；Whisper 和驱动之间没有自己的通信。一个样本读一次就清零，所以没人往里放时麦克风是静音。

- **签名**：自签证书即可，不需要付费账号（2026-12-14 在 macOS 27 上验证）。
- **打包**：`script/build_and_run.sh` 每次构建都运行 `script/build_whisper_microphone.sh --embed`，把驱动放进 App 的 `Contents/Resources`；`sign_app` 先用 App 的证书单独给它签名（`--deep` 管不到 Resources）。
- **安装**：`macos/Runner/VirtualMicrophone.swift`。用 `osascript ... with administrator privileges` 弹一次密码框，以 root 身份运行一段脚本：先把驱动复制到只有 root 能写的临时目录，在那里用 `codesign -R 'certificate leaf = H"…"'` 核对它是用**正在运行的 App 自己的证书**签的，再放进 `/Library/Audio/Plug-Ins/HAL`，然后重启 coreaudiod（所有声音停一两秒）。App 所在的目录当前用户可写，不先核对的话，别的程序可以在用户输密码前把驱动换掉，代码就进了系统的音频服务。ad-hoc 签名的构建拿不到证书，状态是 `unsupported`。
- **状态**：隐藏设备在就是 `on`。

### Linux：两个 PulseAudio 模块

`linux/virtual_microphone.cc` 用 libpulse 加载 `module-null-sink`（`whisper_microphone_feed`，Whisper 往里放）和 `module-remap-source`（`whisper_microphone`，从前者的 monitor 映射出来，应用从它录）。PulseAudio 和 PipeWire 的 pulse 服务都认。

- **代价**：输出列表里会多一个 "Whisper Microphone Feed"。只用 Pulse 接口做不出看不见的输入端：在 PipeWire 1.0.7 上试过建 `Audio/Source/Virtual` 再用 Pulse 播放流指过去（`--device`、`target.object`、`pw-cat --target`）都连不上，播放流不自动连线时根本不走。要藏起来得用 PipeWire 的原生接口自己连线，见存档分支 `wip/phone-camera` 的原型。
- **生命周期**：开关存在本地设置里。开着时，每次启动 `restore()` 建一次，退出时 `close()` 拆掉（设置不变）。异常退出留下的模块下次启动直接用，不重复建。
- **有没有应用在用**：输入源的状态是 `RUNNING`。收着麦克风时一秒问四次，所以 `InUse()` 留着一个连接，不像别的操作每次新建；服务端没了就重连。

## 手机这一端

- `lib/new_ui/sound/microphone_share.dart`：开、关、静音，跟着声音组的状态收尾。连接断开会自己接回；只有停止和拒绝（`unsupported`、`busy`、`permission`、`protocol`）才算关掉。
- `android/.../MicrophoneCapture.kt`：`AudioRecord` 用 `VOICE_COMMUNICATION`，48 kHz 单声道，开系统的降噪和回声消除。静音时放掉麦克风（系统的麦克风指示灯会灭），按原来的节奏送静音帧，电脑那边的麦克风不断；取消静音只是重新打开麦克风，几十毫秒。
- `lib/new_ui/sound/microphone_page.dart`：麦克风页。进来就连上、麦克风关着；按钮以上整块都能按住说话，点一下常开。中间的光球（`voice_orb.dart`，着色器 `assets/shaders/voice_orb.frag`）用 `MicrophoneShare.level` 驱动：开着变彩色，大小、云的速度和外围光晕跟着音量，音量从低点跳起时荡出一圈波纹。外观规则见 `DESIGN.md` 的 `voice-orb`。离开页面时关着就断开，开着就继续，控制交给灵动岛（`lib/widget/island/sources/microphone_source.dart`）和通知。
- **开着时的岛**：`UnifiedForegroundNotification` 里麦克风开着（没静音）时，通知变成实时更新（`setRequestPromotedOngoing`），只剩两行「收音中 · 计时」和对方的名字，按钮只留「静音」；不放大图标，HyperOS 把它画在右边，和左边的麦克风重复（试过，用户嫌难看）；锁屏上那份（`setPublicVersion`，不露设备名）也是实时更新。系统把它画成岛（小米超级岛实测过；OPPO 流体云、vivo 原子岛认不认没测）；小米的胶囊右边是 `shortCriticalText`，由 `MicrophoneIsland.kt` 每秒重发一次写成 0:05。系统不收实时更新的手机，`MicrophoneIsland` 把麦克风放到 Whisper 自己画的悬浮岛上（`IslandOverlay`，要「显示在其他应用上层」），计时每秒更新，带静音和断开。静音就回到普通通知，岛收起来。
- `MicrophoneCaptureService.kt`：类型为 microphone 的前台服务。安卓不给后台应用麦克风，锁屏后要靠它；它必须在 App 在前台时启动，所以从打开到关掉一直开着，不随每次采集起停。
- **自动**（麦克风页的「自动」，`MicrophoneShare.follows`）：按设备记在本地设置里（`microphoneFollowPeers`）。开着时，`inUse` 从别的值变成 `true` 就取消静音，变成 `false` 就静音；按住说话松手后回到这个状态（`rest()`），而不是一律静音；离开页面也不断开。它能在后台和锁屏时打开麦克风，靠的就是上面那个在前台启动、一直开着的服务：组一直连着、送静音帧，取消静音只是重新打开 `AudioRecord`。没有用「电脑叫醒手机、手机再建组」的做法：在后台新建前台服务拿不到麦克风，也不能弹出页面。通知在等的时候写「有应用录音时自动打开」（`MicrophoneNotice.waiting`）。只有手机自己能打开「自动」，电脑那边只报告有没有应用在录。
- **自动连上**（`MicrophoneShare._arm`）：以前「自动」只在进过麦克风页的那次运行里有效，更新、重启、被系统杀掉后，连上电脑也不会自己接上，要再进一次麦克风页（用户装 0.0.64 后就碰到了：Mac 日志里那十几分钟一次麦克风会话也没有）。现在对开着「自动」的电脑，Whisper 在前台、连上它或它的资料刷新时（`AudioGroupCoordinator.peerChanges`），或者 Whisper 回到前台时，自己静音连上。只在前台做，是因为安卓只许在前台启动麦克风类型的前台服务。不弹权限框（没授权就不连），失败不提示（`_gaveUp`，下次回到前台或那台电脑重新连上再试）；手点「断开」（页面、岛、通知都走 `stop()`）后记在 `_letGo`，到那台电脑断开再连上之前不再自己连，进麦克风页手动连就清掉。通知的文字用 App 选的语言（`LocalSetting.localization`）。

## 限制

- 一台设备同时只有一个声音组：手机当麦克风时不能同时播放电脑的声音，电脑收着麦克风时也不能同时共享声音（会回 `busy`）。
- 虚拟麦克风只有 48 kHz 单声道；要别的采样率的应用由系统转换。
- 设备名固定是 "Whisper Microphone"，不随手机改名。

## 测试

几台手机时的取舍（电脑上选，而不是最后打开的接管或手机上改用）记在 `docs/design/decisions.md`。

`test/audio_protocol_test.dart` 覆盖 `purpose` 和 `inUse` 的新旧兼容；`test/audio_group_coordinator_test.dart` 覆盖没有虚拟麦克风时拒收、有时播进它，以及只收选中的那台、换选择时断开原来那台；`test/peer_profile_test.dart` 覆盖 `microphonePhone` 的收发和非法值。自动连上（`_arm`）没有自动测试：它挂在单例和安卓的前台状态上，靠真机验证。原生部分没有自动测试：macOS 驱动和 Linux 模块是在真机上用临时程序验证的，见上面的记录。

接进 Whisper 后在真机上测过（2026-12-14）：小米 17 当 Apple 芯片 Mac（macOS 27）和 Arch Linux（KDE、PipeWire 1.x 的 pulse 服务）的麦克风，两边都录到了手机的声音；Linux 上退出时两个模块都拆掉，重启后自动建回，强杀后留下的模块重启时直接用、不重复建。麦克风页的光球在安卓模拟器上看过浅色和深色。

没测的：Intel Mac、macOS 10.15–26、CI 签的正式包、在设置里点「安装」「卸载」（要管理员密码）、纯 PulseAudio（非 PipeWire）的 Linux、Linux 设置里那一行的样子、真实会议软件、光球在低端手机上的帧率。

「自动」（2026-12-14，小米 17 和 Apple 芯片 Mac）：Mac 上用一个直接打开 Whisper Microphone 的小程序当录音的应用，开始录音后 254 ms 手机打开麦克风，停了 224 ms 后关上（手机的 `dumpsys audio` 记录，两边时钟差不到 50 ms），系统记为没被静音。这两次 Whisper 其实在前台。回到桌面和锁屏时 Whisper 几秒内被 HyperOS 冻结（`GreezeManager ... reason=tobg`、`reason=screen_off`），连接断了，电脑叫不醒它：那次重装把 Whisper 的「无限制」耗电设置清掉了，只加进系统的电池优化白名单不管用。测的时候还发现：电脑音频 isolate 自己的端口（`audio_media_server.dart`）从 11-27 起没有解除认证前的 1 MiB 上限（`NoDelayServerSocket` 要路由自己 `trust`），每条声音连接收满 1 MiB 就被切断，麦克风大约 50 秒断一次、1 秒后由来源接回，正在说的话丢一秒；桌面之间放声音走这个端口时也一样。已改成证明通过后解除，修后同一条连接连着 2.5 分钟、7900 个包没断。用户用微信输入法实测过前台；设成「无限制」后在后台和锁屏时的表现、Linux 上留着的连接和重连，都还没测。
