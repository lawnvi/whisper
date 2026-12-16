# 2026-12-16 传输帧的大小和垃圾回收

收文件挪进传输 isolate 之后，整个进程的 CPU 没少（[那次的记录](2026-12-16-receive-in-transfer-isolate.md)）。这次查剩下的 CPU 花在哪里，发现一大块是垃圾回收：每帧经过的缓冲区超过 256 KiB，就直接分配在老年代。把每帧上限从 512 KiB 降到 128 KiB 以后，两端的 CPU 都明显少了。

## 回环：两个实例在一个测试进程里

两台 `WsSvrManager` 走真实的回环连接和 `/transfer`，互传 1 GiB（JIT，`flutter test`）。CPU 是收发两端合计。

| 接收走哪条路 | 每帧上限 | 用时 | 速度 | 整个进程 CPU |
| --- | --- | --- | --- | --- |
| 传输 isolate | 512 KiB | 7.5 s、9.0 s | 136、114 MiB/s | 15.3 s、19.6 s |
| 传输 isolate | 128 KiB | 3.6 s、3.5 s | 282、295 MiB/s | 7.6 s、7.3 s |
| 主 isolate（旧路径） | 512 KiB | 4.5 s、4.5 s | 226、226 MiB/s | 12.3 s、12.2 s |
| 主 isolate（旧路径） | 128 KiB | 6.4 s、4.6 s | 159、224 MiB/s | 14.4 s、10.7 s |

- 帧为 512 KiB 时，收在传输 isolate 里反而比旧路径更费 CPU。原因是解密出来的帧是 WebSocket 消息的一个视图，`RandomAccessFile.writeFrom` 遇到视图会先把数据复制成一块新的 512 KiB。旧路径则是把数据复制到堆外（`TransferableTypedData`），老年代压力反而小一些。
- 帧为 128 KiB 时，这些复制都落在新生代，用完就丢，几乎不花代价。

用 VM 的 CPU 采样器看接收端的传输 isolate（帧为 512 KiB、收 1 GiB）：解密（libsodium 的 `chacha20_encrypt_bytes` 加 `poly1305_blocks`）约 1.2 s，SHA-256 约 0.3 s，内存复制约 0.17 s，其余是读 socket、WebSocket 解掩码和回收。在这台 Apple 芯片的 Mac 上，libsodium 的 ChaCha20 用的是通用 C 实现，Intel 上有 AVX2 版本，所以这一项在 ARM 上（包括安卓）更显眼。

## 真机：这台 Mac 发、iMac 收

- 这台 Mac 是调试版，在 Wi-Fi 上；iMac 是正式版（0.0.6x，还是旧的接收路径）。发的是 1 GiB 随机内容。
- 两边都只读内核记的 CPU 时间（`ps -M` 的第一个线程是主线程，`ps -o time` 是整个进程），没有暂停进程。

| 每帧上限 | 速度 | 这台 Mac 每 GiB：主线程 / 整个进程 | iMac 每 GiB：主线程 / 整个进程 |
| --- | --- | --- | --- |
| 512 KiB | 31.6、33.5 MiB/s | 3.0、3.2 s / 14.4、14.7 s | 10.3 s / 53.7 s |
| 128 KiB | 29.0、26.2 MiB/s | 3.3、3.1 s / 11.1、10.8 s | 11.4 s / 41.5 s |

- 两端的整体 CPU 都少了四分之一左右。速度的差别在同一天 Wi-Fi 的波动之内。
- iMac 的主线程多了约 10%。旧的接收路径每帧都要在主 isolate 上查一次数据库，帧多了查得也多。新版本的接收在传输 isolate 里，没有这一项。发送端的主线程基本没变，等发送也挪进传输 isolate 就不再经过它。
- 旧正式版的 iMac 收 1 GiB 要 42–54 CPU 秒。按 26–34 MiB/s 算，相当于持续占用一个半核以上，和用户在活动监视器里看到的 80–130% 对得上。

## 同一天在真机上收：这台 Mac 收、iMac 发

这台 Mac 是调试版，已经在传输 isolate 里收文件，帧仍是 512 KiB，链路刚好跑到 34 MiB/s。每收 1 GiB 主线程 2.9 s、整个进程 21 s。用 VM 采样器看 20 秒：

- 主 isolate 约占 5% 的核，其中将近一半是 `GCOldSpace`。
- 传输 isolate 约占 22%，大头是 `Socket_Read`，其中又有一大半在等回收（`__psynch_cvwait`）。

同一个 isolate 组里的 isolate 共用一个堆，所以传输 isolate 产生的老年代垃圾，回收时会停住主 isolate。

## 由此定的

- `fileTransferV3EmitFramePayloadSize` 从 512 KiB 改成 128 KiB。这只是发送端的上限，接收端照旧接受协商块大小以内的任何长度，线路格式不变，旧版本照常能收。
- 键鼠的实时路径如果放在 Dart isolate 里，同样会被这个组的回收停住，见[线程分工](../internals/thread-layout.md) B。

## 没测的

- 正式版或 profile 版作为接收端，用的是新的接收路径。这台 Mac 上编不出 profile 版：Xcode 27 链出来的 Rust 过程宏库，系统加载时报 "mis-aligned LINKEDIT string pool"。调试版能编，只是因为 Rust 部分以前编过、有缓存。
- Windows、Linux、安卓。安卓上的解密同样是 libsodium 的通用 C 实现。
