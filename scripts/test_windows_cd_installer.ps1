# Install and remove only on disposable Windows runners.
[CmdletBinding()]
param([Parameter(Mandatory = $true)][string]$Installer)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ($env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or $env:GITHUB_ACTIONS -ne 'true') {
    throw 'This test requires a disposable GitHub-hosted runner'
}

function Invoke-SilentSetup([string]$Path) {
    $process = Start-Process -FilePath $Path -ArgumentList '/VERYSILENT','/SUPPRESSMSGBOXES','/NORESTART' -PassThru -Wait
    if ($process.ExitCode -ne 0) { throw "Setup failed ($($process.ExitCode)): $Path" }
}

$folder = Join-Path $env:LOCALAPPDATA 'Programs\SpotiFLAC CD'
if (Test-Path -LiteralPath $folder) { throw 'Test requires a clean installation' }
$exe = Join-Path $folder 'spotiflac.exe'
$links = @(
    Join-Path ([Environment]::GetFolderPath('Programs')) 'SpotiFLAC CD.lnk'
    Join-Path ([Environment]::GetFolderPath('DesktopDirectory')) 'SpotiFLAC CD.lnk'
)
Get-FileHash -LiteralPath $Installer -Algorithm SHA256 | Format-List
Invoke-SilentSetup $Installer
& "$PSScriptRoot\check_windows_bundle.ps1" -BundleDir $folder -Arch x64
$shell = New-Object -ComObject WScript.Shell
foreach ($link in $links) {
    if (-not (Test-Path -LiteralPath $link) -or $shell.CreateShortcut($link).TargetPath -ne $exe) {
        throw "Missing or incorrect shortcut: $link"
    }
    Write-Host "Verified shortcut $link"
}
& (Join-Path $folder 'spotiflac_cd.exe') list
if ($LASTEXITCODE -ne 0) { throw 'Installed recorder discovery failed' }
Write-Host 'Installed CD helper completed recorder discovery'
$app = Start-Process -FilePath $exe -WorkingDirectory $folder -PassThru
try {
    Start-Sleep -Seconds 20
    $app.Refresh()
    if ($app.HasExited) { throw "App exited during startup: $($app.ExitCode)" }
    if (-not ($app.Modules | Where-Object FileName -eq (Join-Path $folder 'connectivity_plus_plugin.dll'))) {
        throw 'Installed app did not load connectivity_plus_plugin.dll'
    }
    if ($app.MainWindowHandle -eq 0 -or -not $app.Responding) { throw 'No responsive application window' }
    Write-Host 'SpotiFLAC loaded connectivity_plus_plugin.dll and showed a responsive window for the startup check'
} finally {
    if (-not $app.HasExited) { $app.Kill(); $app.WaitForExit() }
}

Invoke-SilentSetup (Join-Path $folder 'unins000.exe')
foreach ($path in ($links + @($exe, (Join-Path $folder 'spotiflac_cd.exe')))) {
    if (Test-Path -LiteralPath $path) { throw "Uninstall left $path" }
}
Write-Host 'Uninstall removed the application and both shortcuts'
