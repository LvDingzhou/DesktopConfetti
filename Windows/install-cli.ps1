param([switch]$RemoveFromPath)
$ErrorActionPreference = 'Stop'
$bin = Join-Path $env:LOCALAPPDATA 'Programs\DesktopConfetti\bin'
$oldPath = [Environment]::GetEnvironmentVariable('Path','User')
if ($RemoveFromPath) {
    $newPath = ($oldPath -split ';' | Where-Object { $_ -ne $bin }) -join ';'
    $env:Path = ($env:Path -split ';' | Where-Object { $_ -ne $bin }) -join ';'
} else {
    $command = Get-Command confetti -ErrorAction SilentlyContinue
    if ($command -and $command.Source -ne "$bin\confetti.exe") {
        throw "Name already in use: $($command.Source)"
    }
    New-Item -ItemType Directory -Force -Path $bin | Out-Null
    foreach ($file in 'DesktopConfetti.exe','confetti.exe','ConfettiCore.dll') {
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot $file) -Destination $bin -Force
    }
    $newPath = $oldPath
    if ($bin -notin ($oldPath -split ';')) { $newPath = ($oldPath.TrimEnd(';') + ';' + $bin).TrimStart(';') }
    if ($bin -notin ($env:Path -split ';')) { $env:Path += ";$bin" }
}
if ($newPath -ne $oldPath) {
    [Environment]::SetEnvironmentVariable('Path',$newPath,'User')
}
Write-Output "User PATH updated. Restart existing terminal hosts to refresh PATH."
