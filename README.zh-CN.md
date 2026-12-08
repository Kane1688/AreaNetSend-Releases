# 局域网互传 · AreaNet Transfer

[English](README.md) · **简体中文**

局域网互传让手机、平板和电脑直接交换照片、视频、文档、整个文件夹、文字和链接。设备连上同一局域网就能互传，无需注册账号，也不必把文件上传到云端。

## 为什么用局域网互传

- **从原生鸿蒙手机到电脑，跨系统也能传。** 除了原生鸿蒙（HarmonyOS），还支持 Android、iOS、iPadOS、Windows、macOS 和 Linux。手机里的视频可以发到电脑，电脑上的整份文件夹也可以发回手机，并保留文件的目录层级。
- **对方没装应用，扫个码也能收发。** 在支持网页互传的客户端出示传输码。同一网络下，对方用浏览器打开，就能下载你发来的文件，也能在同一页选文件传给你。
- **没有路由器，就用手机热点。** 另一台设备加入热点后，即使没有互联网也能传。Android v0.1.1还能在兼容手机上直接开启本地热点，对方先扫 Wi-Fi 码连热点，再扫网页传输码收发文件。
- **分批传照片，选图时就知道哪些发过。** 在 Android v0.1.1的应用内相册里，成功发过的照片和视频会显示「已发送」和最近接收的设备名。下次选图时，可以跳过已经传到那台设备的内容。
- **手机上复制，电脑上粘贴。** 用「剪贴板」把刚复制的内容发给选中的设备。两端支持相应格式时，接收后就能把链接粘进文档，或把截图贴进聊天。

## 支持平台与下载

| 平台 | 下载或发布状态 |
| --- | --- |
| **原生鸿蒙（HarmonyOS）** | 应用市场审核中 |
| Android | [下载 APK](https://github.com/Kane1688/AreaNetSend-Releases/releases/latest/download/AreaNet-Transfer-android.apk) |
| iOS / iPadOS | [在 iPhone 或 iPad 上从 App Store 安装](https://apps.apple.com/app/id6831014338) |
| Windows x64 | [标准安装包（未签名）](https://github.com/Kane1688/AreaNetSend-Releases/releases/latest/download/AreaNet-Transfer-windows-x64.exe) · [测试签名安装包（自签名）](https://github.com/Kane1688/AreaNetSend-Releases/releases/download/v0.1.0/AreaNet-Transfer-windows-x64-test-signed.exe) |
| macOS | 暂未提供独立安装包 |
| Linux x64 | [下载 Debian 12 安装包（.deb）](https://github.com/Kane1688/AreaNetSend-Releases/releases/latest/download/AreaNet-Transfer-linux-x64.deb) |

在 Debian 12 x64 上，下载后运行 `sudo apt install ./AreaNet-Transfer-linux-x64.deb` 安装。Windows 默认不信任 v0.1.0 测试安装包使用的自签证书。

请用 GitHub 安装包附件旁的 SHA-256 核验下载文件。v0.1.0 的独立校验附件记录首次发布的文件名。

[最新发布与 SHA-256 校验值](https://github.com/Kane1688/AreaNetSend-Releases/releases/latest) · [官网平台下载页](https://www.wenran.com.cn/areanetsend/#downloads)
