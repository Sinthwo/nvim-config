# Smoke-test profile startup in disposable XDG directories without downloads.
# Optionally copy an existing plugin cache: -PluginSource 'C:\...\nvim-data\lazy'
param([string]$PluginSource = '')
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$exe = Get-Command nvim.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1
$names = @('NVIM_APPNAME', 'NVIM_SMOKE_SCRIPT', 'NVIM_CODE_AUTO_INSTALL', 'XDG_CONFIG_HOME', 'XDG_DATA_HOME', 'XDG_STATE_HOME', 'XDG_CACHE_HOME')
$old = @{}
foreach ($name in $names) { $old[$name] = [Environment]::GetEnvironmentVariable($name, 'Process') }
$fixture = Join-Path ([IO.Path]::GetTempPath()) ('nvim-startup-check-' + [guid]::NewGuid().ToString('N'))
try {
    foreach ($kind in @('CONFIG', 'DATA', 'STATE', 'CACHE')) {
        [Environment]::SetEnvironmentVariable("XDG_${kind}_HOME", (Join-Path $fixture $kind), 'Process')
    }
    New-Item -ItemType Directory -Path $env:XDG_CONFIG_HOME -Force | Out-Null
    foreach ($app in @('nvim-code', 'nvim-jp')) {
        $target = Join-Path $env:XDG_CONFIG_HOME $app
        New-Item -ItemType Directory -Path $target -Force | Out-Null
        Copy-Item -LiteralPath (Join-Path $repo "$app/init.lua") -Destination $target
        Copy-Item -LiteralPath (Join-Path $repo "$app/lua") -Destination $target -Recurse
        if ($app -eq 'nvim-code') { Copy-Item -LiteralPath (Join-Path $repo "$app/scripts") -Destination $target -Recurse }
    }
    if ($PluginSource) {
        if (-not (Test-Path -LiteralPath (Join-Path $PluginSource 'lazy.nvim/lua/lazy/init.lua') -PathType Leaf)) { throw 'PluginSource must be a plugin cache containing lazy.nvim.' }
        $dataDir = Join-Path $env:XDG_DATA_HOME 'nvim-code-data'
        New-Item -ItemType Directory -Path $dataDir -Force | Out-Null
        Copy-Item -LiteralPath $PluginSource -Destination (Join-Path $dataDir 'lazy') -Recurse
        # Never download missing plugins or tools during the smoke test.
        $lazyConfig = Join-Path $env:XDG_CONFIG_HOME 'nvim-code/lua/config/lazy.lua'
        $configText = [IO.File]::ReadAllText($lazyConfig).Replace('install = {', 'install = { missing = false,')
        [IO.File]::WriteAllText($lazyConfig, $configText, (New-Object System.Text.UTF8Encoding $false))
        $env:NVIM_CODE_AUTO_INSTALL = '0'
    } else {
        # A minimal lazy.nvim double prevents downloads; plugin integration is not tested.
        $fakeLazy = Join-Path $env:XDG_DATA_HOME 'nvim-code-data/lazy/lazy.nvim/lua/lazy'
        New-Item -ItemType Directory -Path $fakeLazy -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $fakeLazy 'init.lua') -Value 'return { setup = function() end }' -Encoding ASCII
    }
    $env:NVIM_SMOKE_SCRIPT = Join-Path $PSScriptRoot 'smoke-profile.lua'
    foreach ($app in @('nvim-code', 'nvim-jp')) {
        $env:NVIM_APPNAME = $app
        $onEnter = "lua vim.api.nvim_create_autocmd('VimEnter',{once=true,callback=function() vim.schedule(function() dofile(vim.env.NVIM_SMOKE_SCRIPT) end) end})"
        & $exe.Source --headless -i NONE -n -c $onEnter
        if ($LASTEXITCODE -ne 0) { throw "Startup smoke test failed for $app" }
    }
} finally {
    foreach ($name in $names) { [Environment]::SetEnvironmentVariable($name, $old[$name], 'Process') }
    $resolved = [IO.Path]::GetFullPath($fixture)
    $temp = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
    if ($resolved.StartsWith($temp, [StringComparison]::OrdinalIgnoreCase) -and (Split-Path -Leaf $resolved) -match '^nvim-startup-check-[0-9a-f]{32}$' -and (Test-Path -LiteralPath $resolved)) {
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
