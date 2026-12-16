# Neovim profiles on Windows

The repository contains the coding configuration in `nvim-code/` and a separate
Japanese writing and study configuration in `nvim-jp/`. Both use Neovim 0.12+
with their pinned plugins. A separate process selects each profile; close
Neovim with `:qa` before switching. The coding profile keeps the companion
WezTerm wallpaper and dashboard integration.

## Japanese profile preview

| Study dashboard | Writing page |
| --- | --- |
| [![Japanese study dashboard with shortcuts](../docs/screenshots/japanese_dashboard.png)](../docs/screenshots/japanese_dashboard.png) | [![Japanese writing page with a vocabulary table and checklist](../docs/screenshots/japanese_writing.png)](../docs/screenshots/japanese_writing.png) |

The [screenshot gallery](../docs/screenshots/README.md#japanese-writing-profile) also shows the kana and kanji references.

## Install or update a profile

Install Neovim and the other [requirements](../README.md#requirements).
Close Neovim, open PowerShell in the repository folder, and use the first
command to preview installation. Run the second command to apply it.

```powershell
& '.\NeovimProfiles\Setup-NvimProfiles.ps1' -Profile Coding -WhatIf
& '.\NeovimProfiles\Setup-NvimProfiles.ps1' -Profile Coding
```

The script asks `nvim.exe` for the selected profile's config directory and
honors `XDG_CONFIG_HOME`. Updating saves the current config in a timestamped
backup and prints its path. Coding updates keep the selected wallpaper,
favorites, and rotation mode. Japanese updates keep `jp-settings.json`, which
stores note locations and Anki settings. Other local config edits and custom
images are stored in the backup. Copy personal images into the same relative
locations in the new wallpaper folder to use them again. Plugin caches and
Japanese study history live outside the config directory and are kept in place.

To restore, close Neovim and enter the path printed during an earlier setup.
Use the same profile you used to create the backup. The script keeps that
backup and saves the current config in a new backup before restoring.
If a backup contains junctions or symbolic links, use a manual directory
restore to keep those links.

```powershell
$backup = Read-Host 'Directory of the backup to restore'
& '.\NeovimProfiles\Setup-NvimProfiles.ps1' -Profile Coding -RestoreBackup $backup -WhatIf
& '.\NeovimProfiles\Setup-NvimProfiles.ps1' -Profile Coding -RestoreBackup $backup
```

After updating or restoring a coding config, run `:Lazy restore` and restart
Neovim to use its pinned plugin versions. Use `:checkhealth coding` or
`:JapaneseHealth` for setup diagnostics in the corresponding profile. See
[WezTerm installation](../README.md#optional-wezterm-configuration) for the
companion terminal setup.

## Install the Japanese profile

The Japanese profile can be installed on its own. Use `Japanese` in place of
`Coding` in the install, update, or restore commands above.

```powershell
& '.\NeovimProfiles\Setup-NvimProfiles.ps1' -Profile Japanese -WhatIf
& '.\NeovimProfiles\Setup-NvimProfiles.ps1' -Profile Japanese
```

To add the optional `nvim`, `nvim-code`, and `nvim-jp` commands, copy the
launcher from the repository folder in PowerShell.

```powershell
# Keep the launcher beside your PowerShell profile.
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$launcherDir = Join-Path (Split-Path -Parent $PROFILE) 'NeovimProfiles'
New-Item -ItemType Directory -Path $launcherDir -Force -ErrorAction Stop | Out-Null
$launcherFile = Join-Path $launcherDir 'NvimProfiles.ps1'
if (Test-Path -LiteralPath $launcherFile) {
    Copy-Item -LiteralPath $launcherFile -Destination "$launcherFile.backup-$stamp" -ErrorAction Stop
}
Copy-Item -LiteralPath '.\NeovimProfiles\NvimProfiles.ps1' -Destination $launcherFile -ErrorAction Stop
. $launcherFile
```

For future PowerShell sessions, add this line once to your existing `$PROFILE`:

```powershell
. (Join-Path (Split-Path -Parent $PROFILE) 'NeovimProfiles\NvimProfiles.ps1')
```

## Launch a profile

| PowerShell command | Behavior |
| --- | --- |
| `nvim` | Show Coding/Japanese menu in an interactive terminal with no arguments |
| `nvim-code` | Start `NVIM_APPNAME=nvim-code` |
| `nvim-jp` | Start `NVIM_APPNAME=nvim-jp` |
| `nvim file.lua` / `nvim --headless ...` | Use coding directly, without a menu |
| `nvim.exe` | Run the executable directly, bypassing the launcher |

The launcher temporarily sets `NVIM_APPNAME` and restores its previous process
value when Neovim exits. Coding uses `nvim-code`; Japanese uses `nvim-jp`.
Running `nvim.exe` directly without `NVIM_APPNAME` uses Neovim's default `nvim`
profile, not the coding profile. Each profile has its own Neovim data, state,
and cache directories. Japanese plugins, parsers, undo files, and study logs use separate Neovim data
directories, normally `$env:LOCALAPPDATA\nvim-jp-data`. This directory is not
part of the shared configuration.

## First Japanese session

Press **S** on the dashboard for a short review of due cards and earlier
mistakes, followed by the option to resume the beginner lesson.

Run `nvim-jp` and press Enter on the dashboard to start the offline beginner
lesson. Run `:JapaneseWorkspace` for a local Markdown folder or `:JPSetup` to
select an existing Obsidian vault containing `.obsidian`. Both save the setup to
a local, Git-ignored `jp-settings.json`. To add the optional Markdown plugins,
run `:JPMarkdownInstall` with Git available. Reopen the profile after configuring
a vault to enable the Obsidian integration.

Use `:JPToday` for today's journal, `:JPVocabAdd` for vocabulary, and `:JPHelp`
for the full command and shortcut reference. Use Windows Japanese IME
(`Win+Space`), then select Hiragana mode (あ) in the IME menu to type Japanese.
`:JPMarkdownParsers` installs Markdown, inline Markdown, YAML, and HTML parsers;
it needs Tree-sitter CLI 0.26.1+, `curl`,
`tar`, and a C compiler. The basic writing commands still work if optional
plugins cannot be downloaded.

Dictionary lookup uses the built-in local dictionary. `:JPDictionaryOnline`
opens Jisho in your browser. Optional Anki commands require
Anki, AnkiConnect on `127.0.0.1:8765`, and `curl`; each new card is reviewed and
confirmed in the profile. Quizzes are self-rated, and automatic Romaji uses
only the Kana reading you enter. See [Japanese help](../nvim-jp/JP-HELP.md) and
[Markdown setup](../nvim-jp/docs/MARKDOWN-OBSIDIAN.md).

The installation guide, in-editor help, and study templates are currently in English.
See the [complete practice example](../nvim-jp/JP-HELP.md#a-complete-practice-example)
for creating a prompt, writing an answer, and using the stage references.
