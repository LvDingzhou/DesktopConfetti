param([string]$OutputDir = "$PSScriptRoot\..\build\windows",[switch]$Test,[string]$Zig)
$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null
$OutputDir = (Resolve-Path $OutputDir).Path
Push-Location $PSScriptRoot
try {
$native = "$OutputDir\native"
if ($Zig) {
    & $Zig cc -std=c++17 -O2 -DDC_BUILD -shared ../core/confetti.cpp -o "$OutputDir\ConfettiCore.dll"
    if ($LASTEXITCODE) { throw 'Core build failed' }
    if ($Test) {
        & $Zig cc -std=c++17 -O2 -I../core ../Tests/core.cpp ../core/confetti.cpp -o "$OutputDir\CoreTests.exe"
        if ($LASTEXITCODE) { throw 'Core test build failed' }
        & "$OutputDir\CoreTests.exe"
        if ($LASTEXITCODE) { throw 'Core tests failed' }
    }
} else {
    cmake -S .. -B $native -A x64
    if ($LASTEXITCODE) { throw 'CMake configuration failed' }
    cmake --build $native --config Release
    if ($LASTEXITCODE) { throw 'Native build failed' }
    Copy-Item "$native\Release\ConfettiCore.dll" $OutputDir -Force
    if ($Test) {
        ctest --test-dir $native -C Release --output-on-failure
        if ($LASTEXITCODE) { throw 'Core tests failed' }
    }
}
$framework = "$env:windir\Microsoft.NET\Framework64\v4.0.30319"
$bytes = [IO.File]::ReadAllBytes("$PSScriptRoot\..\Resources\Party.icns")
$images = @{}
for ($offset = 8; $offset -lt $bytes.Length; $offset += $length) {
    $length = [Net.IPAddress]::NetworkToHostOrder([BitConverter]::ToInt32($bytes,$offset+4))
    if ($length -lt 8 -or $offset+$length -gt $bytes.Length) { throw 'Invalid ICNS block' }
    $key = [Text.Encoding]::ASCII.GetString($bytes,$offset,4)
    if ($key -in 'ic12','ic08') {
        $images[$key] = [byte[]]$bytes[($offset+8)..($offset+$length-1)]
    }
}
$icon = Join-Path $OutputDir 'Party.ico'
$writer = [IO.BinaryWriter]::new([IO.File]::Create($icon))
try {
    $writer.Write([byte[]](0,0,1,0,2,0))
    $start = 38
    foreach ($key in 'ic12','ic08') {
        $size = if ($key -eq 'ic12') { 64 } else { 0 }
        $writer.Write([byte[]]($size,$size,0,0,1,0,32,0))
        $writer.Write([int]$images[$key].Length)
        $writer.Write([int]$start)
        $start += $images[$key].Length
    }
    $writer.Write($images['ic12'])
    $writer.Write($images['ic08'])
} finally { $writer.Dispose() }
$common = @("/win32icon:$icon",'/platform:x64','/nologo','/codepage:65001','/optimize+',"/lib:$framework\WPF",
    '/r:PresentationCore.dll,PresentationFramework.dll,WindowsBase.dll,WindowsFormsIntegration.dll,System.Web.Extensions.dll,System.Windows.Forms.dll,System.Drawing.dll',
    '/r:System.Xaml.dll,UIAutomationClient.dll,UIAutomationTypes.dll','/resource:Theme.xaml','/resource:SKILL.md','Preferences.cs','Agents.cs','SessionGate.cs','Commands.cs','Installer.cs','Flight.cs','Composition.cs','Glyphs.cs','Overlay.cs','Settings.cs','Program.cs')
if ($env:VERSION) {
    if ($env:VERSION -notmatch '^\d+\.\d+(\.\d+)?$') { throw 'Invalid version' }
    $metadata = Join-Path $OutputDir 'Version.cs'
    Set-Content -Path $metadata -Encoding ASCII -Value ('[assembly: System.Reflection.AssemblyVersion("{0}")]' -f $env:VERSION)
    $common += $metadata
}
& "$framework\csc.exe" /target:winexe "/out:$OutputDir\DesktopConfetti.exe" @common
if ($LASTEXITCODE) { throw 'Tray build failed' }
& "$framework\csc.exe" /target:exe /define:CLI "/out:$OutputDir\confetti.exe" @common
if ($LASTEXITCODE) { throw 'CLI build failed' }
if ($Test) {
    & "$framework\csc.exe" /target:exe /define:VERIFY /main:Tests "/out:$OutputDir\Tests.exe" @common Tests.cs
    if ($LASTEXITCODE) { throw 'Test build failed' }
    & "$OutputDir\Tests.exe"
    if ($LASTEXITCODE) { throw 'Verification failed' }
}
} finally { Pop-Location }
