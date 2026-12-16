# Exercise preview, installation, upgrades, and rollback against disposable profiles.
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$temp = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
$fixture = Join-Path $temp ('nvim-setup-check-' + [guid]::NewGuid().ToString('N'))
$names = @('NVIM_APPNAME', 'NVIM_BACKGROUND_DIR', 'XDG_CONFIG_HOME', 'XDG_DATA_HOME', 'XDG_STATE_HOME', 'XDG_CACHE_HOME')
$original = @{}
foreach ($name in $names) { $original[$name] = [Environment]::GetEnvironmentVariable($name, 'Process') }

function Assert-Setup($Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}

function Write-Fixture([string]$Path, [string]$Text) {
    $null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path))
    [IO.File]::WriteAllText($Path, $Text)
}

function Assert-SetupFailure([scriptblock]$Command, [string]$Pattern) {
    try {
        & $Command
    } catch {
        Assert-Setup ($_.Exception.Message -like $Pattern) "Unexpected error: $($_.Exception.Message)"
        return
    }
    throw "Expected an error matching '$Pattern'."
}

try {
    foreach ($kind in @('CONFIG', 'DATA', 'STATE', 'CACHE')) {
        [Environment]::SetEnvironmentVariable("XDG_${kind}_HOME", (Join-Path $fixture ("$kind [fixture] " + [char]0x00E9)), 'Process')
    }
    $env:NVIM_APPNAME = 'setup-test-original'
    $env:NVIM_BACKGROUND_DIR = Join-Path $fixture 'external wallpapers'
    $externalSelection = Join-Path $env:NVIM_BACKGROUND_DIR 'selected-background.txt'
    Write-Fixture $externalSelection 'External background'

    $checkoutRoot = Join-Path $fixture 'CheckoutRoot'
    $checkout = Join-Path $checkoutRoot 'Checkout [fixture]'
    $setup = Join-Path $checkout 'NeovimProfiles\Setup-NvimProfiles.ps1'
    $null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($setup))
    [IO.File]::Copy((Join-Path $repo 'NeovimProfiles\Setup-NvimProfiles.ps1'), $setup)
    $codingSource = Join-Path $checkout 'nvim-code'
    $japaneseSource = Join-Path $checkout 'nvim-jp'
    Write-Fixture (Join-Path $codingSource 'init.lua') '-- Coding v1'
    Write-Fixture (Join-Path $codingSource 'backgrounds\.gitkeep') ''
    $hiddenFile = Join-Path $codingSource 'hidden.txt'
    Write-Fixture $hiddenFile 'Hidden example'
    [IO.File]::SetAttributes($hiddenFile, [IO.FileAttributes]::Hidden)
    Write-Fixture (Join-Path $codingSource 'backgrounds\background-mode.txt') 'Checkout setting'
    Write-Fixture (Join-Path $japaneseSource 'init.lua') '-- Japanese'
    Write-Fixture (Join-Path $japaneseSource 'jp-settings.json') '{"local_root":"Checkout setting"}'

    $coding = Join-Path $env:XDG_CONFIG_HOME 'nvim-code'
    $japanese = Join-Path $env:XDG_CONFIG_HOME 'nvim-jp'
    $null = & $setup -WhatIf
    Assert-Setup (-not [IO.Directory]::Exists($env:XDG_CONFIG_HOME)) 'Preview created the target parent.'
    Assert-Setup ($env:NVIM_APPNAME -eq 'setup-test-original') 'Preview changed NVIM_APPNAME.'

    $null = & $setup
    $codingInit = Join-Path $coding 'init.lua'
    Assert-Setup ([IO.File]::ReadAllText($codingInit) -eq '-- Coding v1') 'Fresh coding install missed init.lua.'
    Assert-Setup ([IO.File]::Exists((Join-Path $coding 'backgrounds\.gitkeep'))) 'Install missed a dotfile.'
    Assert-Setup ([IO.File]::ReadAllText((Join-Path $coding 'hidden.txt')) -eq 'Hidden example') 'Install missed a hidden file.'
    $settingPath = Join-Path $coding 'backgrounds\background-mode.txt'
    Assert-Setup (-not [IO.File]::Exists($settingPath)) 'Fresh install imported a machine-local checkout setting.'
    foreach ($name in @('selected-background.txt', 'favorite-backgrounds.txt', 'background-mode.txt')) {
        Write-Fixture (Join-Path $coding "backgrounds\$name") "Installed $name"
    }
    Write-Fixture (Join-Path $coding 'custom.lua') '-- My customization'
    $dataMarker = Join-Path $env:XDG_DATA_HOME 'nvim-code-data\existing-data.txt'
    Write-Fixture $dataMarker 'Keep data'
    Write-Fixture (Join-Path $codingSource 'init.lua') '-- Coding v2'

    $null = & $setup -WhatIf
    Assert-Setup ([IO.File]::ReadAllText($codingInit) -eq '-- Coding v1') 'Upgrade preview changed the install.'
    Assert-Setup (@([IO.Directory]::GetDirectories($env:XDG_CONFIG_HOME)).Count -eq 1) 'Upgrade preview created a backup or stage.'
    $null = & $setup -Profile Coding
    Assert-Setup ([IO.File]::ReadAllText($codingInit) -eq '-- Coding v2') 'Upgrade missed the new version.'
    foreach ($name in @('selected-background.txt', 'favorite-backgrounds.txt', 'background-mode.txt')) {
        Assert-Setup ([IO.File]::ReadAllText((Join-Path $coding "backgrounds\$name")) -eq "Installed $name") "Upgrade lost $name."
    }
    $backup = @([IO.Directory]::GetDirectories($env:XDG_CONFIG_HOME, 'nvim-code.backup-*'))
    Assert-Setup ($backup.Count -eq 1) 'Upgrade did not create exactly one backup.'
    Assert-Setup ([IO.File]::ReadAllText((Join-Path $backup[0] 'custom.lua')) -eq '-- My customization') 'Backup lost a prior customization.'

    $null = & $setup -RestoreBackup $backup[0] -WhatIf
    Assert-Setup ([IO.File]::ReadAllText($codingInit) -eq '-- Coding v2') 'Restore preview changed the install.'
    $null = & $setup -RestoreBackup $backup[0]
    Assert-Setup ([IO.File]::ReadAllText($codingInit) -eq '-- Coding v1') 'Restore did not recover the previous config.'
    Assert-Setup ([IO.Directory]::Exists($backup[0])) 'Restore consumed the source backup.'
    $backups = @([IO.Directory]::GetDirectories($env:XDG_CONFIG_HOME, 'nvim-code.backup-*'))
    Assert-Setup ($backups.Count -eq 2) 'Restore did not back up the replaced version.'
    $replaced = $backups | Where-Object { $_ -ne $backup[0] }
    Assert-Setup ([IO.File]::ReadAllText((Join-Path $replaced 'init.lua')) -eq '-- Coding v2') 'Restore backup lost the replaced version.'
    Assert-Setup ([IO.File]::ReadAllText($dataMarker) -eq 'Keep data') 'Setup changed profile data.'
    Assert-Setup ([IO.File]::ReadAllText($externalSelection) -eq 'External background') 'Setup changed external wallpaper settings.'

    $null = & $setup -Profile Japanese
    $jpSettings = Join-Path $japanese 'jp-settings.json'
    Assert-Setup (-not [IO.File]::Exists($jpSettings)) 'Japanese fresh install imported checkout settings.'
    Write-Fixture $jpSettings '{"local_root":"My workspace"}'
    $null = & $setup -Profile Japanese
    Assert-Setup ([IO.File]::ReadAllText($jpSettings) -eq '{"local_root":"My workspace"}') 'Japanese upgrade lost installed settings.'
    Assert-SetupFailure { & $setup -Profile Japanese -RestoreBackup $backup[0] } '*Choose a timestamped nvim-jp backup*'
    Assert-Setup ($env:NVIM_APPNAME -eq 'setup-test-original') 'A failed setup changed NVIM_APPNAME.'

    # A setup already in progress must prevent a second operation.
    $lock = [IO.File]::Open("$coding.setup.lock", [IO.FileMode]::CreateNew, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
    try {
        Assert-SetupFailure { & $setup -Profile Coding } '*Could not lock*'
    } finally {
        $lock.Dispose()
        [IO.File]::Delete("$coding.setup.lock")
    }
    Assert-Setup (-not ([IO.Directory]::GetDirectories($env:XDG_CONFIG_HOME) -like '*.setup-*')) 'Setup left a staging directory.'

    $env:XDG_CONFIG_HOME = $checkout
    Assert-SetupFailure { & $setup -Profile Coding } '*source and installation directories overlap*'

    $alias = Join-Path $fixture 'AncestorAlias'
    $null = New-Item -ItemType Junction -Path $alias -Target $checkoutRoot
    try {
        $env:XDG_CONFIG_HOME = Join-Path $alias 'Checkout [fixture]'
        Assert-SetupFailure { & $setup -Profile Coding } '*source and installation directories overlap*'
    } finally {
        [IO.Directory]::Delete($alias)
    }

    $env:XDG_CONFIG_HOME = [IO.Path]::GetDirectoryName($coding)
    $sourceLink = Join-Path $codingSource 'linked-source'
    $null = New-Item -ItemType Junction -Path $sourceLink -Target $env:NVIM_BACKGROUND_DIR
    try {
        Assert-SetupFailure { & $setup -Profile Coding } '*setup source contains a linked path*'
        Assert-Setup ([IO.File]::ReadAllText($codingInit) -eq '-- Coding v1') 'Staging failure changed the live configuration.'
        Assert-Setup (@([IO.Directory]::GetDirectories($env:XDG_CONFIG_HOME, 'nvim-code.backup-*')).Count -eq 2) 'Staging failure created a backup.'
    } finally {
        [IO.Directory]::Delete($sourceLink)
    }
    Assert-Setup (-not ([IO.Directory]::GetDirectories($env:XDG_CONFIG_HOME) -like '*.setup-*')) 'Staging failure left a staging directory.'

    $env:XDG_CONFIG_HOME = Join-Path $fixture 'Previously Backed Up'
    $legacyBackup = Join-Path $env:XDG_CONFIG_HOME 'nvim-code.before-restore-20261215-124500'
    Write-Fixture (Join-Path $legacyBackup 'init.vim') '" Legacy configuration'
    $null = & $setup -RestoreBackup $legacyBackup
    Assert-Setup ([IO.File]::ReadAllText((Join-Path $env:XDG_CONFIG_HOME 'nvim-code\init.vim')) -eq '" Legacy configuration') 'Restore failed without a current installation.'

    Write-Output 'PASS: Setup previews, fresh installs, upgrade settings, backups, rollback, and safety checks'
} finally {
    foreach ($name in $names) { [Environment]::SetEnvironmentVariable($name, $original[$name], 'Process') }
    $resolved = [IO.Path]::GetFullPath($fixture)
    if ([IO.Path]::GetDirectoryName($resolved).Equals($temp.TrimEnd('\'), [StringComparison]::OrdinalIgnoreCase) -and
        [IO.Path]::GetFileName($resolved) -match '^nvim-setup-check-[0-9a-f]{32}$' -and
        [IO.Directory]::Exists($resolved)) {
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
