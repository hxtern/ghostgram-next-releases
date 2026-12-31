$ErrorActionPreference = 'Stop'
if ($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_OS -ne 'Windows') { throw 'Windows Actions required.' }
Set-Location -LiteralPath $env:GG_SOURCE
$folder = Join-Path $env:GG_SOURCE 'dist\GhostGram'
$env:GHOSTGRAM_TEST_HELPER = Join-Path $folder 'ghost\ghostgram-helper.exe'
./.ghostenv/Scripts/python.exe -B -m unittest discover -s tests/ghostgram -p 'test_helper.py'
if ($LASTEXITCODE) { throw 'Packaged proxy tests failed.' }
python -B "$env:GITHUB_WORKSPACE/release/package.py"
if ($LASTEXITCODE) { throw 'Updater verification failed.' }
$nsis = Join-Path ${env:ProgramFiles(x86)} 'NSIS\makensis.exe'
if (!(Test-Path -LiteralPath $nsis)) {
    choco install nsis -y --no-progress
    if ($LASTEXITCODE) { throw 'NSIS installation failed.' }
}
$setup = Join-Path $env:GITHUB_WORKSPACE "GhostGram-$env:RELEASE_VERSION-Setup.exe"
./scripts/build-ghost-setup.ps1 -Package $folder -OutFile $setup -MakeNsis $nsis
$install = Join-Path $env:RUNNER_TEMP ('gg-install-' + [guid]::NewGuid().ToString('N'))
$proc = Start-Process -FilePath $setup -ArgumentList "/S /NOINTEGRATION /D=$install" -PassThru -WindowStyle Hidden
if (!$proc.WaitForExit(180000) -or $proc.ExitCode -ne 0) { throw 'Silent installation failed.' }
$installed = Get-Content -Raw -LiteralPath "$install\distribution.json" | ConvertFrom-Json
if ((Get-FileHash "$install\distribution.json").Hash -ne (Get-FileHash "$folder\distribution.json").Hash) {
    throw 'Installer manifest mismatch.'
}
foreach ($entry in $installed.files.PSObject.Properties) {
    if ((Get-FileHash -LiteralPath (Join-Path $install $entry.Name)).Hash -ne $entry.Value) {
        throw "Installed file mismatch: $($entry.Name)"
    }
}
& "$env:GITHUB_WORKSPACE/ci/smoke.ps1" -Folder $install
$archive = Join-Path $env:GITHUB_WORKSPACE 'GhostGram-Windows-x64.zip'
$hashes = @($setup, $archive) | ForEach-Object {
    (Get-FileHash -LiteralPath $_).Hash.ToLowerInvariant() + '  ' + (Split-Path -Leaf $_)
}
[IO.File]::WriteAllText("$env:GITHUB_WORKSPACE/SHA256SUMS.txt", ($hashes -join [char]10) + [char]10)
