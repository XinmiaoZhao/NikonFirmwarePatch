# RAW 连拍与预拍摄 / RAW capture and pre-capture

[简体中文](#简体中文) · [English](#english)

## 简体中文

### 功能

`--features raw-precapture` 让 C15／C30／C60／C120 的预拍历史帧和正式帧按普通“画质”设置输出 RAW／RAW+JPEG／JPEG，使用“RAW 记录”选择 HE／HE★。QUAL／f2、i 菜单和取景画质标识使用相同的普通画质设置。预拍不支持无损压缩：四档高速画面捕捉中无损选项禁用，普通拍照保存的无损按高效率★记录。在 C15／C30／C60 中按分配了“图像品质/尺寸”的按键时，尺寸固定为 L，M／S 灰显。C120 固定为 S。

### 支持范围

**C15 和 C30** 可选 FX/L 或 DX/L，**C60** 固定 DX/L。**C120** 以 FX 视角记录 S，RAW 为 4140×2756，有效区 4128×2752。均支持 HE 和 HE★。JPEG 支持精细／标准／基本及 ★。不支持真正无损 RAW、HLG/HEIF 或副卡独立 JPEG 尺寸计划。

缓存完整时，预拍 0.3／1 秒在 C15 最多保存 5／15 帧，在 C30 最多保存 9／30 帧，在 C60 最多保存 18／60 帧，在 C120 最多保存 36／120 帧。关闭预拍时，正式帧仍使用所选格式。

### 使用步骤

1. 选择 C15、C30、C60 或 C120。C120 固定 S。
2. 在普通“画质”中选择文件类型、JPEG 档位和 ★；在“RAW 记录”中选择 HE／HE★。
3. 设置预拍时长、后拍上限、主卡槽及副卡槽功能。无需 `Z8PRE.CFG`，旧配置文件不再读取。
4. 半按填充预拍缓存，再全按拍摄。等写入结束后再更换卡或调整文件格式。

### 机内单张处理

新拍的预拍 NEF 可在“润饰 › NEF (RAW) 处理”中进行单张处理。C120 拍摄只需预拍组，机内处理还需安装照片工具。该档输出固定为 S（4128×2752），L 和 M 置灰。切回普通 NEF 时，仍使用先前选定的尺寸。旧版预拍文件请在电脑上处理。

### 输出与显示

NEF 使用原厂照片数据库与写入器，写完可直接回放，FX/L 输出通常带 **8256×5504** 整幅预览。RAW+JPEG Basic（不带 ★）复用主 JPEG 作为整幅预览，其余配对档位单独编码预览；独立 JPEG 使用所选品质。公开构建不附加诊断尾标。

主卡槽和副卡槽功能在每帧提交时记下，已排队帧继续使用提交时的设置：

| 副卡槽功能 | RAW | RAW+JPEG |
|---|---|---|
| 额外空间／单一目标卡 | 原厂选择的目标卡写 NEF | 同一目标卡写 NEF＋JPEG |
| 备份 | 两卡各写 NEF | 两卡各写 NEF＋JPEG |
| RAW 主卡－JPEG 副卡 | 两卡各写 NEF | 主卡 NEF，副卡 JPEG |
| JPEG 主卡－JPEG 副卡（单 JPEG 帧计划） | 两卡各写 NEF | 两卡各写 NEF＋JPEG |

剩余张数计入 NEF 大小，并随文件类型、RAW 压缩、JPEG 档位和 ★ 刷新。JPEG-only 保持原厂文件路径。

### 已知问题

- **C120 RAW 的软件兼容性。** Adobe DNG Converter 18.1.1 无法转换测试的 HE 和 HE★ 样片。请先试片，或选择 RAW＋JPEG 保留可直接使用的照片。两种样片都能在 NX Studio 1.11.0 中显影并导出为 4128×2752 的 16 位 TIFF，或在机内单张处理。后者还需安装照片工具。

- 四档高速画面捕捉中无损选项禁用，普通拍照保存的无损按高效率★记录，退出后恢复该库的无损偏好。实拍 SD 文件确认 DX 预拍使用 5392×3592 有效区。
- 实际拍摄准入、空间预留、自动溢出和 r／缓冲显示仍按高速 JPEG 计划。数据库拒绝登记或锁失败时尝试 JPEG 回退，包括 RAW-only；该拒绝不创建停止文件。
- RAW 帧保留到 NEF 写完，缓存写满时连拍结束；预拍帧同样占用缓存。写 NEF 前，相机要把缓存中每帧的压缩 RAW 再解码一次，生成 NEF 内的预览 JPEG（JPEG 模式下也用来生成 JPEG 本身）。这一步每秒约处理 245 MB 压缩 RAW：FX 下 HE（约 17 MB／帧）每秒最多约 14 帧，HE★（约 29 MB／帧）约 8.6 帧；原厂 C30 JPEG 用 HE，受同样的限制，更快的存储卡不能延长连拍。贡献者在 Z8 机身配 CFexpress 卡、仅 RAW 测得：C30 FX HE 约 184 张、HE★ 约 74 张，C15 FX HE★ 约 130 张，C15 FX HE 每秒写入约 14.4 个 NEF、接近拍摄速度；C60 DX HE★ 约 201 张后缓存写满，每秒写入约 20 个 NEF（[PR #61](https://github.com/XinmiaoZhao/NikonFirmwarePatch/pull/61)）。需要更长连拍时请选择 HE。每张目标卡应保留充足空间。
- 若 NEF 写入失败或写后找不到文件，同一系列后续帧可能仅保存 JPEG。等写入结束后检查两张卡，再开始新一组。v0.5.2 不创建也不读取 `Z8PRESTP.BIN`。旧版可参考[停止文件指南](stop-file.md)。
- 预拍 NEF 有六个 SubIFD，包含镜头畸变、暗角校正等 NEFInfo 数据及 XMP。SubIFD3 使用均匀灰度图，不能提供普通照片的场景亮度分布。自定义色调曲线等元数据可能不完整。
- v0.5.1 及更早版本拍摄的预拍 NEF 不足六个 SubIFD，机内“润饰 › NEF (RAW) 处理”仍会提示无法编辑（[问题 #23](https://github.com/XinmiaoZhao/NikonFirmwarePatch/issues/23)、[#27](https://github.com/XinmiaoZhao/NikonFirmwarePatch/issues/27)），请在电脑上处理。
- 同时安装[照片工具](photo-crop.md)时，C15 至 C120 仍使用各自的固定尺寸，压缩照片仅支持 JPEG，HEIF、新增画幅和 RAW 不裁切均停用。

## English

### Overview

`--features raw-precapture` makes C15/C30/C60/C120 history and post-release frames follow ordinary Image quality: RAW/RAW+JPEG/JPEG. RAW recording selects HE/HE★. QUAL/f2, the i menu and shooting-screen indicators use the same ordinary quality setting. Pre-capture has no lossless compression: all four modes disable the lossless option and record a lossless setting saved for ordinary shooting as HE★. At C15/C30/C60 the button assigned to Image quality/size fixes the size at L and greys out M/S. C120 uses S.

### Supported modes

**C15 and C30** offer FX/L or DX/L. **C60** uses DX/L. **C120** records S with the FX field of view, 4140×2756 RAW and a 4128×2752 active area. All four offer HE and HE★. JPEG supports Fine/Normal/Basic with or without ★. True lossless RAW, HLG/HEIF and separately sized secondary JPEG plans are unsupported.

With a full buffer, 0.3/1-second history saves up to 5/15 frames at C15, 9/30 at C30, 18/60 at C60 or 36/120 at C120. With pre-capture off, current frames still use the selected format.

### Steps

1. Select C15, C30, C60 or C120. C120 fixes the size at S.
2. Select file type, JPEG grade and ★ in ordinary Image quality; select HE/HE★ in RAW recording.
3. Set history duration, post-release limit, primary slot and secondary-slot role. No `Z8PRE.CFG` is required; old configuration files are ignored.
4. Half-press to fill history, then fully press to shoot. Let writing finish before changing cards or file format.

### Processing one image on the camera

Use Retouch › NEF (RAW) processing for newly recorded pre-capture NEFs. Recording C120 requires only RAW pre-capture. Processing C120 in the camera also requires Still-photo tools. Output is fixed at S (4128×2752) with L and M disabled. Ordinary NEFs retain their previous size preference. Process older pre-capture files on a computer.

### Files and display

NEFs use the stock photo database/writer and support direct playback. FX/L output normally contains an **8256×5504** preview. RAW+JPEG Basic without ★ reuses its main JPEG for that preview; other paired grades encode a separate preview. Standalone JPEGs use the selected quality. Public builds do not append diagnostic footers.

Each submitted frame stores the primary slot and secondary role, so queued frames retain those settings:

| Secondary-slot role | RAW | RAW+JPEG |
|---|---|---|
| Overflow / one destination | NEF on the stock-selected destination | NEF + JPEG on that destination |
| Backup | NEF on each card | NEF + JPEG on each card |
| RAW primary – JPEG secondary | NEF on each card | NEF on primary, JPEG on secondary |
| JPEG primary – JPEG secondary (single-JPEG frame plan) | NEF on each card | NEF + JPEG on each card |

Remaining counts include NEF size and refresh with file type, RAW compression, JPEG grade and ★. JPEG-only retains the stock file path.

### Known issues

- **C120 RAW compatibility.** Adobe DNG Converter 18.1.1 could not convert the HE or HE★ samples. Test your workflow or choose RAW+JPEG to keep a ready-to-use image. NX Studio 1.11.0 exported both samples as 4128×2752 16-bit TIFFs. You can also process individual files in the camera with Still-photo tools installed.

- All four modes disable the lossless option; a saved lossless setting is recorded as HE★ and restored afterwards. Camera files confirmed the 5392×3592 active area for DX pre-capture.
- Admission, reservations, overflow switching and r/buffer display retain the stock high-speed JPEG plan. Database/lock refusal attempts JPEG fallback, even for RAW-only; that refusal does not create a stop marker.
- RAW buffers remain occupied until NEF writing finishes, and a burst ends when the buffer is full; pre-release frames count against it. Before a NEF is written, the camera decodes each buffered frame's compressed RAW once more to make the preview JPEGs in the NEF (in JPEG modes, also the JPEG itself). That step handles about 245 MB of compressed RAW per second: in FX at most about 14 frames per second with HE (about 17 MB per frame) and about 8.6 with HE★ (about 29 MB); stock C30 JPEG uses HE and has the same limit, so a faster card does not lengthen bursts. A contributor measured on a Z8 with a CFexpress card, RAW-only: C30 FX HE about 184 frames and HE★ about 74, C15 FX HE★ about 130, C15 FX HE writing about 14.4 NEFs per second, close to the frame rate; C60 DX HE★ about 201 frames until the buffer was full, writing about 20 NEFs per second ([PR #61](https://github.com/XinmiaoZhao/NikonFirmwarePatch/pull/61)). Choose HE for longer bursts. Leave ample space on each destination card.
- After a failed or missing NEF write, later frames in that burst may be JPEG only. Wait for writes to finish and check both cards before starting another burst. v0.5.2 neither creates nor reads `Z8PRESTP.BIN`. See the [legacy stop-file guide](stop-file.md).
- Pre-capture NEFs have six SubIFDs and include XMP and NEFInfo records for distortion and vignetting. The neutral SubIFD3 map lacks the scene brightness distribution of an ordinary exposure. Some metadata, including custom tone curves, can be incomplete.
- Pre-capture NEFs recorded with v0.5.1 or earlier have fewer than six SubIFDs, and in-camera Retouch › NEF (RAW) processing still reports that they cannot be edited ([issue #23](https://github.com/XinmiaoZhao/NikonFirmwarePatch/issues/23), [#27](https://github.com/XinmiaoZhao/NikonFirmwarePatch/issues/27)); process them on a computer.
- Even with [Still-photo tools](photo-crop.md), C15 through C120 retain their own sizes and use JPEG for compressed photos. HEIF, the added areas and Uncropped RAW are disabled.

## 相关文档 / Related documents

[构建与截图 / Build and screenshots](../README.md) · [已知问题 / Known issues](known-issues.md) · [验证记录 / Validation](validation.md) · [致谢与许可 / Attribution](../NOTICE.md)
