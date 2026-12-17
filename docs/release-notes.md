## 余白 · Mac 内存监视器

余白把内存用量和系统压力放在可拖动的桌面浮窗里。点开面板，就能看出哪些应用占用较多，以及最近几分钟的变化。

- 在菜单栏和浮窗查看内存状态，展开面板查看压缩内存、交换空间和 5 分钟或 30 分钟趋势。
- 按内存占用查看应用，确认后请求正常退出，也可以保护常用应用。余白不会自动强退应用。
- 关闭面板后暂停应用扫描，保留系统采样。数据留在本机。

## 下载与安装

下载 **Yubai-1.0.0-universal.zip**，解压后将「余白.app」拖入「应用程序」。同一份安装包包含 Intel 和 Apple 芯片版本。最低部署目标为 Intel macOS 10.13 和 Apple 芯片 macOS 11。

如需校验，请把同名的 `.sha256` 文件也放到下载目录，在该目录运行以下命令。

```sh
shasum -a 256 -c Yubai-1.0.0-universal.zip.sha256
```

本版采用临时签名，未经 Apple Developer ID 签名或公证，首次打开时 macOS 可能会拦截。也可以按仓库说明从源码构建。

## 验证范围与已知限制

已在 GitHub 的 Intel 和 Apple 芯片 macOS 环境运行自动化测试。老款 Mac 的实际界面、能耗和长期运行表现仍需实机验证。应用内存读数可能不包含所有辅助进程。

[使用指南](https://github.com/Dotds/Yubai/blob/v1.0.0/docs/guide.md) · [更新记录](https://github.com/Dotds/Yubai/blob/v1.0.0/CHANGELOG.md) · [反馈问题](https://github.com/Dotds/Yubai/issues/new/choose)
