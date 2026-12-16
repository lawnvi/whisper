# 2026-12-16 发文件进传输 isolate

[线程分工](../internals/thread-layout.md) A 的「发」：单个文件的读盘、组帧、校验和加密都在传输 isolate 里，主 isolate 每帧只说发哪一段。帧已经是 128 KiB（[前一份记录](2026-12-16-transfer-frame-size-gc.md)）。

## 回环

两个 `WsSvrManager` 在同一个测试进程里，走真实的回环连接和 `/transfer`，互传 1 GiB（JIT，`flutter test`）。CPU 是收发两端合计。

| 发送 | 用时 | 速度 | 整个进程 CPU |
| --- | --- | --- | --- |
| 主 isolate 读盘（改动前） | 3.6 s、3.5 s | 282、295 MiB/s | 7.6 s、7.3 s |
| 传输 isolate 读盘 | 3.5 s、3.5 s、3.7 s | 294、292、276 MiB/s | 6.7 s、6.7 s、7.0 s |

用 VM 的 CPU 采样器（每 0.5 ms 一次）看主 isolate：

- 改动前（帧还是 512 KiB 那次）：2202 个样本。其中有老年代回收、`TransferableTypedData` 复制、大块分配和内存搬移。
- 改动后：658 个样本。这几项都没有了，剩下的是控制逻辑，以及测试框架自己的开销（`StackTrace.current` 来自测试用的 `stack_trace`）。
- 两个传输 isolate 里，大头是原生的加解密和 SHA-256。

后来又让这些帧走通道的在途限额（`TransferChannelManager.sendFrame`）。那时机器上另有编译在跑，负载 8–15，同一份代码单跑一次从 123 到 229 MiB/s 都有。两个版本轮流各跑四次：改前 135–229、改后 147–227 MiB/s，看不出差别。

## 发给 iMac

这台 Mac 的调试版发 1 GiB 给 iMac（旧发布版，收得慢，约 25–33 MiB/s），不用人操作。用 `ps` 读两次 CPU 时间，相减。

不同会话之间的绝对数不能比：同一个程序挂上调试器、热重载过以后，各项都会变高。所以用热重载切换新旧两条路（`sendsFilesTo` 临时返回 false），在同一个程序里轮流跑。重载后第一次要重新编译，偏高，下表只列每次重载后的第二次：

| 发送 | 主线程 s/GiB | 整个进程 s/GiB |
| --- | --- | --- |
| 主 isolate 读盘 | 5.20、4.92 | 17.0、16.7 |
| 传输 isolate 读盘 | 3.34、3.37 | 15.0、13.9 |

主线程上剩下的，主要是界面画进度和每帧的控制消息。

## 没测的

- Release 版。这台 Mac 上 Xcode 27 的 dyld 拒绝加载依赖里的 Rust 过程宏库，打不出 profile 和 release 包，只测了调试版。
- 退回 `/chat` 只用临时测试测过：把每一帧都强制走 `/chat`，32 MiB 的文件完整到达，校验通过。
- Windows、Linux、安卓。安卓选的文件（`content://`）仍由主 isolate 经平台通道读。
