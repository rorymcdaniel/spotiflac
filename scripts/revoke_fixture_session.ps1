# Only the synthetic test account on the runner-local server.
$ErrorActionPreference = 'Stop'
if (!$env:CD_FIXTURE_TEST_SESSION -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted') { exit 1 }
$headers = @{Authorization='MediaBrowser Client="CDTest", Device="Runner", DeviceId="cd-fixture", Version="1", Token="' + $env:CD_FIXTURE_TEST_SESSION + '"'}
$devices = Invoke-RestMethod 'http://127.0.0.1:8096/Devices' -Headers $headers
$target = @($devices.Items | Where-Object { $_.Id -match '^mornye-[a-f0-9]+$' })
if ($target.Count -ne 1) { exit 2 }
$null = Invoke-RestMethod "http://127.0.0.1:8096/Devices?id=$($target[0].Id)" -Method Delete -Headers $headers
