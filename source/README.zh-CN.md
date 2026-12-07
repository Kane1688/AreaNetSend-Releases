# 客户端源码

[English](README.md) · **简体中文** · [项目首页](../README.zh-CN.md)

本目录的客户端文件选自 SVN r106。Android 和 Windows 的 v0.1.0 安装包发布于该修订之前。安装应用请使用项目首页的下载链接。

| 目录 | 内容 |
| --- | --- |
| [mobile](mobile/) | 从 Android、iOS 和 HarmonyOS 客户端选取的原生宿主代码与平台测试。 |
| [desktop](desktop/) | Tauri 桌面客户端的 Vue 界面组件，以及剪贴板等 Rust 系统集成代码。 |
| [icons](icons/) | SVG 和 PNG 格式的应用图标。 |

服务端代码和签名材料保留在内部工程。构建完整客户端需要私有共享模块及构建配置，因此这份源码无法独立编译。[许可证](../LICENSE)
