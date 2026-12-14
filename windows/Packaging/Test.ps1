[CmdletBinding()]
param([Parameter(Mandatory)][string]$Build,[Parameter(Mandatory)][string]$Work,
      [Parameter(Mandatory)][string]$Stock,[Parameter(Mandatory)][string]$CliPython,
      [Parameter(Mandatory)][string]$CliKit,[Parameter(Mandatory)][string]$WrongCap,
      [Parameter(Mandatory)][string]$Evidence,
      [Parameter(Mandatory)][ValidateSet('matrix','negative','window','external','pages','pages96')][string]$Mode)
$ErrorActionPreference='Stop'
foreach ($dir in $Work,$Evidence) {
    if(Test-Path -LiteralPath $dir){throw 'Use new batch directories'}
    New-Item -ItemType Directory -Path $dir | Out-Null
}
$stockRef=(Get-Content "$PSScriptRoot\..\Integration\reference-values.json" -Raw | ConvertFrom-Json).stock
if((Get-FileHash -LiteralPath $Stock).Hash -ne $stockRef.sha256){throw 'Input mismatch'}
$archive=Get-Item -LiteralPath "$Build\NikonFirmwarePatch-v0.5.2-Windows-x64.zip"
$inventory=Get-Content -LiteralPath "$Build\inventory.json" -Raw | ConvertFrom-Json
$env:CANDIDATE_SHA=(Get-FileHash -LiteralPath $archive.FullName).Hash.ToLowerInvariant()
if($env:CANDIDATE_SHA -ne $inventory.sha256){throw 'Archive mismatch'}
$env:Z8_REVIEW=(Resolve-Path -LiteralPath $Evidence).Path
$env:Z8_TEST_ROOT=(New-Item -ItemType Directory -Path "$Work\离线 测试").FullName
$env:CLI_PYTHON=(Resolve-Path -LiteralPath $CliPython).Path
$env:CLI_TOOLKIT=(Resolve-Path -LiteralPath $CliKit).Path
$env:WRONG_CAP=(Resolve-Path -LiteralPath $WrongCap).Path
$env:Z8_PYTHON=$null
$env:Z8_TOOLKIT=$null
$env:Z8_NO_CAPSTONE=$null
$inputCopy=Join-Path $env:Z8_TEST_ROOT 'Z_8_0311.bin'
[IO.File]::Copy($Stock,$inputCopy)
(Get-Item -LiteralPath $inputCopy).IsReadOnly=$true
[IO.Compression.ZipFile]::ExtractToDirectory($archive.FullName,"$Work\全新 解压")
$env:CANDIDATE=(Resolve-Path -LiteralPath "$Work\全新 解压\$($archive.BaseName)").Path
function Confirm-CandidateFiles([string]$Folder) {
    if((Get-ChildItem -LiteralPath $Folder -Recurse -File).Count -ne $inventory.files){throw 'Package changed'}
    foreach($file in $inventory.members) {
        $path=Join-Path $Folder $file.path
        if((Get-FileHash -LiteralPath $path).Hash -ne $file.sha256){throw "Mismatch $($file.path)"}
        if($file.path.StartsWith('toolkit/')) {
            if((Get-FileHash -LiteralPath (Join-Path $env:CLI_TOOLKIT $file.path.Substring(8))).Hash -ne $file.sha256){throw 'CLI mismatch'}
        }
    }
}
Confirm-CandidateFiles $env:CANDIDATE
$hostDir=Join-Path $Work 'host'
function Write-Record([string]$Line) {
    $value=$Line.Replace($Work,'<batch>').Replace((Split-Path $PSScriptRoot -Parent),'<windows>').Replace($env:USERPROFILE,'<profile>').Replace($env:WRONG_CAP,'<wrong>').Replace($env:CLI_TOOLKIT,'<cli>')
    Add-Content -LiteralPath "$Evidence\run.txt" -Value $value -Encoding utf8
    Write-Host $value
}
Write-Record "batch=$(Split-Path $Evidence -Leaf) mode=$Mode archive=$env:CANDIDATE_SHA utc=$([DateTime]::UtcNow.ToString('o'))"
Write-Record "Verified $($inventory.files) extracted members, all independent toolkit files. Stock SHA-256 $($stockRef.sha256)"
dotnet build "$PSScriptRoot\..\Integration\Integration.csproj" -c Release "-p:CandidateRoot=$env:CANDIDATE" -o $hostDir -m:1 --nologo 2>&1 | ForEach-Object {Write-Record "$_"}
if($LASTEXITCODE){throw 'Integration build failed'}
$oldLocal=$env:LOCALAPPDATA
try {
    $env:LOCALAPPDATA=(New-Item -ItemType Directory -Path "$Work\profile").FullName
    & "$hostDir\Integration.exe" $Mode 2>&1 | ForEach-Object {Write-Record "$_"}
    if($LASTEXITCODE){throw "Integration $Mode failed"}
    if($Mode -eq 'external'){$env:CANDIDATE=Join-Path $env:Z8_TEST_ROOT '移动 后'}
    Confirm-CandidateFiles $env:CANDIDATE
    Write-Record 'PASS all extracted members and CLI toolkit rehashed'
} finally {
    $env:LOCALAPPDATA=$oldLocal
    if((Get-FileHash -LiteralPath $inputCopy).Hash -ne $stockRef.sha256){throw 'Input changed'}
    Write-Record "input unchanged, ended utc=$([DateTime]::UtcNow.ToString('o'))"
    (Get-Item -LiteralPath $inputCopy).IsReadOnly=$false
    [IO.File]::Delete($inputCopy)
}
