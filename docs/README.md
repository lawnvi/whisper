# 文档

每类文档只有一个位置。写之前先看这张表，放错地方的文档会过时也没人发现。

| 位置 | 写给谁、写什么 | 什么时候改 |
| --- | --- | --- |
| `README.md`、`README_en.md` | 第一次来的人：是什么、下载哪个包、快速开始、平台支持、安全说明 | 功能、平台支持或安装方式变了 |
| `docs/user-guide*.md` | 用户：每项功能怎么用 | 行为或界面变了，和代码同一个提交 |
| `docs/troubleshooting*.md` | 用户：出问题时按什么顺序查 | 加了新的诊断或发现了常见原因 |
| `DESIGN.md`、`docs/design/` | 改界面的人：界面规则、各屏规格、决定 | 见 [design/README.md](design/README.md) |
| `docs/internals/` | 开发者：一个子系统现在怎么工作、为什么这样做、怎么验证、还有什么没验证 | 和代码同一个提交；做法废弃了就删掉 |
| `docs/records/` | 带日期的记录：实测数据、审查、调研、实验 | 写完不再改；结论过时，在开头加一句指向新文档 |
| `docs/superpowers/` | 早期的设计稿和实施计划 | 只读的历史，不再往里加 |
| `AGENTS.md`、`CLAUDE.md` | 写代码的人和工具：命令、代码规范、测试规则、架构总览 | 规则或架构变了 |

## 规则

- **用户文档中英两份内容一致。** 改了 `user-guide.md` 就要改 `user-guide_en.md`，README 和排障指南也一样。开发文档和记录只写中文。
- **同一件事只写在一处。** 别处要提就链接过去，不要复制一段。README 只写概要，细节链接到使用指南。
- **文件名用小写英文和连字符。** `docs/records/` 下的文件以日期开头：`2026-11-10-udp-weak-wifi.md`。
- **写路径和类名，不写行号。** 行号一改代码就错了；要指向某个时刻的代码，写提交号。
- **写清楚没做的和没验证的。** 哪个平台没测、哪种情况会退回旧路径，比测过的部分更要写。
- **新功能的设计**写进 `docs/internals/<功能>.md`；实现过程中的实测和比较写进 `docs/records/`，两者互相链接。
- **记录不是承诺。** `docs/records/` 里提到的方案和数字只代表当时，不能当成功能说明引用给用户。
- **用户文档里不写内部名词。** 不出现类名、协议字段和测试文件；用界面上的叫法。
- **不写和别的项目的对比，也不点名别的项目。**

## 目录

**给用户**

- [使用指南](user-guide.md) · [User guide](user-guide_en.md)
- [排障指南](troubleshooting.md) · [Troubleshooting](troubleshooting_en.md)

**开发者：现在怎么工作**

- [声音、键鼠和窗口的媒体连接](internals/media-channels.md)
- [大块数据的独立通道（/transfer）](internals/transfer-channel.md)
- [键鼠和声音的 UDP 通道](internals/udp-lane.md)
- [键鼠共享的会话归属与退出](internals/remote-input-lifecycle.md)
- [电视投屏（DLNA）](internals/cast-receiver.md)
- [两台设备的手工验收](internals/manual-reliability-check.md)
- [网页传输](internals/web-transfer.md)
- [电脑共享的目录和底线](internals/shared-folders.md)
- [手机当电脑的麦克风](internals/virtual-microphone.md)
- [往用户的目录里放文件：不覆盖](internals/file-placement.md)
- [剪贴板同步：发给谁、哪些不发](internals/clipboard-sync.md)
- [线程分工：主线程只管界面和信令（设计稿，做了进度和文件数据面）](internals/thread-layout.md)
- [声音共享：谁负责接着放、按什么时钟](internals/audio-group-recovery.md)
- 界面：[design/README.md](design/README.md)

**记录**

