param([Parameter(Mandatory)][string]$Folder)
$ErrorActionPreference = 'Stop'
if ($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_OS -ne 'Windows') { throw 'Run this check only in Windows Actions.' }
$exe = Join-Path $Folder 'GhostGram.exe'
$profilePath = Join-Path $env:RUNNER_TEMP ('gg-smoke-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path "$profilePath\tdata" | Out-Null
'{"checkUpdates":false,"proxy":false,"ghostTheme":true}' | Set-Content -Encoding ascii -LiteralPath "$profilePath\tdata\ghostgram.json"
$env:QT_OPENGL = 'software'
$start = [System.Diagnostics.ProcessStartInfo]::new()
$start.FileName = $exe
$start.WorkingDirectory = $Folder
$start.Arguments = '-workdir "' + $profilePath + '" -noupdate'
$start.UseShellExecute = $false
$process = [System.Diagnostics.Process]::Start($start)
try {
    for ($i=0; $i -lt 60; $i++) {
        if ($process.WaitForExit(1000)) { throw "GhostGram exited early, code $($process.ExitCode)" }
        $process.Refresh()
        if ($process.MainWindowHandle -ne 0 -and $process.Responding) {
            if ($process.WaitForExit(5000)) { throw "Exited after opening its window" }
            $process.Refresh()
            if (!$process.Responding -or !$process.MainWindowHandle) { throw 'UI stopped responding.' }
            Write-Host 'GhostGram launched and the main window responds.'
            return
        }
    }
    throw 'No responsive GhostGram window after 60s.'
} finally {
    if (!$process.HasExited) {
        $null = $process.CloseMainWindow()
        if (!$process.WaitForExit(5000)) { $process.Kill() }
    }
}
