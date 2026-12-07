# AreaNet Transfer

**English** · [简体中文](README.zh-CN.md)

Bring your trip photos over to your computer, hand a whole project folder to a colleague, or paste a link from your phone into the document you’re editing. AreaNet Transfer sends files directly between nearby devices, without an account or a cloud upload. Use the same Wi-Fi at home or join a phone hotspot on the road. Transfers work without internet access.

- **See which photos you’ve already sent and where they went.** In the Android development build, the app’s photo picker uses your local history to label thumbnails and previews with **Sent** and the name of the last device that received each photo or video. The labels are there the next time you pick a batch.
- **Share with someone who only has a browser.** Once you’re on the same network, show the QR code in a client that supports browser sharing. The other person can scan it, download your files, and send files back from the same page. Only one of you needs the app.
- **Send a whole folder and keep its layout.** When both devices use the app, the recipient can take the whole batch or pick individual files. Each saved file keeps its relative path within the folder.
- **Copy on your phone, paste on your computer.** Choose **Clipboard** and send what you just copied to a device you select. Once it’s received, paste a link into a document or a screenshot into a chat. Support for text, links, images, and files depends on both clients and the app you paste into.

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

Connect both devices to the same network. Both can use Wi-Fi, or one can use Ethernet, as long as they can reach each other on the local network. Away from a router, turn on a personal hotspot in your phone’s settings and have the other device join it.

- **Both devices have the app.** Open the send tab, pick what to share, then tap **Send** and choose the receiving device. The recipient selects the files to accept and confirms. If a device doesn’t appear, you can add its local IP address.
- **The recipient uses a browser.** In a client with browser sharing, show the transfer QR code. Scan it on a phone, or type the address beside it into a computer’s browser. When you start a hotspot in the Android development build on a supported phone, you get two codes. Scan the Wi-Fi code to join the hotspot, then scan the transfer code to open the sharing page.

## After a transfer

- **Find a transfer again.** History shows progress, completed items, failures, and cancellations. Open a received file from its entry, or copy a text message without asking for it again.
- **Reconnect to familiar devices.** Save frequently used devices as favorites so they are easy to choose next time.

## Client source

The public snapshot from revision r106 includes selected Android, iOS, and HarmonyOS host code, Tauri/Vue desktop components, tests, and application icons. A full client build also requires the private shared modules and build configuration. [Browse the source guide](source/README.md)
