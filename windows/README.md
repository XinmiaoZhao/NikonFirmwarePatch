# Windows x64 · Z8 Patch Builder

[使用说明 / User guide](../docs/windows-app.md) · [发布流程 / Release process](../docs/releases.md) · [共享内容 / Shared catalog](../resources/gui-catalog.json)

## 发布前准备

1. 从已审阅的同一提交取得源码和 toolkit ZIP。核对 ZIP 的 SHA-256、`release-manifest.json` 的版本、来源提交、全部成员与摘要。保留 [CLI 构建和核验](../README.md)作为对照。
2. 构建前，从已核验的发布输入生成版本、来源提交、清单摘要和三语目录摘要，嵌入应用。禁止用运行时首次读到的文件为自己建立信任。不要在源代码里预填未来发布提交的哈希。
3. 使用 .NET 10 与 WPF 构建 Windows x64 应用。采用依赖框架的分发方式，保留经过核对的 Python、Capstone 和许可文件。完整检查 ZIP，排除固件、用户路径、测试输出和调试文件。
4. 从最终 ZIP 解压到新目录。在 Windows 上核对 15 种组合的输出与 CLI、拒绝损坏或混用的清单和文件，并检查三语文案、动画、鼠标和触控板。只有验证过的同一份 ZIP 可以进入发布附件。

## English

Use the source and verified toolkit ZIP from the same revision. Generate build-time pins for the release identity, manifest and shared catalog from trusted inputs. Keep the host framework separate from the private Python runtime. Validate the extracted x64 build against CLI outputs for all 15 selections. Exercise negative cases, language and interaction checks on Windows. Publish only the tested archive.

## 构建与复核 / Build and verification

Windows 11 x64，PowerShell 7，.NET 10 SDK 与 Desktop Runtime，Python 3.12 x64。使用同一提交的完整源码和已核验的 toolkit ZIP。按 [dependencies.json](Packaging/dependencies.json) 在单独的目录放入 Python 嵌入包和 Capstone 5.0.7 wheel。5.0.9 仅供负控。依赖保留原文件名，构建时逐件校验。不要把固件或工作目录放入仓库。

From the repository root in PowerShell 7, use the .NET 10 SDK and Desktop Runtime and an independent x64 Python 3.12. Supply the pinned embed archive and wheels separately. Obtain the expected source commit and SHA-256 from the reviewed release inputs. Use a fresh output directory outside the source tree.

```powershell
$py = (Get-Command python.exe).Source
.\windows\Build.ps1 -Python $py -Deps $Deps -Toolkit $Toolkit -Commit $Commit -ToolkitSha256 $ToolkitSha256 -Output $Build
```

[bind.py](Packaging/bind.py) 核对独立给定的完整提交号、ZIP 哈希、源码、三语目录、版本、清单和补丁单元。在输出目录生成编译常量，WPF 直接嵌入根目录的 [gui-catalog.json](../resources/gui-catalog.json)。[打包脚本](Packaging/package.py) 复核运行时文件、许可和 ZIP 成员。发布物为 Windows x64 ZIP 及其校验行。保留 `binding.json`、`release.json` 和 `inventory.json` 作为验收记录。

Run `python -B tests/validate_gui_catalog.py` and `python -B tests/validate_desktop.py` to check the common descriptions, notices, translations and guide timing. Extract the verified toolkit separately for the CLI comparison. Set `$CliKit` to its inner folder and `$Stock` to the original input. The CLI interpreter needs Capstone 5.0.7. Use a new local scratch path for `$TestRoot`. The foreground UI checks require an interactive desktop.

```powershell
& $py -I -B windows/Packaging/runtime.py negative $Deps "$TestRoot\wrong\runtime"
if ($LASTEXITCODE) { throw 'Negative control setup failed' }
Copy-Item -LiteralPath $CliKit -Destination "$TestRoot\wrong\toolkit" -Recurse
foreach ($case in 'matrix','negative','window','external','pages96','pages') {
    .\windows\Packaging\Test.ps1 -Build $Build -Work "$TestRoot\work-$case" -Stock $Stock -CliPython $py -CliKit $CliKit -WrongCap "$TestRoot\wrong" -Evidence "$TestRoot\logs\$case" -Mode $case
}
```

将最终 ZIP 解压到含空格和中文的本机路径，`$Candidate` 指向包含 `Z8.Builder.exe` 的目录。测试时保持桌面可交互，测试会移动指针。用实体鼠标与远程触控板另行检查滚动和拖动手感。

```powershell
foreach ($case in 'samples','wheel','pointer','life','preferences','defaults','layout','external') {
    .\windows\Interaction\Run.ps1 -Candidate $Candidate -Task .\windows\Interaction -Work "$TestRoot\ui-$case" -Mode $case
}
```

The .NET desktop runtime is installed separately. The ZIP contains the isolated Python runtime, the verified patch toolkit and their licenses. Compare the extracted app with the independent CLI for all 15 selections. Verify the full selection, negative cases, screenshots and interactions against this exact ZIP. Keep camera inputs and generated firmware private.
