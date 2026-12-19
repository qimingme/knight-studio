$ErrorActionPreference = 'Stop'
Set-Location (Split-Path $PSScriptRoot -Parent)
$release = 'build/windows/x64/runner/Release'
$package = 'build/portable/KnightStudio'
if (Test-Path $package) { throw "Use a clean output directory: $package" }
New-Item -ItemType Directory -Path $package -Force | Out-Null
Copy-Item "$release/*" -Destination $package -Recurse
Copy-Item README.md, assets/Stockfish-GPL.txt, assets/CormorantGaramond-OFL.txt -Destination $package

$vswhere = "${env:ProgramFiles(x86)}/Microsoft Visual Studio/Installer/vswhere.exe"
$vs = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
$runtime = Get-ChildItem "$vs/VC/Redist/MSVC/*/x64/Microsoft.VC*.CRT" -Directory |
    Sort-Object FullName -Descending | Select-Object -First 1
if (!$runtime) { throw 'MSVC x64 redistributable not found' }
foreach ($dll in 'msvcp140', 'msvcp140_1', 'msvcp140_2', 'vcruntime140', 'vcruntime140_1') {
    Copy-Item "$($runtime.FullName)/$dll.dll" -Destination $package
}
foreach ($file in 'chess_studio.exe', 'stockfish.exe', 'flutter_windows.dll', 'data/app.so') {
    if (!(Test-Path "$package/$file")) { throw "Missing $file" }
}
tar.exe -a -cf dist/KnightStudio-Windows-x64.zip -C build/portable KnightStudio
if ($LASTEXITCODE -ne 0) { throw 'ZIP creation failed' }
