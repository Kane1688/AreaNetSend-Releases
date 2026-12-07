# AreaNet Transfer

**English** · [简体中文](README.zh-CN.md)

Send files, folders, photos, videos, text, and links between phones, tablets, and computers on the same local network. Transfers work without an account or an internet connection. If only one device has the app, the other can scan a QR code to send and receive files in its browser.

## Downloads

| Platform | Download or availability |
| --- | --- |
| Android | [Download the APK](https://github.com/Kane1688/AreaNetSend-Releases/releases/latest/download/areanetsend-android.apk) |
| Windows x64 | [Standard installer](https://github.com/Kane1688/AreaNetSend-Releases/releases/latest/download/areanetsend-windows-x64.exe) · [Test-signed installer](https://github.com/Kane1688/AreaNetSend-Releases/releases/download/v0.1.0/areanetsend-windows-x64-test-signed.exe) |
| iPhone and iPad | [Install from the App Store](https://apps.apple.com/app/id6831014338) |
| HarmonyOS | Native app under review |
| macOS | Standalone installer currently unavailable |
| Linux x64 | [Download the Debian package (.deb)](https://github.com/Kane1688/AreaNetSend-Releases/releases/download/v0.1.0/areanetsend-linux-x64.deb) |

The standard Windows installer is unsigned. The test-signed download contains the same v0.1.0 installer with an Authenticode signature from the project's self-signed Debug certificate. Windows does not trust this certificate by default. [Release notes and SHA-256 checksums](https://github.com/Kane1688/AreaNetSend-Releases/releases/tag/v0.1.0) · [Official download page](https://www.wenran.com.cn/areanetsend/#downloads)

The Linux package was built from r106 for Debian 12 x86-64 with WebKitGTK 4.1. From the download directory, run `sudo apt install ./areanetsend-linux-x64.deb` to install the application and its dependencies.

## Send your first file

Connect both devices to the same local network. Away from a router, turn on a phone hotspot and join it from the other device.

- **Both devices have the app.** Open **Send**, choose your files, and select the nearby device. If it does not appear, enter its local IP address. On the receiving device, choose which files to accept and where to save them.
- **The other device has a browser.** Show the transfer QR code in the app and scan it from the other device. The browser can join before you choose any files. Keep the same page open to download files from the app or send files back.

## Everyday sharing

- **Send an entire folder.** The receiver gets the same subfolder structure. When someone sends a batch, you can accept just the items you need.
- **Copy on one device, paste on another.** Choose **Clipboard** to send the text, link, image, or accessible file you just copied. On devices that support that clipboard type, paste it into the app where you need it.
- **Find a transfer again.** History shows progress, completed items, failures, and cancellations. Open a received file from its entry, or copy a text message without asking for it again.
- **Reconnect to familiar devices.** Save frequently used devices as favorites. On supported Android devices, you can also start a local hotspot from the app and show a Wi-Fi QR code to help the other device join.

## Client source

The public snapshot from revision r106 includes selected Android, iOS, and HarmonyOS host code, Tauri/Vue desktop components, tests, and application icons. A full client build also requires the private shared modules and build configuration. [Browse the source guide](source/README.md)
