# AreaNet Transfer

**English** · [简体中文](README.zh-CN.md)

Move photos and videos from your phone to your computer, or send an entire folder, text, or a link back. Connect both devices to the same Wi-Fi, or turn on a phone hotspot and have the other device join it. Files travel directly between devices, with no account or internet connection required. Clients with browser sharing can display a QR code so the other device can send and receive files in its browser.

**Pick up where you left off when sharing photos.** In the Android development build, once another device receives a photo or video, its thumbnail and preview in the app’s photo picker show **Sent** and the name of the last receiving device. These labels use your local transfer history, so you can skip items you have already sent.

## Downloads

| Platform | Download or availability |
| --- | --- |
| Android | [Download the APK](https://github.com/Kane1688/AreaNetSend-Releases/releases/latest/download/areanetsend-android.apk) |
| Windows x64 | [Standard installer](https://github.com/Kane1688/AreaNetSend-Releases/releases/latest/download/areanetsend-windows-x64.exe) · [Test-signed installer](https://github.com/Kane1688/AreaNetSend-Releases/releases/download/v0.1.0/areanetsend-windows-x64-test-signed.exe) |
| iPhone and iPad | [Install from the App Store](https://apps.apple.com/app/id6831014338) |
| HarmonyOS | Native app under review |
| macOS | Standalone installer currently unavailable |
| Linux x64 | [Download the Debian package (.deb)](https://github.com/Kane1688/AreaNetSend-Releases/releases/download/v0.1.0/areanetsend-linux-x64.deb) |

**Android versions.** The v0.1.0 APK linked above transfers files on the same local network. To use a hotspot, turn it on in your phone’s system settings, connect the other device, then refresh the device list in the app. A later Android development build adds the **Sent** photo labels, in-app hotspot creation, and browser transfer QR codes.

The standard Windows installer is unsigned. The test-signed download contains the same v0.1.0 installer with an Authenticode signature from the project's self-signed Debug certificate. Windows does not trust this certificate by default. [Release notes and SHA-256 checksums](https://github.com/Kane1688/AreaNetSend-Releases/releases/tag/v0.1.0) · [Official download page](https://www.wenran.com.cn/areanetsend/#downloads)

The Linux package was built from r106 for Debian 12 x86-64 with WebKitGTK 4.1. From the download directory, run `sudo apt install ./areanetsend-linux-x64.deb` to install the application and its dependencies.

## Send your first file

If both devices are already on the same Wi-Fi or wired local network, select the other device in the app or use the browser transfer QR code.

- **Away from a router? Use a phone hotspot.** On iPhone, HarmonyOS, or Android, turn on a personal hotspot in system settings and connect the other device to it. The Android development build can also start a local hotspot on supported phones. Scan the Wi-Fi code to join the hotspot, then scan the separate transfer code to send and receive files in a browser.
- **Both devices have the app.** Open **Send**, choose your files, and select the nearby device. If it does not appear, enter its local IP address. On the receiving device, choose which files to accept and where to save them.
- **The other device has no app.** Once connected, scan the transfer QR code shown in the app or enter the displayed address in a computer’s browser. Keep the page open to download files from the app or choose files to send back.

## Everyday sharing

- **Send an entire folder.** The receiver gets the same subfolder structure. When someone sends a batch, you can accept just the items you need.
- **Copy on one device, paste on another.** Choose **Clipboard** to send the text, link, image, or accessible file you just copied. On devices that support that clipboard type, paste it into the app where you need it.
- **Find a transfer again.** History shows progress, completed items, failures, and cancellations. Open a received file from its entry, or copy a text message without asking for it again.
- **Reconnect to familiar devices.** Save frequently used devices as favorites so they are easy to choose next time.

## Client source

The public snapshot from revision r106 includes selected Android, iOS, and HarmonyOS host code, Tauri/Vue desktop components, tests, and application icons. A full client build also requires the private shared modules and build configuration. [Browse the source guide](source/README.md)
