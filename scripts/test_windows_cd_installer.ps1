# Install and remove only on disposable Windows runners.
[CmdletBinding()]
param([Parameter(Mandatory = $true)][string]$Installer,
      [Parameter(Mandatory = $true)][string]$BundleDir,
      [Parameter(Mandatory = $true)][string]$LegacyInstaller)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ($env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or $env:GITHUB_ACTIONS -ne 'true') {
    throw 'This test requires a disposable GitHub-hosted runner'
}

function Invoke-SilentSetup([string]$Path, [string]$Extra = '/SP-') {
    $process = Start-Process -FilePath $Path -ArgumentList '/VERYSILENT','/SUPPRESSMSGBOXES','/NORESTART',$Extra -PassThru -Wait
    if ($process.ExitCode -ne 0) { throw "Setup failed ($($process.ExitCode)): $Path" }
}

$folder = Join-Path $env:LOCALAPPDATA 'Programs\SpotiFLAC CD'
if (Test-Path -LiteralPath $folder) { throw 'Test requires a clean installation' }
$exe = Join-Path $folder 'spotiflac.exe'
$links = @(
    Join-Path ([Environment]::GetFolderPath('Programs')) 'SpotiFLAC CD.lnk'
    Join-Path ([Environment]::GetFolderPath('DesktopDirectory')) 'SpotiFLAC CD.lnk'
)
$profileRoot = Join-Path $env:APPDATA 'SpotiFLAC'
$cd = Join-Path $profileRoot 'SpotiFLAC CD'
$old = Join-Path $profileRoot 'SpotiFLAC'
$scheme = 'HKCU:\Software\Classes\spotiflac-cd\shell\open\command'
$stock = 'HKCU:\Software\Classes\mornye\shell\open\command'
New-Item $stock -Force | Out-Null
Set-Item $stock -Value 'stock sentinel'
if ((Get-FileHash $LegacyInstaller).Hash -ne '6a1cd1012eebcb96390b8fb9364a0b0ad8dcbfd1b701818ff3864e9039bcb914') {
    throw 'Wrong 5.2.7 installer'
}
Get-FileHash -LiteralPath $Installer -Algorithm SHA256 | Format-List
Invoke-SilentSetup $Installer
# The native bundle was architecture-checked before packaging. Inno adds
# its own uninstaller, which may use a different architecture from the app.
$source = (Resolve-Path -LiteralPath $BundleDir).Path
$files = Get-ChildItem -LiteralPath $source -Recurse -File
foreach ($file in $files) {
    $relative = [IO.Path]::GetRelativePath($source, $file.FullName)
    $installed = Join-Path $folder $relative
    if ((Get-FileHash -LiteralPath $file.FullName).Hash -ne (Get-FileHash -LiteralPath $installed).Hash) {
        throw "Installed file differs from the verified bundle: $relative"
    }
}
Write-Host "Verified all $($files.Count) installed payload files against the x64 bundle"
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
function Start-Cd([string]$target) {
    Start-Process -FilePath $target -WorkingDirectory $env:TEMP
    Start-Sleep 4
    $app = Get-Process spotiflac -ErrorAction Stop
    if (@($app).Count -ne 1 -or $app.Path -ne $exe) { throw 'Wrong CD process' }
    return $app
}
function Stop-Cd($app) {
    if (!$app.HasExited) {
        $null = $app.CloseMainWindow()
        if (!$app.WaitForExit(10000)) { throw 'Application did not close gracefully' }
    }
}
if ((Get-Item $scheme).GetValue('') -ne ('"' + $exe + '" "%1"')) { throw 'Wrong protocol owner' }
$app = Start-Cd $links[0]
try {
    Start-Sleep -Seconds 20
    $app.Refresh()
    if ($app.HasExited) { throw "App exited during startup: $($app.ExitCode)" }
    if (-not ($app.Modules | Where-Object FileName -eq (Join-Path $folder 'connectivity_plus_plugin.dll'))) {
        throw 'Installed app did not load connectivity_plus_plugin.dll'
    }
    if (-not ($app.Modules | Where-Object FileName -eq (Join-Path $folder 'mornye_desktop.dll'))) {
        throw 'Installed app did not load its own Rust backend'
    }
    foreach ($report in 'last-runtime-error.json','crash-report.json') {
        if (Test-Path "$cd\logs\$report") {
            $errorReport = Get-Content "$cd\logs\$report" -Raw | ConvertFrom-Json
            Write-Host "Startup diagnostic: $($errorReport | Select-Object -Property error,description | ConvertTo-Json -Compress)"
            throw 'App recorded a startup error'
        }
    }
    if ($app.MainWindowHandle -eq 0 -or -not $app.Responding) { throw 'No responsive application window' }
    Write-Host 'SpotiFLAC loaded connectivity_plus_plugin.dll and showed a responsive window for the startup check'
} finally {
    Stop-Cd $app
}

