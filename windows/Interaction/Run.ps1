[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Candidate,
    [Parameter(Mandatory)][string]$Task,
    [Parameter(Mandatory)][string]$Work,
    [ValidateSet('baseline','mouse','wheel','pointer','samples','external','life','preferences','defaults','layout','observe','observeC02')]
    [Parameter(Mandatory)][string]$Mode
)
$ErrorActionPreference='Stop'
$candidate=(Resolve-Path -LiteralPath $Candidate).Path
$task=(Resolve-Path -LiteralPath $Task).Path
$w=(Resolve-Path -LiteralPath "$PSScriptRoot\..").Path
if(!(Test-Path -LiteralPath "$candidate\Z8.Builder.exe")){throw 'Extract the candidate first'}
if(Test-Path -LiteralPath $Work){throw 'Provide an unused test directory'}
$root=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Work)
if($root -eq $candidate -or $root.StartsWith($candidate+'\',[StringComparison]::OrdinalIgnoreCase)){throw 'Use a separate work folder'}
New-Item -ItemType Directory -Path $root | Out-Null
$bin="$root\host"
$log=(New-Item -ItemType Directory -Path "$root\evidence").FullName
$baseline=$Mode -in 'baseline','mouse','observeC02'
$old=$env:LOCALAPPDATA
function Write-TestLogLine([string]$Line){
    $Line.Replace($w,'<windows>').Replace($root,'<work>').Replace($candidate,'<candidate>').Replace($task,'<task>').Replace($env:USERPROFILE,'<user>')
}
try{
    dotnet build "$PSScriptRoot\Interaction.csproj" -c Release "-p:Baseline=$baseline" "-p:CandidateRoot=$candidate" -o $bin -m:1 --nologo 2>&1 |
       ForEach-Object {Write-TestLogLine "$_"} | Tee-Object -FilePath "$log\build.txt"
    if($LASTEXITCODE){throw 'UI test build'}
    $env:LOCALAPPDATA=(New-Item -ItemType Directory -Path "$root\profile").FullName
    & "$bin\Integration.exe" $Mode $candidate $log $task 2>&1 |
       ForEach-Object {Write-TestLogLine "$_"} | Tee-Object -FilePath "$log\run.txt"
    if($LASTEXITCODE){throw 'UI test failed'}
    if($Mode -eq 'samples'){& "$PSScriptRoot\Contact.ps1" -Folder $log}
} finally {
    $env:LOCALAPPDATA=$old
}
