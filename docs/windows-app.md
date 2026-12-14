# Z8 补丁构建器 Windows 版 / Z8 Patch Builder for Windows

[简体中文](#简体中文) · [English](#english)

## 简体中文

### 安装

Windows x64 版采用便携 ZIP。请核对 [Releases](https://github.com/XinmiaoZhao/NikonFirmwarePatch/releases) 中的 `SHA256SUMS.txt`，完整解压到新的本地目录，再运行 `Z8.Builder.exe`。保留同目录的全部文件。程序自带 Python 和工具包。如提示缺少运行时，请安装微软的 [.NET 10 Desktop Runtime x64](https://dotnet.microsoft.com/zh-cn/download/dotnet/10.0)。

### 构建与核验

1. 选择自行取得的完整 Z8 C 3.11 原厂文件。输入身份见 [README](../README.md)。请勿选择之前的补丁输出。
2. 勾选需要的[功能组](feature-groups.md)。例如，仅拍 C120 RAW 只需 RAW 预拍摄，机内单张处理还需照片工具。查看说明和当前限制，操作演示可以暂停、跳步和放大。
3. 设置固件版本和后缀（例如 `04.09` 和 `p0`），选择本地固定磁盘的输出目录。请先避开网络盘、目录联接和符号链接。确认风险后构建。
4. 核对输出、`manifest.json` 和 `SHA256SUMS.txt`。若核验失败，请勿使用残留文件。应用不会写卡或更新相机。安装后可在“设定菜单 › 关于NFP”核对版本和功能。

### 使用与更新

演示默认播放。在设置里打开“减少动态效果”可以保留静态示意，之后也可以手动播放。更新时，请将新版 ZIP 完整解压到另一个目录，不要在旧目录上混用不同版本的工具包和程序。保留原来的固件输出和清单。

再分发含本项目补丁的版本时，请保留机内“关于NFP”或同等可见的署名与许可页。见 [NOTICE](../NOTICE.md)。

## English

### Installation

Verify the Windows x64 ZIP against `SHA256SUMS.txt` on [Releases](https://github.com/XinmiaoZhao/NikonFirmwarePatch/releases). Extract everything to a new local folder and open `Z8.Builder.exe`. Keep all files together. Python and the toolkit are included. If prompted, install Microsoft’s [.NET 10 Desktop Runtime x64](https://dotnet.microsoft.com/en-us/download/dotnet/10.0).

### Build and check

1. Choose your own original Z8 C 3.11 package as described in the [README](../README.md#english).
2. Review the [feature groups](feature-groups.md#english), their limits and animated guides. To process C120 NEFs in the camera, include Still-photo tools alongside RAW pre-capture.
3. Choose a firmware identity (for example `04.09` and `p0`) and a local fixed-drive output folder. Avoid network paths, junctions and symbolic links. Review the risks before building.
4. Check the output, `manifest.json` and `SHA256SUMS.txt`. Discard any failed output. The app does not write a card or update a camera. After installation, check Setup › About NFP.

### Guides and updates

Guides play automatically. Reduce Motion shows a still example and allows manual playback. Extract updates into a fresh folder so the app and toolkit stay together. Keep earlier firmware outputs and manifests separately.

**In-camera attribution.** When redistributing builds with these patches, please keep About NFP or an equally accessible credits and license page. See [NOTICE](../NOTICE.md).
