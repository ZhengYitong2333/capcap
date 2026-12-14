<p align="center">
  <img src="images/app-banner.png" width="840" alt="capcap，常驻 macOS 菜单栏的截图与标注工具">
</p>

<p align="center">
  <a href="https://github.com/ZhengYitong2333/capcap/releases/latest"><img src="https://img.shields.io/badge/Download-DMG%20%7C%20ZIP-087f75?logo=apple&amp;logoColor=white" alt="下载最新版本"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-24292f?logo=apple" alt="macOS 14 或以上">
  <img src="https://img.shields.io/badge/Universal-Apple%20Silicon%20%2B%20Intel-24565b" alt="兼容 Apple Silicon 和 Intel">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-64748b" alt="MIT 许可证"></a>
</p>

# capcap

双击 <kbd>⌘</kbd>，点一下窗口，或拖出一块选区。标好箭头后再轻按一次 <kbd>⌘</kbd>，就能把图贴进对话。要找回刚才的截图、颜色或一段文字，把指针移到屏幕顶部即可展开历史面板。

**[下载 macOS 安装包](https://github.com/ZhengYitong2333/capcap/releases/latest)**　·　[安装与权限](#安装与权限)　·　[历史面板](#历史面板)　·　[更新日志](CHANGELOG.md)

![capcap 编辑器，用箭头、序号和高亮在同一张截图上标出细节](images/editor.png)

## 从选区到成图

| 想做什么 | 在 capcap 里怎么做 |
| --- | --- |
| 截窗口或一块区域 | 双击 <kbd>⌘</kbd> 后，点击高亮的窗口或拖动选择范围。在 Finder 里先选中一张图片，再用同一快捷键，可以直接编辑它 |
| 说明图里的细节 | 加箭头、序号、文字或高亮，拖动标注微调位置。用马赛克或模糊遮住敏感信息，再复制或保存 |
| 取消截图 | 按 <kbd>Esc</kbd> 取消本次截图，未完成的编辑不会在下次截图时恢复 |
| 截下整段网页 | 选好区域后选择长截图，在区域内滚动，边滚动边查看拼接结果 |
| 做演示或写教程 | 给截图添加留白、圆角和背景，也可以把参考图钉在屏幕上。需要展示过程时，从菜单栏录制 MP4 或 GIF |
| 提取或分享内容 | 用 OCR 识别图中文字，按需翻译。配置自己的腾讯云 COS、七牛云 Kodo 或阿里云 OSS 后，可以直接复制图片链接 |

<table>
  <tr>
    <td width="50%"><img src="images/scroll-stitch.png" alt="选区内滚动时预览长截图的拼接结果"></td>
    <td width="50%"><img src="images/beautify.png" alt="为截图调整背景、圆角、阴影和留白"></td>
  </tr>
  <tr>
    <td><b>长截图</b><br>自动或手动滚动时实时预览拼接，完成后还能继续标注。</td>
    <td><b>美化</b><br>调整画面四周的留白，让截图适合直接放进文档。</td>
  </tr>
</table>

## 历史面板

开启历史缓存后，屏幕顶部中央默认显示历史入口。也可以在设置中选择独立窗口，并从菜单栏打开 **历史面板**。

- **顶部历史条**　有实体刘海时入口与刘海对齐。普通显示器、镜像投屏或隐藏刘海的分辨率会显示一条细条。可以在设置中选择悬停或点击展开。
- **查找与复用**　按类别筛选、搜索或收藏条目。点击可再次复制，也可以把文本卡片直接拖进输入框。
- **桌面贴图**　双击图片卡片可将图片固定在其他窗口上方。拖动图片移动，拖动边缘或四角等比调整大小，也可用触控板捏合或滚轮缩放。点击左上角的关闭按钮，或选中贴图后按 <kbd>Esc</kbd>，只关闭这张图。
- **复用贴图**　右键点击贴图可复制、编辑、识别文字或恢复初始大小。按住 <kbd>⌥</kbd> 拖动可将原图拖到其他应用。圆角仅用于显示。
- **并排对照**　悬停浏览预览，或锁定面板后连续查看多条记录。在多显示器间切换时，历史分类保持同步。

## 安装与权限

1. 打开本仓库的 [Releases](https://github.com/ZhengYitong2333/capcap/releases/latest)，下载以 `-macos.dmg` 结尾的文件。Apple Silicon 和 Intel Mac 使用同一个安装包。
2. 打开 DMG，把 **capcap** 拖入 **Applications（应用程序）** 后启动。偏好 ZIP 的用户可以解压后把应用移入同一目录。
3. 在 capcap 设置里打开权限入口。**屏幕录制**用于截图和录屏，**辅助功能**用于检测双击 <kbd>⌘</kbd>。录制麦克风或读取 Finder 选中项时，再按需授予对应权限。

此分支的发行包使用自签名证书。如果 macOS 首次打开时拦截了应用，可在确认下载来源后到 **系统设置 → 隐私与安全性** 选择 **仍要打开**。每个发行包都附有 SHA-256 校验文件。

## 从源码运行

在已安装 Swift 工具链和 macOS SDK 的 Mac 上运行以下命令。最后一步会将当前构建安装到 `/Applications/capcap.app` 并启动。

```sh
git clone https://github.com/ZhengYitong2333/capcap.git
cd capcap
bash scripts/rebuild-and-open.sh
```

只需生成应用包时，运行 `bash scripts/bundle.sh`。生成双架构发行 DMG 使用 `bash scripts/package-dmg.sh`，产物位于 `dist/`。

## 项目与致谢

本仓库在上游 capcap 的基础上维护，感谢原作者、Linux.do 社区和 PermissionFlow 的贡献。应用采用 AppKit 和 Swift Package Manager 构建。[上游项目](https://github.com/realskyrin/capcap) · [MIT 许可证](LICENSE) · [PermissionFlow 许可证](ThirdParty/PermissionFlow/LICENSE) · [ScrollSnap 来源与许可证](ThirdParty/ScrollSnap/README.md)

上游多语言指南： [English](README.en.md) · [繁體中文](README.zh-TW.md) · [日本語](README.ja.md) · [한국어](README.ko.md) · [Français](README.fr.md) · [Русский](README.ru.md) · [Tiếng Việt](README.vi.md)