- [2026-09-05 macOS / Windows 局域网验证](records/2026-09-05-lan-transfer-results.md)
- [2026-09-05 大文件完成阶段优化](records/2026-09-05-transfer-completion.md)
- [2026-09-11 键鼠与剪贴板共享稳定性审查](records/2026-09-11-remote-input-stability-review.md)
- [2026-09-17 AirPlay 与 Wi-Fi Direct 投屏实验](records/2026-09-17-cast-experiments.md)
- [2026-10-07 发布前检查与打磨建议](records/2026-10-07-pre-release-review.md)
- [2026-10-09 iOS 与 iPad 验证](records/2026-10-09-ios-validation.md)
- [2026-11-08 手机摄像头、麦克风和电话的方案调研](records/2026-11-08-camera-mic-calls-research.md)
- [2026-11-10 弱 Wi-Fi 上的 UDP 键鼠和声音](records/2026-11-10-udp-weak-wifi.md)
- [2026-11-11 共享声音或键鼠时传输越来越慢](records/2026-11-11-transfer-pacing-live.md)
- [2026-11-12 传文件时给声音和键鼠留一成带宽](records/2026-11-12-transfer-pacing-headroom.md)
- [2026-11-12 留了带宽，指针还是不跟手](records/2026-11-12-transfer-pacing-slices.md)
- [2026-11-12 切成小片之后指针还是掉帧](records/2026-11-12-transfer-pacing-pointer-busy.md)
- [2026-11-12 用户贴的日志：传文件时指针卡在哪](records/2026-11-12-transfer-pacing-user-logs.md)
- [2026-11-12 传文件时按键鼠包排队的时间调速](records/2026-11-12-transfer-pacing-steered.md)
- [2026-11-12 调速按来回算，文件反方向时速度只有一半](records/2026-11-12-transfer-pacing-direction.md)
- [2026-11-13 安全审计与加固](records/2026-11-13-security-audit.md)
- [2026-11-13 提权专项审计](records/2026-11-13-privilege-escalation-audit.md)
- [2026-11-14 共享的目录和锁屏服务自更新的攻防](records/2026-11-14-shared-folders-audit.md)
- [2026-11-27 网络架构、协议与各场景技术方案全局评估](records/2026-11-27-architecture-protocol-review.md)
- [2026-11-27 网络架构、协议和各场景方案评估（Claude）](records/2026-11-27-network-architecture-review-claude.md)
- [2026-11-27 网络架构评估：两份结论的协商稿](records/2026-11-27-network-architecture-consensus.md)
- [2026-12-02 键盘钩子吃掉按键时，系统快捷键还响不响（Windows）](records/2026-12-02-lock-hotkey-vs-keyboard-hook.md)
- [2026-12-16 传文件时 CPU 高，窗口在前台时指针掉帧](records/2026-12-16-transfer-cpu-pointer.md)
- [2026-12-16 收文件进传输 isolate 前后](records/2026-12-16-receive-in-transfer-isolate.md)
- [2026-12-16 传输帧的大小和垃圾回收](records/2026-12-16-transfer-frame-size-gc.md)
- [2026-12-16 发文件进传输 isolate](records/2026-12-16-send-in-transfer-isolate.md)
- [2026-12-16 文件夹进传输 isolate](records/2026-12-16-folder-in-transfer-isolate.md)
- [2026-12-16 安卓选的文件在传输 isolate 里读](records/2026-12-16-android-content-uri-send.md)
- [2026-12-16 垃圾回收会把别的 isolate 停住多久](records/2026-12-16-gc-pauses-other-isolate.md)
- [2026-12-16 键鼠进实时 isolate 之后，收文件时指针还掉不掉帧](records/2026-12-16-pointer-realtime-isolate-effect.md)

各子系统的设计稿和计划在 [superpowers/specs](superpowers/specs) 和 [superpowers/plans](superpowers/plans)，按日期命名。它们记录的是当时的打算，代码和上面的开发文档以现在为准。
