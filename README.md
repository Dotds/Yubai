<div align="center">

# 余白 · Yubai

[![构建与测试](https://github.com/Dotds/Yubai/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/Dotds/Yubai/actions/workflows/ci.yml)

一款为老款 Mac 设计的轻量内存监视器。把浮窗留在桌面，需要时再展开应用列表。

[使用指南](docs/guide.md) · [开发与测试](CONTRIBUTING.md) · [版本记录](CHANGELOG.md) · [MIT 许可证](LICENSE)

![余白浅色主面板与标准、精简浮窗，使用示例数据](docs/preview.png)

</div>

## 先看压力，再决定是否退出应用

浮窗显示内存占用和系统压力。点击展开面板，可以查看 5 分钟或 30 分钟的趋势、压缩内存与交换空间。列表按可读取的应用内存排序，浏览器等应用包内的辅助进程会尽量合并。

- **减少打扰**　把浮窗拖到屏幕角落，右键切换精简模式。也可以只留菜单栏，在压力升高时临时显示浮窗。
- **减少后台工作**　默认每 5 秒采样，支持 2 秒和 10 秒。收起面板或被遮挡时暂停定期扫描应用。
- **保护正在做的事**　点锁保护常用应用。请求退出前再次确认，保留应用自己的保存对话框。余白不强制终止进程。
- **本机运行**　使用 Objective-C、AppKit 和系统内存接口。无第三方运行时、网络请求、遥测或后台服务。历史读数只在内存中保留。

## 获取应用

在 [Releases](https://github.com/Dotds/Yubai/releases) 页面选择带 `universal` 的 ZIP，解压后把「余白.app」拖到「应用程序」。如果还没有发布版本，可以登录 GitHub，在 [Actions](https://github.com/Dotds/Yubai/actions/workflows/ci.yml) 里选择主分支通过的构建，下载任一 `Yubai-universal` 产物。解压外层后可找到应用 ZIP 及校验文件。也可按下方步骤本地构建。安装包采用临时签名，未经 Apple 公证。仅打开你信任的文件，详见 [Apple 的应用安全说明](https://support.apple.com/zh-cn/102445)。

| 芯片 | 最低部署目标 |
| --- | --- |
| Intel x86-64 | macOS 10.13 |
| Apple 芯片 arm64 | macOS 11 |

最低部署目标代表编译配置。各版本的实际测试范围以发布说明为准。界面图使用示例数据，实际图标和内存用量取决于你的 Mac。

## 从源码构建

在 Mac 上安装 Apple 命令行开发工具后，在源码根目录双击 `build.command` 或运行以下命令。

```sh
make run
```

| 命令 | 作用 |
| --- | --- |
| `make test` | 在 macOS 或 Linux 上运行 C 测试，无需启动桌面程序 |
| `make sanitize` | 启用地址和未定义行为检查 |
| `make app` | 编译本机架构并签名，输出 `build/余白.app` |
| `make check` | 构建通用程序，核对架构与签名，读取真实系统内存和自身进程占用 |
| `make package` | 生成通用 ZIP 和 SHA-256，重新解压并复验 |
| `make clean` | 清理生成的 `build/` 和 `dist/` |

## 参与维护

提交问题时，请附上 macOS 版本、芯片、内存和复现步骤，隐去截图中的私人内容。见 [贡献指南](CONTRIBUTING.md)、[安全报告](SECURITY.md) 与 [发布流程](docs/releasing.md)。

---

**English** · Yubai is a lightweight native memory monitor for macOS. It combines a draggable desktop widget, a menu bar indicator, memory usage history and per-app memory estimates. It only requests a normal quit after confirmation. Build with Apple Command Line Tools and `make run`. The portable tests also run on Linux with `make test`. Licensed under MIT.
