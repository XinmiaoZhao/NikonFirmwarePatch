# 四组安装选项 / Four feature groups

[简体中文](#简体中文) · [English](#english)

## 简体中文

v0.5.2 的任意非空组合都会在设定菜单的「固件版本」下一行加入「关于NFP」。按 OK 或向右查看。页面为黑底居中静态文字，按左键或使用右上角的返回按钮退出。这里显示编入的功能组、项目署名及补丁许可。简繁中文的正文沿用英文菜单的拉丁字形和字距，汉字与标题栏沿用原厂中文样式。页底用与署名同色的灰色小字居中显示项目地址 `github.com/XinmiaoZhao/NikonFirmwarePatch`。原厂照片版权和版本升级入口保持独立。

Build 行显示输出版本和后缀。为避免中文等字体缺字，后缀 j 和 q 在此页显示成 J 和 Q，文件内仍为小写。完整配方哈希见 `manifest.json` 的 `details.about.catalog_sha256`。报告问题时请一并提供功能栏或完整文件哈希。

| 构建选项 | 安装内容 | 相机中的主要入口 |
|---|---|---|
| `video-recording` | N-RAW 12位 3:2（8.3K 30／25／24p，4.1K 120p 至 24p）、N-RAW 四档画质、反挤压显示、ProRes 四档与 HQ 星标、H.265 五档码率 | 视频文件类型、画面尺寸／帧频、视频品质、变形镜头还原显示 |
| `log-colour` | N-Log、S-Log3、Log3G10 选择及相关显示与标签 | Log 设定 |
| `still-photo-tools` | RAW 不裁切、SDR HEIF、4:3／2.39:1／65:24 照片裁切、像素位移合成 | 色调模式 › SDR文件格式、图像区域 › 选择图像区域或 RAW 不裁切、像素变化合成 |
| `raw-precapture` | C15／C30／C60／C120 RAW 预拍，HE／HE★，C60 固定 DX/L，C120 固定 FX 视角 S | 释放模式、图像品质、RAW录制 |

每组都可以单独从原厂 C 3.11 构建，也可一次选择多组，共 15 种非空组合。构建选项决定安装哪些功能，机内菜单决定每项功能如何使用。先选好所需的组，再从原厂包一次构建完整固件；不要在已经修改的固件上继续叠加。

照片菜单、i 菜单和指定的 Fn 键均可选择七种画幅。2.39:1 在各画质使用同一套几何参数。C15 至 C120 会临时切到 JPEG 并禁用 HEIF，退出后恢复当前菜单库的偏好。选择无损 RAW 时，C15/C30/C60/C120 显示高效率★；C15/C30/C60/C120 支持 RAW 预拍。像素位移合成需要无损压缩的源文件。

C120 拍 RAW 只需要预拍组。要在机内对这类文件进行单张 NEF 处理，请同时勾选照片工具。处理尺寸固定为 S。

### 与 v0.4.0 的对应

| v0.4.0 | v0.5.0 |
|---|---|
| `framing`、`video-quality` | 合并为 `video-recording`，并新增 4.1K 3:2 |
| `log-colour` | `log-colour`（不变） |
| `photo-tools` | 拆为 `still-photo-tools`（像素位移合成，新增 SDR HEIF 与照片裁切）和 `raw-precapture`（预拍） |

v0.4.0 及更早的组名不能用于 v0.5.0，当前 CLI 会拒绝，不会自动换成新组。复现旧包时使用对应版本的源码或工具包。

功能指南：[N-RAW 3:2](opengate-nraw.md)、[反挤压](anamorphic.md)、[ProRes](prores.md)、[H.265](h265.md)、[Log](log-colour.md)、[SDR HEIF](sdr-heif.md)、[照片裁切](photo-crop.md)、[像素位移](pixelshift.md)、[RAW 预拍](raw-precapture.md)。

## English

Every nonempty selection built with v0.5.2 adds **Setup menu → About NFP** below **Firmware version**. Press OK or right to enter. Static text is centered on black. Press left or use the top-right back button to return. It lists the installed groups, project credits and patch license. In both Chinese menus the body uses English menu metrics for Latin text and digits. The title and Chinese characters retain their native styling. The last line centers `github.com/XinmiaoZhao/NikonFirmwarePatch` in smaller text with the same grey as the credits. The camera's copyright settings and firmware update entry stay separate.

Build shows the output version and tag. For font coverage the page displays j and q as J and Q. The embedded tag stays lowercase. The full recipe catalog digest is recorded in `manifest.json` under `details.about.catalog_sha256`. Include the installed groups or full firmware hash when reporting issues.

| Build option | Installs | Main camera entries |
|---|---|---|
| `video-recording` | N-RAW 12-bit 3:2 (8.3K 30/25/24p, 4.1K 120p to 24p), four N-RAW tiers, anamorphic desqueeze, four ProRes grades with an HQ star, five H.265 bitrates | Video file type, Frame size/frame rate, Video quality, Anamorphic desqueeze |
| `log-colour` | N-Log, S-Log3 and Log3G10 with matching display and labels | Log settings |
| `still-photo-tools` | Uncropped RAW, SDR HEIF, 4:3 / 2.39:1 / 65:24 still crops, pixel-shift merge | Tone mode › SDR file format, Image area › Choose image area or Uncropped RAW, Pixel shift merge |
| `raw-precapture` | C15/C30/C60/C120 RAW pre-capture (HE/HE★, C60 DX/L, C120 FX field of view at S) | Release mode, Image quality, RAW recording |

Each group builds on its own from the original C 3.11 image, and several groups can be combined in one build: 15 nonempty combinations. Build options decide which features are installed; camera menus decide how each one is used. Choose the groups first and build the complete firmware once from the original package; do not layer patches onto modified firmware.

The photo menu, i menu and assigned Fn button offer the same seven image areas. The 2.39:1 crop uses the same geometry at every quality. C15 through C120 select JPEG and disable HEIF until an ordinary release mode restores the active bank’s preference. Lossless RAW is shown as HE★ at C15, C30, C60 and C120, which support RAW pre-capture. Pixel-shift merge requires losslessly compressed source groups.

RAW pre-capture alone records C120 NEFs. Include Still-photo tools as well to process them individually in the camera at S.

### Mapping from v0.4.0

| v0.4.0 | v0.5.0 |
|---|---|
| `framing`, `video-quality` | merged into `video-recording`, with 4.1K 3:2 added |
| `log-colour` | `log-colour` (unchanged) |
| `photo-tools` | split into `still-photo-tools` (pixel-shift merge plus the new SDR HEIF and still crops) and `raw-precapture` |

Group names from v0.4.0 and earlier are not accepted by v0.5.0; the CLI rejects them rather than substituting new groups. Use the matching release's source or toolkit to reproduce an older package.

Guides: [N-RAW 3:2](opengate-nraw.md), [desqueeze](anamorphic.md), [ProRes](prores.md), [H.265](h265.md), [Log](log-colour.md), [SDR HEIF](sdr-heif.md), [still crops](photo-crop.md), [pixel shift](pixelshift.md), [RAW pre-capture](raw-precapture.md).
