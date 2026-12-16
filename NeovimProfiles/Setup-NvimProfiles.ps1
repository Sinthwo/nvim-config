# Run with -WhatIf to preview an installation, upgrade, or restore.
[CmdletBinding(SupportsShouldProcess)]
param(
    [ValidateSet('Coding', 'Japanese')][string]$Profile = 'Coding',
    [ValidateNotNullOrEmpty()][string]$RestoreBackup
)

$ErrorActionPreference = 'Stop'

function Copy-ProfileDirectory([string]$Source, [string]$Destination, [string[]]$Omit) {
    $null = [IO.Directory]::CreateDirectory($Destination)
    foreach ($item in Get-ChildItem -LiteralPath $Source -Force) {
        if ($item.FullName -in $Omit) { continue }
        if ($item.LinkType -in @('Junction', 'SymbolicLink')) {
            throw "The setup source contains a linked path at '$($item.FullName)'."
        }
        $copy = Join-Path $Destination $item.Name
        if ($item.PSIsContainer) {
            Copy-ProfileDirectory $item.FullName $copy $Omit
        } else {
            [IO.File]::Copy($item.FullName, $copy)
        }
    }
}

$app = if ($Profile -eq 'Japanese') { 'nvim-jp' } else { 'nvim-code' }
$checkoutSource = [IO.Path]::GetFullPath((Join-Path (Split-Path -Parent $PSScriptRoot) $app))
$encodedSource = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($checkoutSource))
$exe = Get-Command nvim.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1
$previousApp = [Environment]::GetEnvironmentVariable('NVIM_APPNAME', 'Process')
try {
    $env:NVIM_APPNAME = $app
    # Resolve existing ancestors to detect overlaps through junctions. An ASCII
    # response preserves non-ASCII directory names in Windows PowerShell.
    $probe = @"
lua local function canonical(p)
  local real = vim.uv.fs_realpath(p)
  if real then return real end
  local parent = vim.fs.dirname(p)
  if not parent or parent == p then return p end
  return vim.fs.joinpath(canonical(parent), vim.fs.basename(p))
end
local config = vim.fn.stdpath('config')
local source = vim.base64.decode('$encodedSource')
io.write(vim.base64.encode(vim.json.encode({config=config, real_config=canonical(config), real_source=canonical(source)})))
"@ -replace '\r?\n', ' '
    $encoded = & $exe.Source --headless -u NONE -i NONE -n --cmd $probe +qa
    if ($LASTEXITCODE -ne 0 -or -not $encoded) {
        throw "Neovim could not resolve the configuration directory for $app."
    }
    $paths = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($encoded)) | ConvertFrom-Json
    $target = [IO.Path]::GetFullPath($paths.config)
} finally {
    [Environment]::SetEnvironmentVariable('NVIM_APPNAME', $previousApp, 'Process')
}

$parent = [IO.Path]::GetDirectoryName($target)
$comparison = [StringComparison]::OrdinalIgnoreCase
if (-not $parent -or -not [IO.Path]::GetFileName($target).Equals($app, $comparison)) {
    throw "Unexpected configuration directory for $app at '$target'."
}
if (Test-Path -LiteralPath $target) {
    $targetItem = Get-Item -LiteralPath $target -Force
    if (-not $targetItem.PSIsContainer -or $targetItem.LinkType) {
        throw "The configuration path '$target' must be a regular directory."
    }
}

$restoring = $PSBoundParameters.ContainsKey('RestoreBackup')
if ($restoring) {
    $backupItem = Get-Item -LiteralPath $RestoreBackup -Force
    $source = $backupItem.FullName
    if (-not $backupItem.PSIsContainer -or $backupItem.LinkType -or
        -not $backupItem.Parent.FullName.Equals($parent, $comparison) -or
        $backupItem.Name -notmatch "^$app\.(backup|before-restore)-\d{8}-\d{6}(-[\da-f-]+)?$") {
        throw "Choose a timestamped $app backup beside '$target'."
    }
    $action = "Restore from '$source' and back up the existing configuration if present"
} else {
    $source = $checkoutSource
    $realSource = [IO.Path]::GetFullPath($paths.real_source)
    $realTarget = [IO.Path]::GetFullPath($paths.real_config)
    if ($realTarget.Equals($realSource, $comparison) -or
        $realTarget.StartsWith("$realSource\", $comparison) -or $realSource.StartsWith("$realTarget\", $comparison)) {
        throw 'The source and installation directories overlap. Use a separate checkout or configuration directory.'
    }
    $action = "Install from '$source', preserving local settings and backing up the existing configuration if present"
}
if (-not $restoring -and -not (Test-Path -LiteralPath (Join-Path $source 'init.lua') -PathType Leaf)) {
    throw "The configuration at '$source' must contain init.lua."
}
if (-not $PSCmdlet.ShouldProcess($target, $action)) { return }

$id = (Get-Date -Format 'yyyyMMdd-HHmmss-fff') + '-' + [guid]::NewGuid().ToString('N')
$backup = "$target.backup-$id"
$stage = "$target.setup-$id"
$lockPath = "$target.setup.lock"
$settings = if ($Profile -eq 'Japanese') {
    'jp-settings.json'
} else {
    'backgrounds\selected-background.txt', 'backgrounds\favorite-backgrounds.txt', 'backgrounds\background-mode.txt'
}

$null = [IO.Directory]::CreateDirectory($parent)
try {
    $lock = [IO.FileStream]::new($lockPath, [IO.FileMode]::CreateNew, [IO.FileAccess]::ReadWrite,
        [IO.FileShare]::None, 4096, [IO.FileOptions]::DeleteOnClose)
} catch {
    throw "Could not lock '$target' for setup. Check for another setup process and verify that '$parent' is writable. $($_.Exception.Message)"
}
try {
    # Only carry forward settings from the installation being upgraded.
    $omit = if (-not $restoring) {
        foreach ($relative in $settings) { Join-Path $source $relative }
    }
    Copy-ProfileDirectory $source $stage $omit
    if (-not $restoring) {
        foreach ($relative in $settings) {
            $oldSetting = Join-Path $target $relative
            $stagedSetting = Join-Path $stage $relative
            if ([IO.File]::Exists($oldSetting)) {
                $null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($stagedSetting))
                [IO.File]::Copy($oldSetting, $stagedSetting)
            }
        }
    }

    $backedUp = [IO.Directory]::Exists($target)
    if ($backedUp) { [IO.Directory]::Move($target, $backup) }
    try {
        [IO.Directory]::Move($stage, $target)
    } catch {
        if ($backedUp) {
            try {
                [IO.Directory]::Move($backup, $target)
            } catch {
                throw "Setup could not activate the new configuration or move the prior one back. The prior configuration is at '$backup'. $($_.Exception.Message)"
            }
        }
        throw
    }

    if ($restoring) { Write-Output "Restored $Profile configuration at '$target' from '$source'." }
    else { Write-Output "Installed $Profile configuration at '$target'." }
    if ($backedUp) { Write-Output "Previous configuration backup: $backup" }
} finally {
    try {
        $resolvedStage = [IO.Path]::GetFullPath($stage)
        if ([IO.Path]::GetDirectoryName($resolvedStage).Equals($parent, $comparison) -and
            [IO.Path]::GetFileName($resolvedStage).Equals("$app.setup-$id", $comparison) -and
            [IO.Directory]::Exists($resolvedStage)) {
            Remove-Item -LiteralPath $resolvedStage -Recurse -Force -Confirm:$false
        }
    } finally {
        $lock.Dispose()
    }
}
