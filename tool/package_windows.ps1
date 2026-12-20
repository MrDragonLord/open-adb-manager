$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath (Join-Path $PSScriptRoot '..')

$bundle = 'build/windows/x64/runner/Release'
$version = (Select-String '^version:\s+([0-9.]+)' pubspec.yaml).Matches[0].Groups[1].Value

if (!(Test-Path -LiteralPath "$bundle/OpenADBManager.exe")) {
    throw 'Run flutter build windows --release first.'
}

$executables = @(Get-ChildItem -LiteralPath $bundle -File -Filter '*.exe')
if ($executables.Count -ne 1 -or $executables[0].VersionInfo.ProductName -ne 'Open ADB Manager') {
    throw 'Unexpected Windows executable. Rebuild in a clean release directory.'
}

# Each ICO frame is stored as a separate resource by the Windows linker.
# Check all sizes so a cached runner cannot ship an outdated taskbar icon.
$icon = [IO.File]::ReadAllBytes((Resolve-Path 'windows/runner/resources/app_icon.ico').Path)
$encoding = [Text.Encoding]::GetEncoding(28591)
$binary = $encoding.GetString([IO.File]::ReadAllBytes($executables[0].FullName))
$count = [BitConverter]::ToUInt16($icon, 4)

for ($frame = 0; $frame -lt $count; $frame++) {
    $entry = 6 + 16 * $frame
    $length = [BitConverter]::ToUInt32($icon, $entry + 8)
    $offset = [BitConverter]::ToUInt32($icon, $entry + 12)
    $resource = $encoding.GetString($icon, $offset, $length)

    if ($binary.IndexOf($resource, [StringComparison]::Ordinal) -lt 0) {
        throw "Windows icon frame $frame is stale. Rebuild the runner."
    }
}

$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
$studio = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath

if (!$studio) {
    throw 'Visual Studio C++ tools were not found.'
}

$redistributable = Get-ChildItem -Path "$studio/VC/Redist/MSVC/*/x64/Microsoft.VC*.CRT" -Directory |
    Sort-Object -Property FullName -Descending |
    Select-Object -First 1

if (!$redistributable) {
    throw 'Visual C++ x64 redistributable files were not found.'
}

foreach ($library in 'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll') {
    Copy-Item -LiteralPath (Join-Path $redistributable.FullName $library) -Destination $bundle
}

Copy-Item -Path LICENSE, docs/START.txt -Destination $bundle
New-Item -ItemType Directory -Path dist -Force | Out-Null

$archive = "dist/open-adb-manager-$version-windows-x64.zip"
Compress-Archive -Path "$bundle/*" -DestinationPath $archive -Force
Get-FileHash -LiteralPath $archive
