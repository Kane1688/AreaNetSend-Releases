# 局域网互传 · AreaNet Transfer

[English](README.md) · **简体中文**

把手机里的照片和视频传到电脑，也能从电脑发回整个文件夹、文字或链接。连上同一 Wi-Fi 就能传，外出时也可以让对方加入手机热点。文件直接在设备之间传输，无需账号或互联网。支持网页互传的客户端可以出示二维码，对方扫码就能在浏览器里收发文件。

**分批发照片时，看上次发给了哪台设备。** 在 Android 开发版的应用内相册里，照片和视频成功传送后，缩略图和预览会显示「已发送」和最近接收的设备名。下次选照片时，可以对照本机发送历史留下的标记，跳过发过的内容。

## 下载

| 平台 | 下载方式或发布状态 |
| --- | --- |
| Android | [下载 APK](https://github.com/Kane1688/AreaNetSend-Releases/releases/latest/download/areanetsend-android.apk) |
| Windows x64 | [标准安装包](https://github.com/Kane1688/AreaNetSend-Releases/releases/latest/download/areanetsend-windows-x64.exe) · [测试签名安装包](https://github.com/Kane1688/AreaNetSend-Releases/releases/download/v0.1.0/areanetsend-windows-x64-test-signed.exe) |
| iPhone 和 iPad | [从 App Store 安装](https://apps.apple.com/app/id6831014338) |
| HarmonyOS | 原生鸿蒙版审核中 |
| macOS | 独立安装包暂不可下载 |
| Linux x64 | [下载 Debian 安装包（.deb）](https://github.com/Kane1688/AreaNetSend-Releases/releases/download/v0.1.0/areanetsend-linux-x64.deb) |

**Android 版本说明。** 上表的 v0.1.0 APK 支持同一局域网互传。使用手机热点时，先在系统设置开启热点，另一台设备连入后，在应用里刷新设备列表。相册「已发送」标记、应用内开启本地热点和网页传输二维码是后续 Android 开发版加入的功能。

Windows 标准安装包未签名。测试签名版在同一个 v0.1.0 安装包上加签了项目的 Authenticode 自签 Debug 证书，Windows 默认不信任该证书。[发布说明与 SHA-256 校验值](https://github.com/Kane1688/AreaNetSend-Releases/releases/tag/v0.1.0) · [官网平台下载页](https://www.wenran.com.cn/areanetsend/#downloads)

Linux 安装包由 r106 构建，适用于带 WebKitGTK 4.1 的 Debian 12 x86-64。在下载目录运行 `sudo apt install ./areanetsend-linux-x64.deb` 即可安装应用及依赖。

## 第一次传文件

两台设备已经连上同一 Wi-Fi 或可互通的有线局域网时，可以直接选设备或使用网页传输码。

- **没有路由器时，用手机热点。** 在 iPhone、鸿蒙或 Android 手机上，可从系统设置开启个人热点，让另一台设备连接。Android 开发版还可以在支持的机型上直接开启本地热点。对方先扫 Wi-Fi 码加入热点，再扫网页传输码就能用浏览器收发。
- **两台设备都装了应用。** 打开「发送」，选好文件，再点选附近的设备。如果列表里找不到对方，可以输入对方的局域网 IP 地址。接收方可以勾选需要的文件并指定保存位置。
- **对方没装应用。** 连好网络后，在应用里出示网页传输码。对方可扫码打开，也可在电脑浏览器输入码旁的网址。保持同一网页打开，既能下载你发来的文件，也能选择文件传回给你。

## 日常使用

- **发送整个文件夹。** 接收后保留原来的子目录结构。收到一批文件时，也可以只勾选需要的几项。
- **在手机上复制，到电脑上粘贴。** 点「剪贴板」即可发送刚复制的文字、链接、图片或可读取的文件。两端都支持该剪贴板类型时，接收后可以直接在目标应用里粘贴。
- **从历史记录找回内容。** 历史页会显示进度，以及已完成、失败或取消的传输。可以从记录打开收到的文件，也可以再次复制对方发来的文字。
- **再次连接常用设备。** 经常互传的设备可以加入收藏，方便下次选择。

## 客户端源码

本仓库从 r106 中选取了 Android、iOS 和 HarmonyOS 宿主代码、Tauri/Vue 桌面组件、测试和应用图标。构建完整客户端还需要私有共享模块和构建配置。[浏览源码说明](source/README.zh-CN.md)
