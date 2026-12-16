# 2026-12-16 文件夹进传输 isolate

[线程分工](../internals/thread-layout.md) A 的「文件夹」。读写文件夹的 isolate 不动，传输 isolate 直接和它们交换数据，主 isolate 不再经手文件夹的字节。

## 回环

两个 `WsSvrManager` 在同一个测试进程里，走真实的回环连接和 `/transfer`（JIT，`flutter test`）。传一个 512 MiB 的文件夹：240 个 2 MiB 的文件，加 2048 个 16 KiB 的文件。CPU 是收发两端合计。

改动前（当时的 HEAD）和改动后轮流各跑三次，机器负载约 4–5：

| 版本 | 速度 MiB/s | 整个进程 CPU 秒 |
| --- | --- | --- |
| 改动前 | 187、196、183 | 6.39、6.23、6.60 |
| 改动后 | 226、225、214 | 4.84、4.81、5.13 |

再各开一次 VM 的 CPU 采样器（每 0.5 ms 一次），看主 isolate：

| 版本 | 主 isolate 样本 | 接收端数据库 isolate 样本 |
| --- | --- | --- |
| 改动前 | 1180 | 218 |
| 改动后 | 428 | 34 |

两个传输 isolate 的样本基本没变（各 1200–1340）：数据本来就在那里加解密，现在只是不再绕道主 isolate。

## 没测的

- 真机。这一步没有发文件夹给 iMac，也没请用户发。
- Release 版、Windows、Linux、安卓。
- 只走 `/chat` 的对端照旧走主 isolate，那条路径没变，`test/folder_transfer_connection_integration_test.dart` 跑的就是它。
