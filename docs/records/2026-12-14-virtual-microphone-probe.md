# 虚拟麦克风可行性验证：macOS 和 Linux（2026-12-14）

目的：验证不用付费开发者账号、只用自签证书，能不能在 macOS 上做出一个所有应用都能选的虚拟麦克风，让手机或另一台电脑的声音从这里进入会议软件。之前的结论（`wip/phone-camera/README.md`）认为 Mac 麦克风要付费账号，这次验证推翻了这一点。

## 做了什么

- 一个最小的 Core Audio 驱动插件（AudioServerPlugIn，约 500 行 C），装在 `/Library/Audio/Plug-Ins/HAL/`。插件里有两个设备，共用一个时钟和一个 16384 帧的环形缓冲：
  - "Whisper Mic Probe"：可见，只有输入，单声道 48 kHz float32。
  - 一个隐藏的输出设备：不出现在设备列表和系统设置里，只能按 UID 找到。往它里面播放的声音，从上面的麦克风读出来。Whisper 和驱动之间因此不需要另做进程间通信，声音由 Core Audio 自己搬运。
- 签名用本地的自签证书 "Whisper Local Development"（没有 team ID，和发布包用的证书同类），开启 hardened runtime，没有公证。
- 安装用 `osascript ... with administrator privileges`：弹一次系统密码框，复制驱动后执行 `launchctl kickstart -k system/com.apple.audio.coreaudiod`，所有声音会断一两秒。
- 驱动和测试程序的源码只在维护者机器的临时目录，没有进仓库。

## 结果

测试机：MacBook Air（Apple Silicon），macOS 27.0.1。

| 检查 | 结果 |
|---|---|
| 自签插件能否加载 | 能。系统为它启动了 `Core Audio Driver (WhisperMicProbe.driver)` 进程（用户 `_coreaudiod`），空闲时 CPU 约 0% |
| Core Audio 设备列表 | 只出现 "Whisper Mic Probe"（输入 1 路）；隐藏设备不在列表里，按 UID 能找到 |
| AVFoundation（Safari、QuickTime 等用它） | 列为 `AVCaptureDeviceTypeMicrophone` |
| 系统信息 | 列为输入 1 路、48000 Hz、Transport: Virtual |
| 默认输入设备 | 没有被换掉，仍是内置麦克风 |
| 隐藏设备播 440 Hz → 麦克风录 | 电平 0.150，符合 0.3 振幅、一半时间有声的理论值；音调正确 |
| 驱动内延迟（播放回调被调用到录音回调拿到） | 11–22 ms，一到两个 512 帧的缓冲 |
| 没人往隐藏设备播放时 | 麦克风输出静音 |
| 两个程序同时录 | 都拿到完整的声音 |
| `kAudioDevicePropertyDeviceIsRunningSomewhere` | 有应用在录时为 1，没有时为 0，可以据此让手机按需采集 |

## 没测的

- Intel Mac，以及 macOS 10.15–26：驱动按通用二进制、最低 10.15 编译，但只在这一台上跑过。
- 用 CI 的发布证书签名的包：证书类型相同，但不是同一张。
- 真实会议软件（Zoom、腾讯会议、浏览器 getUserMedia）：只测了 Core Audio 和 AVFoundation 的设备列表，以及用 Core Audio 回调录音。
- Whisper 现有的播放路径（AUHAL 指定设备）往隐藏设备里播放：只用 IOProc 测过。
- 48 kHz 以外的采样率：只提供了 48 kHz，应用要 16 kHz 时的表现没看。
- 重启后是否仍然加载；从带隔离属性的 DMG 装（安装脚本会清掉扩展属性）。
- 驱动里 `os_log` 写的日志用 `log show` 查不到，原因没查；做成正式功能前要先解决驱动的诊断日志。
- 会议软件的回声消除在远程麦克风加上网络抖动后的效果。

## Linux（同日下午，Arch Linux，PipeWire 1.0.7 + pipewire-pulse）

目标是只用 Whisper 已经链接的 libpulse，做一个应用能选、但送声音那一端不出现在输出列表里的虚拟麦克风。

| 做法 | 结果 |
|---|---|
| `module-null-sink media.class=Audio/Source/Virtual`，再用 `paplay --device=<它>` 往里放 | 输入源出现了，不是输出；`paplay` 返回成功但录到静音（声音去了别处） |
| 同上，播放流加 `target.object=<它>` | 录到静音，PipeWire 没有建立任何连线 |
| 同上，用 `pw-cat -p --target <它>` | 同样没有连线，静音 |
| 播放流设 `node.autoconnect=false`，再用 `pw-link` 手动连上 | 播放流不连线时不走，30 秒后超时；连上后录到的仍是静音 |
| `module-null-sink`（输出）+ `module-remap-source master=<它>.monitor`（输入） | 能用：放 0.1726 的正弦，从映射出的输入源录到 0.1726 |

所以 Linux 用最后一种，代价是输出列表里多一个送声音的设备。只在开关打开、Whisper 运行期间存在。

用仓库里的 `linux/virtual_microphone.cc` 加一个临时测试程序在同一台机器上跑：建出来、再建一次不出错、空闲时"有应用在用"为否、录音时为是、录到 0.1689（放的是 0.1726）、关掉后状态回到关。`linux/audio_share_plugin.cc` 和它在 `-Wall -Werror` 下都能编过。

没测：纯 PulseAudio（不是 PipeWire）的系统；Linux 端和手机的端到端。
