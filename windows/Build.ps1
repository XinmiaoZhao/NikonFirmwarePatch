#requires -Version 7
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Python,
    [Parameter(Mandatory)][string]$Deps,
    [Parameter(Mandatory)][string]$Toolkit,
    [Parameter(Mandatory)][string]$Commit,
    [Parameter(Mandatory)][string]$ToolkitSha256,
    [Parameter(Mandatory)][string]$Output
)
$ErrorActionPreference = 'Stop'
if (Test-Path -LiteralPath $Output) { throw 'Select a new output folder' }
$dest = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Output)
$zip = (Resolve-Path -LiteralPath $Toolkit).Path
& $Python -I -B -X utf8 "$PSScriptRoot\Packaging\bind.py" --toolkit $zip --commit $Commit --sha256 $ToolkitSha256 --output $dest
if ($LASTEXITCODE) { throw 'Source and toolkit verification failed' }
$binding = Get-Content -LiteralPath "$dest\binding.json" -Raw | ConvertFrom-Json
dotnet publish "$PSScriptRoot\Builder\Builder.csproj" -c Release -r win-x64 --self-contained false -m:1 --nologo `
    "-p:ReleaseIdentity=$dest\BuildIdentity.g.cs" -p:UseAppHost=true -p:PublishSingleFile=false `
    -p:PublishTrimmed=false -p:DebugType=None -p:DebugSymbols=false -o "$dest\app"
if ($LASTEXITCODE) { throw 'WPF publish failed' }
& $Python -E -s -B -X utf8 "$PSScriptRoot\Packaging\package.py" $Deps $zip $dest
if ($LASTEXITCODE) { throw 'Windows package verification failed' }
Get-FileHash -Algorithm SHA256 -LiteralPath "$dest\NikonFirmwarePatch-$($binding.tag)-Windows-x64.zip"
