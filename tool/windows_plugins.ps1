# Junctions allow Flutter to use the pub cache without enabling Windows developer mode.
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path $PSScriptRoot -Parent)
$links = 'windows/flutter/ephemeral/.plugin_symlinks'
New-Item -ItemType Directory -Force $links | Out-Null
$plugins = (Get-Content .flutter-plugins-dependencies -Raw | ConvertFrom-Json).plugins.windows
foreach ($plugin in $plugins) {
    $target = $plugin.path.Replace('\\','\')
    $link = Join-Path $links $plugin.name
    if (!(Test-Path $link)) {
        New-Item -ItemType Junction -Path $link -Target $target | Out-Null
    }
}
