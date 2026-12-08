# AreaNet Transfer

**English** · [简体中文](README.zh-CN.md)

AreaNet Transfer lets phones, tablets, and computers share photos, videos, documents, entire folders, text, and links. Connect your devices to the same local network to transfer directly between them, without an account or a cloud upload.

## Why use AreaNet Transfer?

- **Share across platforms, including native HarmonyOS.** Alongside the native HarmonyOS app, AreaNet Transfer supports Android, iOS, iPadOS, Windows, macOS, and Linux. Move videos from a phone to a computer, or send a whole folder back with its file paths intact.
- **Share with someone who only has a browser.** Show the transfer QR code in a client that supports browser sharing. On the same network, the other person can scan it, download your files, and send files back from the same page.
- **Away from a router? Use a phone hotspot.** Once the other device joins, you can share without internet access. On compatible phones, the Android v0.1.1 release can start a local hotspot in the app. Scan the Wi-Fi code to join, then scan the transfer code to share files in a browser.
- **See which photos you’ve already sent.** In the Android v0.1.1 release, the app’s photo picker marks each successfully shared photo or video with **Sent** and the name of the last receiving device, so you can pick up where you left off.
- **Copy on your phone, paste on your computer.** Choose **Clipboard** to send what you just copied to a device you select. When both clients support the format, you can paste a link into a document or a screenshot into a chat after it arrives.

## Supported platforms and downloads

| Platform | Download or availability |
| --- | --- |
| **HarmonyOS (native)** | App store review in progress |
| Android | [Download the APK](https://github.com/Kane1688/AreaNetSend-Releases/releases/latest/download/AreaNet-Transfer-android.apk) |
| iOS / iPadOS | [Install on iPhone or iPad from the App Store](https://apps.apple.com/app/id6831014338) |
| Windows x64 | [Standard installer (unsigned)](https://github.com/Kane1688/AreaNetSend-Releases/releases/latest/download/AreaNet-Transfer-windows-x64.exe) · [Test-signed installer (self-signed certificate)](https://github.com/Kane1688/AreaNetSend-Releases/releases/download/v0.1.0/AreaNet-Transfer-windows-x64-test-signed.exe) |
| macOS | Standalone installer currently unavailable |
| Linux x64 | [Download the Debian 12 package (.deb)](https://github.com/Kane1688/AreaNetSend-Releases/releases/latest/download/AreaNet-Transfer-linux-x64.deb) |

On Debian 12 x64, install the package with `sudo apt install ./AreaNet-Transfer-linux-x64.deb`. Windows does not trust the v0.1.0 test installer’s self-signed certificate by default.

Verify each installer using the SHA-256 digest beside its GitHub asset. The standalone v0.1.0 checksum files record the original filenames.

[Latest release and SHA-256 digests](https://github.com/Kane1688/AreaNetSend-Releases/releases/latest) · [Official download page](https://www.wenran.com.cn/areanetsend/#downloads)
