# 局域网互传 · AreaNet Transfer

[English](README.md) · **简体中文**

手机、平板和电脑连上同一局域网，就能互传文件、文件夹、照片、视频、文字和链接。传输无需账号或互联网连接。只有一台设备安装了应用时，另一台也可以扫码，在浏览器里收发文件。

## 下载

| 平台 | 下载方式或发布状态 |
| --- | --- |
| Android | [下载 APK](https://github.com/Kane1688/AreaNetSend-Releases/releases/latest/download/areanetsend-android.apk) |
| Windows x64 | [标准安装包](https://github.com/Kane1688/AreaNetSend-Releases/releases/latest/download/areanetsend-windows-x64.exe) · [测试签名安装包](https://github.com/Kane1688/AreaNetSend-Releases/releases/download/v0.1.0/areanetsend-windows-x64-test-signed.exe) |
| iPhone 和 iPad | [从 App Store 安装](https://apps.apple.com/app/id6831014338) |
| HarmonyOS | 原生鸿蒙版审核中 |
| macOS | 独立安装包暂不可下载 |
| Linux x64 | [下载 Debian 安装包（.deb）](https://github.com/Kane1688/AreaNetSend-Releases/releases/download/v0.1.0/areanetsend-linux-x64.deb) |

Windows 标准安装包未签名。测试签名版在同一个 v0.1.0 安装包上加签了项目的 Authenticode 自签 Debug 证书，Windows 默认不信任该证书。[发布说明与 SHA-256 校验值](https://github.com/Kane1688/AreaNetSend-Releases/releases/tag/v0.1.0) · [官网平台下载页](https://www.wenran.com.cn/areanetsend/#downloads)

Linux 安装包由 r106 构建，适用于带 WebKitGTK 4.1 的 Debian 12 x86-64。在下载目录运行 `sudo apt install ./areanetsend-linux-x64.deb` 即可安装应用及依赖。

## 第一次传文件

让两台设备连上同一个 Wi-Fi 或可互通的局域网。身边没有路由器时，可以在手机上开启热点，让另一台设备加入。

- **两台设备都装了应用。** 打开「发送」，选好文件，再点选附近的设备。如果列表里找不到对方，可以输入对方的局域网 IP 地址。接收方可以勾选需要的文件并指定保存位置。
- **对方使用浏览器。** 在应用里打开传输二维码，让对方扫码。对方可以先加入，等你选好文件再下载，也可以直接从同一网页选文件传回。

## 日常使用

- **发送整个文件夹。** 接收后保留原来的子目录结构。收到一批文件时，也可以只勾选需要的几项。
- **在手机上复制，到电脑上粘贴。** 点「剪贴板」即可发送刚复制的文字、链接、图片或可读取的文件。两端都支持该剪贴板类型时，接收后可以直接在目标应用里粘贴。
- **从历史记录找回内容。** 历史页会显示进度，以及已完成、失败或取消的传输。可以从记录打开收到的文件，也可以再次复制对方发来的文字。
- **再次连接常用设备。** 经常互传的设备可以加入收藏。部分 Android 设备还能在应用中创建热点，向对方出示入网二维码，省去手动输入 Wi-Fi 密码的步骤。

## 客户端源码

本仓库从 r106 中选取了 Android、iOS 和 HarmonyOS 宿主代码、Tauri/Vue 桌面组件、测试和应用图标。构建完整客户端还需要私有共享模块和构建配置。[浏览源码说明](source/README.zh-CN.md)
