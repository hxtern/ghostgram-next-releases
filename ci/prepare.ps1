$ErrorActionPreference = 'Stop'
if ($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_KIND -ne 'github-hosted' -or $env:RUNNER_OS -ne 'Windows') {
    throw 'Only run this on a GitHub-hosted Windows runner.'
}
$cfg = Get-Content -Raw -LiteralPath 'build.json' | ConvertFrom-Json
$patch = (Resolve-Path -LiteralPath 'ghostgram.patch').Path
if ((Get-FileHash -LiteralPath $patch -Algorithm SHA256).Hash -ne $cfg.patch_sha256) { throw 'Patch digest mismatch.' }
if ($env:TELEGRAM_TAG -notmatch '^v\d{1,5}\.\d{1,5}(\.\d{1,5})?$' -or $cfg.base_commit -notmatch '^[a-f0-9]{40}$') {
    throw 'Invalid version or base commit.'
}
function Invoke-GhostGit {
    & git @args
    if ($LASTEXITCODE) { throw 'Git failed. No unpatched build will be created.' }
}
$drive = Get-PSDrive -PSProvider FileSystem | Where-Object { $_.Name -in 'C','D' } | Sort-Object Free -Descending | Select-Object -First 1
$work = Join-Path $drive.Root "gg-work"
$source = Join-Path $work 'tdesktop'
Write-Host "Using $work with $([int]($drive.Free / 1GB)) GiB available"
New-Item -ItemType Directory -Path $work | Out-Null
& compact.exe /c /i /q $work
Invoke-GhostGit config --global core.longpaths true
Invoke-GhostGit config --global user.name 'GhostGram CI'
Invoke-GhostGit config --global user.email 'ghostgram-ci@users.noreply.github.com'
Invoke-GhostGit clone --no-tags --single-branch --depth 1 --branch $env:TELEGRAM_TAG https://github.com/telegramdesktop/tdesktop.git $source
Set-Location -LiteralPath $source
if ($cfg.base_tag -eq $env:TELEGRAM_TAG) {
    if ((git rev-parse HEAD) -ne $cfg.base_commit) { throw 'Pinned Telegram commit changed.' }
} else {
    Invoke-GhostGit fetch --no-tags --depth 1 origin $cfg.base_commit
}
Invoke-GhostGit apply --3way --binary --exclude=Telegram/SourceFiles/core/version.h --exclude=Telegram/Resources/winrc/Telegram.rc $patch
Invoke-GhostGit diff --cached --check
Invoke-GhostGit submodule update --init --depth 1 -- vendor/tg-ws-proxy
if ((git rev-parse ':vendor/tg-ws-proxy') -ne $cfg.proxy_commit) { throw 'Unexpected proxy revision.' }
python -B -c "from pathlib import Path; import sys; sys.path.insert(0,'scripts'); from ghost_updater import apply_branding; apply_branding(Path.cwd())"
if ($LASTEXITCODE) { throw 'Failed to apply GhostGram branding.' }
"GG_SOURCE=$source" | Out-File -FilePath $env:GITHUB_ENV -Encoding utf8 -Append
$prepare = (Get-FileHash -LiteralPath 'Telegram/build/prepare/prepare.py').Hash
"GG_BASE=$work" | Out-File -FilePath $env:GITHUB_ENV -Encoding utf8 -Append
"GG_PREPARE=$prepare" | Out-File -FilePath $env:GITHUB_ENV -Encoding utf8 -Append
