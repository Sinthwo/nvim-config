# Run from the repository root with PowerShell. No plugins or profiles are loaded.
$ErrorActionPreference = 'Stop'
$exe = Get-Command nvim.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1
$names = @('NVIM_APPNAME', 'XDG_CONFIG_HOME', 'XDG_DATA_HOME', 'XDG_STATE_HOME', 'XDG_CACHE_HOME')
$original = @{}
foreach ($name in $names) { $original[$name] = [Environment]::GetEnvironmentVariable($name, 'Process') }
$fixture = Join-Path ([IO.Path]::GetTempPath()) ('nvim-profile-check-' + [guid]::NewGuid().ToString('N'))
try {
    foreach ($kind in @('CONFIG', 'DATA', 'STATE', 'CACHE')) {
        [Environment]::SetEnvironmentVariable("XDG_${kind}_HOME", (Join-Path $fixture $kind), 'Process')
    }
    $profiles = @{}
    foreach ($app in @('nvim-code', 'nvim-jp')) {
        $env:NVIM_APPNAME = $app
        $probe = "lua io.write(vim.json.encode({config=vim.fn.stdpath('config'),data=vim.fn.stdpath('data'),state=vim.fn.stdpath('state'),cache=vim.fn.stdpath('cache')}))"
        $json = & $exe.Source --headless -u NONE -i NONE -n --cmd $probe +qa
        if ($LASTEXITCODE -ne 0) { throw "Could not inspect $app paths" }
        $profiles[$app] = $json | ConvertFrom-Json
    }
    foreach ($kind in @('config', 'data', 'state', 'cache')) {
        $code = $profiles['nvim-code'].$kind
        $jp = $profiles['nvim-jp'].$kind
        if (-not $code -or -not $jp -or $code -eq $jp) { throw "Profiles share or lack a $kind path" }
        if ($code -notlike '*nvim-code*' -or $jp -notlike '*nvim-jp*') { throw "Unexpected $kind paths: $code, $jp" }
    }
    Write-Output 'PASS: Real Neovim reports separate config, data, state, and cache paths for both profiles'
} finally {
    foreach ($name in $names) { [Environment]::SetEnvironmentVariable($name, $original[$name], 'Process') }
}
