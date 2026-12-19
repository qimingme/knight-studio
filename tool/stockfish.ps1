param([ValidateSet('all', 'windows', 'android', 'macos')][string]$Platform = 'all')

$ErrorActionPreference = 'Stop'
Set-Location (Split-Path $PSScriptRoot -Parent)
$curl = (Get-Command curl -CommandType Application).Source | Select-Object -First 1
$tar = (Get-Command tar -CommandType Application).Source | Select-Object -First 1
$releases = @(
    @('windows-x86-64.zip', '40cc975817e7eee270b03f354810d20956df565420d320f6dd37d454dc81a139', 'engine/windows/stockfish.exe'),
    @('android-armv8.tar', 'e2eca54b0e3189ec7de338133c2b34fa8f5cdec3d2473519b414a5cb6815e768', 'android/app/src/main/jniLibs/arm64-v8a/libstockfish.so'),
    @('macos-m1-apple-silicon.tar', '4d77c4aa3ad9bd1ea8111f2ac5a4620fe7ebf998d6893bf828d49ccd579c8cb0', 'engine/macos/arm64'),
    @('macos-x86-64.tar', 'e7d7a2bca13915419d41ac6cb8cedb123dd2ba1c39a22c574df7a2aa3f526592', 'engine/macos/x86_64')
)
foreach ($release in $releases) {
    $name, $sha, $target = $release
    if ($Platform -ne 'all' -and $name -notlike "$Platform-*") { continue }
    $stage = ".dart_tool/engines/$name.dir"
    New-Item -ItemType Directory -Path $stage -Force | Out-Null
    $archive = "$stage/$name"
    if (!(Test-Path $archive) -or (Get-FileHash $archive).Hash -ne $sha) {
        & $curl -LfSs --retry 3 "https://github.com/official-stockfish/Stockfish/releases/download/sf_18/stockfish-$name" -o $archive
        if ($LASTEXITCODE -ne 0) { throw "Could not download $name" }
    }
    if ((Get-FileHash $archive).Hash -ne $sha) { throw "Bad checksum for $name" }
    & $tar -xf $archive -C $stage
    if ($LASTEXITCODE -ne 0) { throw "Could not unpack $name" }
    $binary = Get-ChildItem "$stage/stockfish" -File | Where-Object Length -gt 10000000
    if (@($binary).Count -ne 1) { throw "Missing executable for $name" }
    New-Item -ItemType Directory -Path (Split-Path $target -Parent) -Force | Out-Null
    Copy-Item -LiteralPath $binary.FullName -Destination $target
    Write-Output "Installed $target"
}