$app = Start-Cd $links[1]
if (!$app.Responding) { throw 'Desktop launch failed' }
Stop-Cd $app
Invoke-SilentSetup (Join-Path $folder 'unins000.exe')
foreach ($path in ($links + @($exe, (Join-Path $folder 'spotiflac_cd.exe')))) {
    if (Test-Path -LiteralPath $path) { throw "Uninstall left $path" }
}
Write-Host 'Uninstall removed the application and both shortcuts'

if ((Test-Path $scheme) -or (Get-Item $stock).GetValue('') -ne 'stock sentinel') {
    throw 'Uninstall damaged protocol ownership'
}
if (!(Test-Path $cd)) { throw 'Expected an isolated profile after uninstall' }
Move-Item $cd (Join-Path $env:TEMP 'retained-first-profile')
Invoke-SilentSetup $LegacyInstaller '/TASKS="!desktopicon"'
if (Test-Path $links[1]) { throw 'Legacy shortcut opt-out failed' }
$music = Join-Path $env:TEMP 'Test album'
New-Item $music -ItemType Directory | Out-Null
$signal = Join-Path $music 'Pulse.flac'
& "$source\ffmpeg\ffmpeg.exe" -v error -f lavfi -i 'sine=frequency=329:duration=5' $signal
if ($LASTEXITCODE) { throw 'Fixture generation failed' }
New-Item $old -ItemType Directory -Force | Out-Null
$settings = @{downloadDirectory=$music; locale='en'; isFirstLaunch=$false; checkForUpdates=$false} | ConvertTo-Json -Compress
@{'flutter.app_settings'=$settings; 'flutter.store_registry_url'='https://example.invalid/registry.json'; 'flutter.cd_test'='legacy'} |
    ConvertTo-Json | Set-Content "$old\shared_preferences.json" -Encoding utf8NoBOM
$app = Start-Cd $links[0]
Start-Sleep 15
Stop-Cd $app
# Seed the actual old schema, including a committed but uncheckpointed WAL.
@'
import sqlite3, sys, os
db = sqlite3.connect(sys.argv[1])
assert db.execute("pragma user_version").fetchone()[0] == 15
db.execute("pragma journal_mode=wal")
db.execute("pragma wal_autocheckpoint=0")
db.execute("""insert into history(id,track_name,artist_name,album_name,file_path,service,downloaded_at,disc_number,track_number)
 values('cd-test','Pulse','Lab','Fixture',?,'local','2026-01-01T00:00:00',1,1)""", (sys.argv[2],))
db.commit()
os._exit(0)
'@ | python - "$old\history.db" $signal
if ($LASTEXITCODE) { throw 'Cannot seed old database' }
# Use the unchanged v2 collection columns. The old app may open this
# database lazily, so make an empty v2 database when needed.
@'
import json,sqlite3,sys
db=sqlite3.connect(sys.argv[1])
if db.execute('pragma user_version').fetchone()[0]==0:
    db.executescript("""
    CREATE TABLE playlists(id TEXT PRIMARY KEY,name TEXT NOT NULL,cover_image_path TEXT,created_at TEXT NOT NULL,updated_at TEXT NOT NULL);
    CREATE TABLE playlist_tracks(playlist_id TEXT NOT NULL,track_key TEXT NOT NULL,track_json TEXT NOT NULL,added_at TEXT NOT NULL,PRIMARY KEY(playlist_id,track_key),FOREIGN KEY(playlist_id) REFERENCES playlists(id) ON DELETE CASCADE);
    CREATE TABLE loved_tracks(track_key TEXT PRIMARY KEY,track_json TEXT NOT NULL,added_at TEXT NOT NULL);
    CREATE TABLE wishlist_tracks(track_key TEXT PRIMARY KEY,track_json TEXT NOT NULL,added_at TEXT NOT NULL);
    CREATE TABLE favorite_artists(artist_key TEXT PRIMARY KEY,artist_json TEXT NOT NULL,added_at TEXT NOT NULL);
    PRAGMA user_version=2;
    """)
