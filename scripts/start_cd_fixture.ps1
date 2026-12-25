# Disposable server, loopback only. Never use a personal library or credentials.
$ErrorActionPreference = 'Stop'
if ($env:RUNNER_ENVIRONMENT -ne 'github-hosted') { throw 'Hosted disposable runners only' }
$root = Join-Path $env:RUNNER_TEMP 'cd-fixture'
$music = "$root\Music"
New-Item "$music\Lab\Fixture" -ItemType Directory -Force | Out-Null
$signal = "$music\Lab\Fixture\01 Pulse.flac"
& "$env:MORNYE_FFMPEG_DIR\ffmpeg.exe" -v error -f lavfi -i 'sine=frequency=329:sample_rate=44100:duration=5' -ac 2 -metadata title=Pulse -metadata artist=Lab -metadata album=Fixture -metadata disc=1 -metadata track=1 $signal
if ($LASTEXITCODE) { throw 'Failed to create FLAC' }
$archive = "$root\server.zip"
curl.exe --fail --location --retry 3 --silent --show-error 'https://repo.jellyfin.org/files/server/windows/stable/v12.4/amd64/jellyfin_12.4-amd64.zip' -o $archive
if ((Get-FileHash $archive).Hash -ne 'd62b5b30390213680fd1fae5484082ae27b2a778cfd40a473ad7b1e4147d75a6') { throw 'Jellyfin archive changed' }
7z x $archive "-o$root\server" -y | Out-Null
if ($LASTEXITCODE) { throw 'Fixture extraction failed' }
$exe = (Get-ChildItem "$root\server" -Recurse -Filter jellyfin.exe | Select-Object -First 1).FullName
New-Item "$root\config" -ItemType Directory -Force | Out-Null
@'
<NetworkConfiguration>
  <EnableRemoteAccess>false</EnableRemoteAccess>
  <EnableUPnP>false</EnableUPnP>
  <EnableSSDP>false</EnableSSDP>
  <EnableIPv6>false</EnableIPv6>
  <LocalNetworkAddresses><string>127.0.0.1</string></LocalNetworkAddresses>
</NetworkConfiguration>
'@ | Set-Content "$root\config\network.xml"
$env:RUNNER_TRACKING_ID = [guid]::NewGuid().ToString()
$proc = Start-Process $exe -PassThru -ArgumentList '--nowebclient','--datadir',"$root\data",'--configdir',"$root\config",'--ffmpeg',"$env:MORNYE_FFMPEG_DIR\ffmpeg.exe" -RedirectStandardOutput "$root\stdout.log" -RedirectStandardError "$root\stderr.log"
$url = 'http://127.0.0.1:8096'
for ($i = 0; $i -lt 60; $i++) {
    if ($proc.HasExited) {
        Get-Content "$root\stderr.log" -Tail 12
        Get-Content "$root\stdout.log" -Tail 12
        throw 'Server exited before setup'
    }
    try { $info = Invoke-RestMethod "$url/System/Info/Public" -TimeoutSec 2; if ($info.Version -and (Invoke-RestMethod "$url/health" -TimeoutSec 2) -eq "Healthy") { break } } catch {}
    Start-Sleep 2
}
if (!$info.Version) { throw 'Server failed to start' }
Write-Host "Fixture server $($info.Version) running"
$password = [guid]::NewGuid().ToString('N')
Write-Host "::add-mask::$password"
$headers = @{Authorization='MediaBrowser Client="CDTest", Device="Runner", DeviceId="cd-fixture", Version="1"'}
function Send-FixtureRequest($path, $body) {
    Write-Host "Fixture request $path"
    Invoke-RestMethod "$url/$path" -Headers $headers -Method Post -ContentType 'application/json' -Body ($body | ConvertTo-Json -Depth 10)
}
$null = Send-FixtureRequest 'Startup/Configuration' @{UICulture='en-US';MetadataCountryCode='US';PreferredMetadataLanguage='en'}
$null = Invoke-RestMethod "$url/Startup/User" -Headers $headers
$null = Send-FixtureRequest 'Startup/User' @{Name='fixture';Password=$password}
$null = Send-FixtureRequest 'Startup/RemoteAccess' @{EnableRemoteAccess=$false;EnableAutomaticPortMapping=$false}
$null = Send-FixtureRequest 'Startup/Complete' @{}
$auth = Send-FixtureRequest 'Users/AuthenticateByName' @{Username='fixture';Pw=$password}
if (!$auth.AccessToken) { throw 'Login failed' }
Write-Host "::add-mask::$($auth.AccessToken)"
$headers['Authorization'] += ', Token="' + $auth.AccessToken + '"'
$null = Send-FixtureRequest 'Library/VirtualFolders?name=Fixture&collectionType=music&refreshLibrary=true' @{
    LibraryOptions=@{PathInfos=@(@{Path=$music});EnableInternetProviders=$false;EnableRealtimeMonitor=$false;EnableChapterImageExtraction=$false}
}
for ($i = 0; $i -lt 60; $i++) {
    $items = Invoke-RestMethod "$url/Items?Recursive=true&IncludeItemTypes=Audio" -Headers $headers
    if ($items.TotalRecordCount -eq 1) { break }
    # The startup library task may already be running as the folder is
    # registered. Request a fresh scan after that empty pass.
    if ($i % 8 -eq 3) { $null = Send-FixtureRequest 'Library/Refresh' @{} }
    Start-Sleep 2
}
if ($items.TotalRecordCount -ne 1) {
    Write-Host "Unexpected fixture count $($items.TotalRecordCount)"
    Get-Content "$root\stdout.log" | Select-String -Pattern 'Scan Media Library|scan of|directory is inaccessible|Skipping|probe failed' | Select-Object -Last 12
    throw 'Fixture scan failed'
}
Write-Host 'Authenticated and indexed one original FLAC'
"CD_FIXTURE_PASSWORD=$password" >> $env:GITHUB_ENV
"CD_FIXTURE_SIGNAL=$signal" >> $env:GITHUB_ENV
"CD_FIXTURE_PID=$($proc.Id)" >> $env:GITHUB_ENV
