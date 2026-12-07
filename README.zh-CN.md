# 局域网互传 · AreaNet Transfer

[English](README.md) · **简体中文**

把旅行照片传到电脑整理，把一整份项目文件夹发给身边的同事，或把手机上刚复制的链接粘进电脑里的文档。局域网互传让文件直接在设备之间传送，无需注册账号或上传到云端。家里用同一 Wi-Fi，外出时也可以连手机热点，没有互联网也能传。

- **照片分几次传，也能看出上次传到了哪。** Android 开发版会根据本机发送历史，在应用内相册的缩略图和预览上标出「已发送」和最近一次成功接收的设备名。下次挑照片或视频时，一眼就知道哪些已经传过。
- **对方扫一个码，就能收文件，也能发回来。** 连上同一网络后，在支持网页互传的客户端出示二维码。对方用浏览器打开，就能在同一页下载你发来的文件，也能把自己的文件传给你，全程只需一方安装应用。
- **整个文件夹一次发，收到后还能按原目录查找。** 两端都用客户端时，接收方可以收下整批，也可以只勾选其中几份。保存下来的文件会保留它们在文件夹里的相对路径。
- **手机上复制，电脑上粘贴。** 点「剪贴板」把刚复制的内容发给选中的设备。电脑接收后，就能把链接粘进文档，或把截图贴进聊天。文字、链接、图片和文件能否粘贴，取决于两端客户端和目标应用支持的格式。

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

先让两台设备连到同一网络。可以都用 Wi-Fi，也可以一台连网线、一台连 Wi-Fi，只要两者在局域网内能互相访问。身边没有路由器时，在手机系统设置里开启个人热点，让另一台设备连进来。

- **两台设备都装了应用。** 打开发送页，选好内容，点「发送」并选择接收设备。接收方勾选需要的文件并确认。找不到设备时，也可以通过局域网 IP 地址添加。
- **对方用浏览器。** 在支持网页互传的客户端出示网页传输码。手机可以扫码，电脑可以在浏览器输入码旁的网址。使用 Android 开发版的应用内热点时，支持的机型会显示两个码。先扫 Wi-Fi 码加入热点，再扫网页传输码打开收发页面。

## 传完之后

- **从历史记录找回内容。** 历史页会显示进度，以及已完成、失败或取消的传输。可以从记录打开收到的文件，也可以再次复制对方发来的文字。
- **再次连接常用设备。** 经常互传的设备可以加入收藏，方便下次选择。

## 客户端源码

本仓库从 r106 中选取了 Android、iOS 和 HarmonyOS 宿主代码、Tauri/Vue 桌面组件、测试和应用图标。构建完整客户端还需要私有共享模块和构建配置。[浏览源码说明](source/README.zh-CN.md)