assert db.execute('pragma user_version').fetchone()[0]==2
stamp='2026-01-01T00:00:00'
track=json.dumps(dict(id='cd-test',name='Pulse',artistName='Lab',albumName='Fixture',duration=5))
db.execute("insert into playlists(id,name,created_at,updated_at) values('mix','Test mix',?,?)",(stamp,stamp))
db.execute("insert into playlist_tracks values('mix','cd-test',?,?)",(track,stamp))
db.execute("insert into loved_tracks values('cd-test',?,?)",(track,stamp))
db.commit()
db.close()
'@ | python - "$old\library_collections.db"
if ($LASTEXITCODE) { throw 'Cannot seed old collection' }
$oldHashes = Get-ChildItem $old -File -Recurse | Get-FileHash
New-Item "$profileRoot\.cd-560-import" -ItemType Directory | Out-Null
New-Item "$profileRoot\.cd-560-import\.incomplete" -ItemType File | Out-Null
Invoke-SilentSetup $Installer
if (Test-Path $links[1]) { throw 'Desktop choice was lost during upgrade' }
$entries = @(Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*' |
    Where-Object { $_.PSObject.Properties['DisplayName'] -and $_.DisplayName -eq 'SpotiFLAC CD' })
if ($entries.Count -ne 1) { throw 'Wrong number of installed CD editions' }
$app = Start-Cd 'spotiflac-cd://search?q=Fixture'
Start-Sleep 20
if ($app.MainWindowTitle -ne 'SpotiFLAC CD' -or !$app.Responding) { throw 'Cold URL launch failed' }
Start-Process 'spotiflac-cd://callback?code=synthetic&state=test'
Start-Sleep 4
if ((Get-Process spotiflac).Id -ne $app.Id) { throw 'Running URL launch failed' }
if ($app.Modules | Where-Object ModuleName -eq 'spotiflac_desktop.dll') { throw 'Loaded legacy backend' }
Stop-Cd $app
if (!(Test-Path "$cd\history.db") -or !(Test-Path "$cd\shared_preferences.json")) { throw 'Profile copy missing' }
$state = Get-Content "$cd\shared_preferences.json" -Raw | ConvertFrom-Json
if ($state.'flutter.cd_test' -ne 'legacy' -or ($state.'flutter.app_settings' | ConvertFrom-Json).downloadDirectory -ne $music) {
    throw 'Preferences were lost'
}
Set-Content "$cd\second-launch" 'kept'
Invoke-SilentSetup $Installer
if (Test-Path $links[1]) { throw 'Desktop choice lost on reinstall' }
$app = Start-Cd 'spotiflac-cd://callback?code=synthetic&state=test'
Start-Sleep 12
if (!$app.Responding) { throw 'Cold callback failed' }
Stop-Cd $app
@'
import sqlite3,sys
db=sqlite3.connect(sys.argv[1])
assert db.execute("pragma integrity_check").fetchone()[0]=='ok'
assert db.execute("select file_path from history where id='cd-test'").fetchall()==[(sys.argv[2],)]
'@ | python - "$cd\history.db" $signal
if ($LASTEXITCODE) { throw 'History migration failed' }
@'
import sqlite3,sys
db=sqlite3.connect(sys.argv[1])
assert db.execute("pragma integrity_check").fetchone()[0]=='ok'
assert db.execute("select name from playlists join playlist_tracks on playlists.id=playlist_id where track_key='cd-test'").fetchall()==[('Test mix',)]
assert db.execute("select count(*) from loved_tracks where track_key='cd-test'").fetchone()[0]==1
'@ | python - "$cd\library_collections.db"
if ($LASTEXITCODE -or !(Test-Path "$cd\second-launch")) { throw 'Upgrade was not repeatable' }
foreach ($file in $oldHashes) {
    if ((Get-FileHash $file.Path).Hash -ne $file.Hash) { throw 'Old profile changed' }
}
Invoke-SilentSetup "$folder\unins000.exe"
if (!(Test-Path $signal) -or !(Test-Path "$cd\second-launch")) { throw 'User data lost' }
Invoke-SilentSetup $LegacyInstaller
$app = Start-Cd $links[0]
Start-Sleep 12
if (!$app.Responding -or $app.HasExited) { throw 'Rollback startup failed' }
Stop-Cd $app
Invoke-SilentSetup "$folder\unins000.exe"
Write-Host 'Verified legacy upgrade, interrupted staging, WAL, playlists and loved tracks, second run, shortcut opt-out, URI launches, coexistence and rollback'
