#Requires -Version 7.3
param([long]$RunId)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
Set-Location (Split-Path $PSScriptRoot -Parent)
$repo = 'qimingme/knight-studio'
$signDir = Join-Path $env:LOCALAPPDATA 'KnightStudio/signing'
$store = Join-Path $signDir 'android-release.p12'
$password = Get-Content (Join-Path $signDir 'android-password.dpapi') | ConvertTo-SecureString
$sdk = $env:ANDROID_HOME ?? "$env:LOCALAPPDATA/Android/Sdk"
$tools = Get-ChildItem "$sdk/build-tools" -Directory |
    Where-Object Name -Match '^\d+\.\d+\.\d+$' |
    Sort-Object { [version]$_.Name } -Descending | Select-Object -First 1
$signer = Join-Path $tools.FullName 'lib/apksigner.jar'
$head = git rev-parse HEAD
if (!$RunId) {
    $main = gh api "repos/$repo/commits/main" --jq .sha
    if ($head -ne $main -or (git status --porcelain)) { throw 'Publish from a clean checkout of origin/main.' }
    if ((Get-Content pubspec.yaml -Raw) -notmatch '(?m)^version: (\d+\.\d+\.\d+)\+\d+\s*$') {
        throw 'Expected version: X.Y.Z+build'
    }
    $tag = "v$($Matches[1])"
    $existing = git tag --list $tag
    if (!$existing) { git tag $tag $head }
    if ((git rev-list -1 $tag) -ne $head) { throw 'Tag refers to a different commit.' }
    git push "https://github.com/$repo.git" "refs/tags/$tag"
    for ($attempt = 0; $attempt -lt 12 -and !$RunId; $attempt++) {
        Start-Sleep -Seconds 5
        $runs = gh run list -R $repo --workflow build.yml --event push --commit $head --json databaseId,headBranch | ConvertFrom-Json
        $RunId = ($runs | Where-Object headBranch -eq $tag | Select-Object -First 1).databaseId
    }
    if (!$RunId) { throw 'Run not found. Retry with -RunId from GitHub Actions.' }
    gh run watch $RunId -R $repo --exit-status --compact --interval 15
}
$run = gh api "repos/$repo/actions/runs/$RunId" | ConvertFrom-Json
$tag = $run.head_branch
if ($run.path -ne '.github/workflows/build.yml' -or $run.event -ne 'push' -or
    $tag -notmatch '^v\d+\.\d+\.\d+$' -or $run.conclusion -ne 'success') {
    throw 'Expected a successful release tag build.'
}
$remote = gh api "repos/$repo/commits/$tag" --jq .sha
if ($run.head_sha -ne $head -or $remote -ne $head) { throw 'Check out the release commit first.' }
$release = gh release view $tag -R $repo --json isDraft,assets | ConvertFrom-Json
if (!$release.isDraft) { throw 'This release is already public.' }

$stage = Join-Path $PWD "build/releases/$tag"
$apk = 'KnightStudio-Android-arm64.apk'
$sums = Join-Path $stage 'SHA256SUMS.txt'
New-Item -ItemType Directory -Force -Path $stage | Out-Null
gh release download $tag -R $repo -p SHA256SUMS.txt -D $stage --clobber
$desktop = @(Get-Content $sums | Where-Object { $_ -notlike "*  $apk" })
foreach ($name in 'KnightStudio-Windows-x64.zip', 'KnightStudio-macOS-universal.zip') {
    $asset = $release.assets | Where-Object name -eq $name
    if ($asset.digest -notmatch '^sha256:([a-f0-9]{64})$' -or $desktop -notcontains "$($Matches[1])  $name") {
        throw "Invalid or missing digest for $name"
    }
}

$download = Join-Path $stage "ci-$RunId-$($run.run_attempt)"
$apkAsset = $release.assets | Where-Object name -eq $apk
if (!$apkAsset) { throw 'Missing APK in draft. Re-run the draft job.' }
gh release download $tag -R $repo -p $apk -D $download --clobber
$unsigned = Join-Path $download $apk
if ($apkAsset.digest -ne "sha256:$((Get-FileHash $unsigned).Hash)") { throw 'APK download mismatch' }
$signed = Join-Path $stage $apk
try {
    $env:KNIGHT_STORE_PASS = [Net.NetworkCredential]::new('', $password).Password
    java -jar $signer sign --ks $store --ks-pass env:KNIGHT_STORE_PASS --v4-signing-enabled false --out $signed $unsigned
} finally {
    Remove-Item Env:KNIGHT_STORE_PASS -ErrorAction SilentlyContinue
}
java -jar $signer verify --verbose --print-certs $signed
$hash = (Get-FileHash $signed).Hash.ToLowerInvariant()
Set-Content $sums -Value ($desktop + "$hash  $apk") -Encoding ascii
gh release upload $tag -R $repo $signed $sums --clobber
$assets = gh release view $tag -R $repo --json assets --jq '.assets' | ConvertFrom-Json
foreach ($path in $signed, $sums) {
    $asset = $assets | Where-Object name -eq (Split-Path $path -Leaf)
    if ($asset.digest -ne "sha256:$((Get-FileHash $path).Hash)") { throw "Upload mismatch for $path" }
}
gh release edit $tag -R $repo --verify-tag --draft=false
