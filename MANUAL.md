# Windows user manual

**Languages:** English | [Français](MANUAL.fr.md) | [Deutsch](MANUAL.de.md) | [日本語](MANUAL.ja.md)

**This Neovim and WezTerm configuration is for Windows.** This manual covers
installation, everyday shortcuts, optional tools, and customization. The
examples use PowerShell and resolve paths for the current user.

## Contents

- [Installation and first launch](#installation-and-first-launch)
- [Updating and restoring](#updating-and-restoring)
- [Dashboard and notifications](#dashboard-and-notifications)
- [Editing and shortcuts](#editing-and-shortcuts)
- [Finding files and using the explorer](#finding-files-and-using-the-explorer)
- [Language support and formatting](#language-support-and-formatting)
- [Python debugging](#python-debugging)
- [Git and project terminals](#git-and-project-terminals)
- [Project workspaces](#project-workspaces)
- [AI session workspaces](#ai-session-workspaces)
- [Azure and cloud tools](#azure-and-cloud-tools)
- [CSV and TSV tables](#csv-and-tsv-tables)
- [Image and PDF previews](#image-and-pdf-previews)
- [Markdown and Obsidian](#markdown-and-obsidian)
- [Japanese writing profile](#japanese-writing-profile)
- [WezTerm and wallpapers](#wezterm-and-wallpapers)
- [Customization and privacy](#customization-and-privacy)
- [Plugin management](#plugin-management)
- [Troubleshooting](#troubleshooting)
- [Validate the configuration](#validate-the-configuration)

## Installation and first launch

Follow the [README installation steps](README.md#install-on-windows). The copy
command puts the files directly in Neovim's configuration directory. Check that
it has not created an extra `nvim` folder inside that directory. The first launch
needs an internet connection to download plugins and language tools.

After installing command-line tools, open a new PowerShell window so it picks
up the updated `PATH`. Check that the core tools are available:

```powershell
nvim --version
git --version
fzf --version
rg --version
wezterm --version
```

The pinned Tree-sitter version
[requires](https://github.com/nvim-treesitter/nvim-treesitter/blob/a2f694478be07f89c2d03cc17858a8745a400c4b/README.md)
Neovim 0.12 or newer, Tree-sitter CLI 0.26.1 or newer, `curl`, `tar`, and a
C compiler. Mason installs the CLI automatically. Install a compiler separately.
If you use MSVC, start WezTerm from Developer PowerShell so Neovim can find
the compiler and its environment settings.

Language-server installation starts when you open a source file. Formatters and
debugpy begin installing shortly after startup. Leave the first session open until
`:Lazy` and `:Mason` show that installation has finished, then restart Neovim.
Neovim retries parser installation after Mason finishes installing its tools.

Use these commands to check the setup:

```vim
:checkhealth
:Mason
:ConformInfo
:messages
```

## Updating and restoring

Use the [PowerShell setup script](NeovimProfiles/README.md#install-or-update-a-profile)
to preview and perform a profile update or restore a backup. The manual steps
below also cover migration from the old default profile and WezTerm recovery.

### Moving from the old default coding profile

The coding profile now uses `NVIM_APPNAME=nvim-code`. Its configuration and
Neovim data, state, and cache directories are separate from the old default
`nvim` profile. The Japanese profile continues to use `nvim-jp`.

1. Close all Neovim instances. Keep the old default `nvim` configuration and
   data directories in place as a backup; do not rename or delete them.
2. Install `nvim-code` using the README. If that destination already exists,
   the installation backs it up. Keep the printed path.
3. Review your old configuration and copy or merge personal Lua changes,
   wallpaper selections, and personal images into the new profile. The update
   instructions below describe the wallpaper files. Do not copy the entire old
   configuration over the new one.
4. Install or restore plugins and tools in `nvim-code`, then check your sessions
   and other personal state. Plugin data and caches do not automatically move;
   reinstalling them avoids copying stale paths. Copy personal state selectively
   only after checking it. Your Japanese notes and study state are unaffected.
5. Verify the new profile before deciding whether to remove the old files. To
   roll back, use the old default profile with `nvim.exe` and no `NVIM_APPNAME`.

On Windows, the old config is normally `%LOCALAPPDATA%\nvim` and the new one
`%LOCALAPPDATA%\nvim-code`; XDG overrides may change those locations. Query
`stdpath()` with each app name when in doubt.

### Update an installed configuration

1. Save your work and close every Neovim process using this configuration. In
   your repository checkout, commit or stash your own changes, then run
   `git pull --ff-only` to get the new files. Check any changed requirements.
2. Repeat the README's Neovim installation block. It moves your installed
   configuration to a timestamped backup and prints its path. Only run the
   separate WezTerm block if you also want to replace the terminal configuration.
3. Before reopening Neovim, use the following block to keep your wallpaper
   selection, favorites, and startup mode when using the default image folder.
   Enter the backup path printed in step 2.

```powershell
$backupDir = Read-Host 'Full path of the Neovim backup printed during installation'
$previousApp = [Environment]::GetEnvironmentVariable('NVIM_APPNAME', 'Process')
try {
    $env:NVIM_APPNAME = 'nvim-code'
    $nvimDir = (& nvim.exe --headless -u NONE -i NONE -n --cmd 'lua io.write(vim.fn.stdpath("config"))' +qa).Trim()
    if ($LASTEXITCODE -ne 0 -or -not $nvimDir) { throw 'Could not find the coding config directory.' }
} finally {
    if ($null -eq $previousApp) { Remove-Item Env:NVIM_APPNAME -ErrorAction SilentlyContinue }
    else { $env:NVIM_APPNAME = $previousApp }
}
if (-not (Test-Path -LiteralPath $backupDir -PathType Container)) { throw 'Backup directory not found.' }
foreach ($name in @('selected-background.txt', 'favorite-backgrounds.txt', 'background-mode.txt')) {
    $saved = Join-Path $backupDir "backgrounds\$name"
    if (Test-Path -LiteralPath $saved -PathType Leaf) {
        Copy-Item -LiteralPath $saved -Destination (Join-Path $nvimDir "backgrounds\$name") -Force -ErrorAction Stop
    }
}
```

Copy any personal images from the old `backgrounds` folder into the matching
location in the new one. If you use `NVIM_BACKGROUND_DIR`, that external folder
and its selections are unaffected. Review and merge your Lua customizations
and WezTerm font or appearance settings from the backups; copying all the old
Lua files back would replace the update. See the
[Japanese profile update instructions](NeovimProfiles/README.md#install-the-japanese-profile)
for preserving its separate `jp-settings.json`.

Open Neovim, run `:Lazy restore` to align installed plugins with the new
`lazy-lock.json`, and restart. Check `:checkhealth`, `:Mason`, and `:ConformInfo`.
Use `:Lazy update` only when intentionally changing plugin versions.

### Restore a configuration backup

Close Neovim. Run this block in PowerShell, selecting the timestamped config
backup you want to restore. It keeps the current config in another directory
before moving the backup into place. If installation failed after creating a
backup, the same steps work even when the active config folder is absent.

```powershell
$previousApp = [Environment]::GetEnvironmentVariable('NVIM_APPNAME', 'Process')
try {
    $env:NVIM_APPNAME = 'nvim-code'
    $nvimDir = (& nvim.exe --headless -u NONE -i NONE -n --cmd 'lua io.write(vim.fn.stdpath("config"))' +qa).Trim()
    if ($LASTEXITCODE -ne 0 -or -not $nvimDir) { throw 'Could not find the coding config directory.' }
} finally {
    if ($null -eq $previousApp) { Remove-Item Env:NVIM_APPNAME -ErrorAction SilentlyContinue }
    else { $env:NVIM_APPNAME = $previousApp }
}
$backupDir = (Resolve-Path -LiteralPath (Read-Host 'Full path of the Neovim backup to restore') -ErrorAction Stop).ProviderPath
if (-not (Test-Path -LiteralPath (Join-Path $backupDir 'init.lua') -PathType Leaf)) { throw 'Select a config backup containing init.lua.' }
if (-not $backupDir.StartsWith("$nvimDir.backup-", [StringComparison]::OrdinalIgnoreCase)) { throw 'Select a timestamped backup beside this config directory.' }
if (Test-Path -LiteralPath $nvimDir) {
    $beforeRestore = "$nvimDir.before-restore-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
    Move-Item -LiteralPath $nvimDir -Destination $beforeRestore -ErrorAction Stop
    Write-Host "Replaced configuration saved at: $beforeRestore"
}
Move-Item -LiteralPath $backupDir -Destination $nvimDir -ErrorAction Stop
```

Restart Neovim, run `:Lazy restore`, and restart once more to use that backup's
plugin revisions. Plugin data, Mason tools, and personal vault files are not
rolled back by restoring the config folder. To restore WezTerm, close it,
rename the current `$HOME\.wezterm.lua` to a new backup name, then copy the
chosen `.wezterm.lua.backup-*` file to `$HOME\.wezterm.lua` and reopen WezTerm.

## Dashboard and notifications

The Snacks dashboard opens when Neovim starts without a file. Use `:Dashboard`
or `Space u D` to open it again. Press `x` on the dashboard or run
`:DashboardClose` while it is focused to close it and open an empty buffer.

| Dashboard key | Action |
| --- | --- |
| `f` / `g` / `r` | Find a file / search text / open a recent file |
| `e` / `n` | Open the explorer / create a file |
| `l` / `c` | Manage plugins / find a configuration file |
| `t` / `Shift+Q` | Open the terminal panel / quit Neovim |
| `x` / `q` | Close the dashboard |
| `d` | Browse TODO boards |

`Space u n` or `:Notifications` opens notification history. `Space u d`,
`Space u N`, and `:NotifyDismiss` dismiss visible notifications.

The TODO manager keeps project Kanban boards in the coding profile's local
state directory under `todo`, outside project folders. Run `:CTodo` (or type
`:C-Todo`) from a project and enter its name to create a board for that project
folder. It starts with To do, In progress, and Done columns. Run `:ToDo`, type
`:todo`, or press `Space t d` to open the board for the current folder; when no
board matches, the board list opens. The dashboard's `d` or `:TodoBoards`
always opens the list of boards.

Board filenames start with the project name and end with a short identifier so
projects with the same name have separate files. Older ID-only filenames are
updated the next time the board is saved.

Each colored column header shows its card count, and each card shows its
priority. On a board, `a` adds a card, `Tab` / `Shift+Tab` selects a column,
`j` / `k` move between rows, and `h` / `l` move the highlighted card between
columns. The highlight follows the card when it moves.
Enter opens the selected card's checklist. Each step can have a target date and
its own completion status. Use `a` to add a step, Space to check or reopen it,
`d` to set its date as `YYYY-MM-DD` (or clear it with an empty input), and Enter
to edit, reorder, or delete it. `q` returns to the board. Cards show their
checklist progress and nearest unfinished target date. An overdue date is
highlighted and marked with `!`. Use `h` or `l` on the board to move the card
to Done when ready.

On the board, `m` opens card actions, including editing, priority, and deletion.
Press Delete on the board to remove the selected card or inside a checklist to
remove the selected step. Both ask for confirmation. Steps are numbered in
checklist order. Press `w` in a card to open, add, or remove website links.
`q` closes the board. `Space f t` continues to find TODO
comments in code. The TODO state directory is separate from configuration
backups; back it up separately to move boards to another computer.

## Editing and shortcuts

Neovim has normal mode for navigation and commands, insert mode for typing,
and visual mode for selections. Press `i` to type, `Esc` to return to normal
mode, and `v` to select text. Enter commands with `:` in normal mode.

The leader key is **Space**, and the local leader is **backslash**. A shortcut such
as `Space b c` means press the keys one after another in normal mode. Uppercase
letters matter. Press Space and wait for Which-Key to show the available shortcuts.

| Keys or command | Action |
| --- | --- |
| `Ctrl+S` | Save in normal or insert mode |
| `:w` / `:q` / `:wq` | Save / close window / save and close |
| `Esc` | Clear highlighted search results in normal mode |
| `/text`, then `n` / `N` | Search, next / previous match |
| `u` / `Ctrl+R` | Undo / redo |
| `Ctrl+H` / `Ctrl+J` / `Ctrl+K` / `Ctrl+L` | Focus the left / lower / upper / right split |
| `Space s v` / `Space s h` | Create a vertical / horizontal split |
| `Space s c` | Close the current split |
| `Ctrl+Tab` / `Ctrl+Shift+Tab` | Next / previous buffer, with WezTerm forwarding |
| `Space b n` / `Space b p` | Next / previous buffer using leader keys |
| `Space b P` | Pick a buffer by its displayed label |
| `Space b c` | Close the current buffer |
| `Space b o` | Close other buffers; unsaved buffers are retained |
| `Space b l` / `Space b r` | Close buffers to the left / right |
| `Space u u` | Toggle the undo-history tree |
| `Space u z` | Toggle Zen mode |
| `Space u n` | Show notification history |

The tabs along the top show **buffers**, usually open files. WezTerm has its
own terminal tabs. Save modified files before closing them to avoid prompts
or a refused close.

Completion uses Blink's [super-tab preset](https://cmp.saghen.dev/configuration/keymap).
Tab accepts a suggestion or advances through a snippet; `Shift+Tab` moves back
through a snippet. `Ctrl+Space` opens completion, `Ctrl+N/P` selects suggestions,
and `Ctrl+E` dismisses the menu. Documentation opens automatically after a short
delay. Automatic bracket pairing and surround editing are also enabled.

## Finding files and using the explorer

| Keys | Action |
| --- | --- |
| `Ctrl+P` / `Space f f` | Find a file |
| `Ctrl+Shift+F` / `Space f g` | Search project text |
| `Space f b` | Pick an open buffer |
| `Space f r` | Pick a recently opened file |
| `Space f s` / `Space f S` | Document / workspace symbols from the language server |
| `Space f t` | Search TODO comments |
| `]t` / `[t` | Next / previous TODO comment |
| `Ctrl+B` | Open or close the file explorer |

Inside the explorer, Enter opens an item, `v` or `Ctrl+V` opens a vertical split,
and `s` or `Ctrl+S` opens a horizontal split. `Ctrl+B` closes the explorer.
`Ctrl+S` therefore has two uses: it opens a split in the explorer and saves a file
in the editor. Opening files keeps the explorer available and avoids replacing
terminal, dashboard, and diagnostic windows. Rename and move actions notify
the language server through Snacks so it can update file references.

The explorer follows the active file and shows dotfiles and Git-ignored files.
File pickers search the current working directory. Launch Neovim from your
project folder or use `:cd` to change it. Text search on Windows requires
ripgrep; see the [fzf-lua Windows notes](https://github.com/ibhagwan/fzf-lua/blob/main/README-Win.md).
File and text search normally respect each project's ignore files. To omit a
generated folder in one project, add it to that project's `.gitignore` or
`.ignore` (for example `node_modules/`, `dist/`, or `.terraform/`). Check
whether the project intentionally tracks that folder first. The explorer can
still show Git-ignored files.

Large files and files with very long lines use Snacks' big-file mode, which
reduces editor features such as completion and automatic folds. Git signs are
also disabled for those buffers. Normal files retain the usual features.

## Language support and formatting

Mason installs tools in Neovim's data directory. The supported languages and
their tools are listed below:

| Language or feature | Tools | Requirements outside Neovim |
| --- | --- | --- |
| Python | BasedPyright, Ruff, debugpy | Python; Node.js/npm for BasedPyright |
| PowerShell | PowerShell Editor Services | PowerShell, preferably version 7 |
| Java | jdtls | JDK 21+ for the server, Python 3.9+ for its launcher |
| Lua | Lua language server, StyLua | Mason-managed binaries |
| JSON | jsonls, Prettier | Node.js/npm |
| YAML | yamlls, Prettier | Node.js/npm |
| YAML / Azure Pipelines | yamlls, azure_pipelines_ls | Node.js/npm |
| Bash / shell scripts | bashls, shfmt | Node.js/npm for the server; Bash for running scripts |
| Terraform / HCL | terraformls, terraform_fmt | Terraform CLI for formatting and validation |
| Azure Bicep / parameters | bicep-ls | .NET SDK and separately installed Bicep language server |
| CSV / TSV | csvview.nvim and syntax parsers | No external server required |
| Syntax highlighting | Tree-sitter parsers | Tree-sitter CLI, curl, tar, C compiler |

See [nvim-jdtls](https://github.com/mfussenegger/nvim-jdtls#configuration) for
Java's server requirements. Your project can target a different Java version.
Maven and Gradle projects have more complete support than standalone Java files.

Run `:checkhealth coding` for a profile-specific report of paths, dependencies,
and installation settings. To manage language tools and Tree-sitter parsers
manually, set `$env:NVIM_CODE_AUTO_INSTALL = '0'` before starting the coding
profile. Install them with `:Mason` and `:TSInstall` as needed. This setting does
not disable plugin installation; remove the variable to restore automatic tool
and parser installation.

Open `:Mason` to check installation progress. You can also install the configured
tools manually:

```vim
:MasonInstall basedpyright ruff powershell-editor-services jdtls lua-language-server debugpy stylua prettier tree-sitter-cli
:MasonInstall bash-language-server json-lsp yaml-language-server terraform-ls azure-pipelines-language-server shfmt
```

Restart Neovim after installing language servers. PowerShell Editor Services
needs both a PowerShell executable and Mason's service script. Java shows a
notification if jdtls is missing.

| Keys | Language-server action |
| --- | --- |
| `gd` / `gD` | Definition / declaration |
| `gi` / `gr` | Implementation / references |
| `K` | Hover documentation |
| `F2` | Rename a symbol |
| `Space c a` | Code actions in normal or visual mode |
| `Space c d` | Diagnostics for the current line |
| `]d` / `[d` | Next / previous diagnostic |
| `Space x x` | Toggle project diagnostics |
| `Space x X` | Toggle current-buffer diagnostics |
| `Space x s` | Toggle the symbol panel |

These shortcuts are available when a language server is attached to the file.
Use `:checkhealth vim.lsp` to check servers and `:messages` to view startup errors.

Formatting is **manual**: press `Space c f`. Python uses Ruff, Lua uses StyLua,
JSON/YAML use Prettier, Bash uses shfmt, and Terraform uses `terraform fmt`.
JSON completion and diagnostics use `jsonls`; schema-aware suggestions depend on
an associated JSON schema, such as a document's `$schema`. Terraform `.tf` and
`.tfvars` completion uses `terraform-ls`; provider-specific suggestions depend on
the project's available provider schemas. Use `Ctrl+Space` to request completion.
Other languages use the attached language server's formatter when available.
Files are not formatted automatically on save. Use `:ConformInfo` to check
which formatter is available for the current file.

Java-specific shortcuts are `Space j o` to organize imports, `Space j v` to extract
a variable, and `Space j c` to extract a constant. Each Java project has a separate
workspace cache, even when two project folders have the same name. The first
time a new cache is used, jdtls may need to index the project.

## Python debugging

Open a Python file and ensure debugpy has finished installing in Mason. The
adapter uses Mason's debugpy interpreter. For the application interpreter,
activate the project's virtual environment before launching Neovim, or set
`require("dap-python").resolve_python` in your local configuration if needed.

| Keys | Action |
| --- | --- |
| `F9` | Toggle a breakpoint |
| `F5` | Start / continue debugging |
| `F10` | Step over |
| `F11` / `Shift+F11` | Step into / step out |
| `Space d r` | Open the debug REPL |
| `Space d t` | Terminate the session |

The debugger UI loads with the debugger, opens on launch or attach, and closes
when the session ends. Select a Python launch configuration if prompted. This
setup supports Python debugging. Java debugging requires an additional adapter
and configuration.

## Git and project terminals

Additional review commands are `:CodeDiff` for side-by-side changes,
`:CodeDiff history %` for file history, and `:MiniDiffOverlay` for inline changes.
`:InclineToggle` toggles split filename labels; `:Oil` opens an editable directory
buffer alongside the existing Neo-tree sidebar. `:AICopyPath` copies the relative
filename and cursor line. `:AICopyContext` copies the current line with its location
and a code fence; select lines and run `:'<,'>AICopyContext` to copy a range.
Web and Markdown formatters try prettierd, then prettier. Astro additionally needs
prettier-plugin-astro in the project. Formatting remains manual with `Space c f`.
See the [upgrade notes](nvim-code/UPGRADE_NOTES.md).

| Keys | Action |
| --- | --- |
| `Space g g` | Open Neogit status |
| `Space g c` | Open the commit interface |
| `Space g p` / `Space g P` | Push / pull |
| `Space g l` | View the Git log |
| `Space g d` | Open a diff view |
| `Space g H` | View history for the current file |
| `]h` / `[h` | Next / previous changed hunk |
| `Space g h` | Preview a hunk |
| `Space g s` / `Space g r` | Stage / reset the current hunk |
| `Space g b` | Show blame for the current line |
| `Space t t` | Toggle a terminal rooted at the current project |
| `Esc`, `Esc` | Leave terminal input mode |

Hunk reset discards that hunk's changes. Push and pull use your existing Git
credentials and remote configuration. This Neovim configuration does not set
a Git author name or email.

The terminal opens at the project root, identified using Git, Python project
files, Java build files, PowerShell analyzer settings, or Obsidian vault markers.
If no root is found, it uses the current working directory.

`Space a c` starts Codex, and `Space a C` starts Claude Code. Install the CLIs,
sign in, and make sure their commands are available in `PATH` before using
these shortcuts.

You can also open a bottom terminal panel with `:TerminalPanel`, or a floating
terminal with `:TerminalFloat` / `Space t f`. `:TerminalNew` / `Space t N` starts
another terminal session. These terminals open at the current project root.

Additional Git tools use Snacks pickers and floating windows:

| Keys | Command | Action |
| --- | --- | --- |
| `Space g G` | `:LazyGitFloat` | Open LazyGit; requires the `lazygit` executable |
| `Space g B` | `:GitBrowse` | Open the current file on the remote Git host |
| `Space g L` | `:GitLogPicker` | Browse commits |
| `Space g F` | `:GitBranches` | Browse branches |
| `Space g S` | `:GitStatusPicker` | Browse changed files |
| `Space g R` | `:GitRebaseStatus` | Show Git status and a recent commit graph |
| `Space u .` | `:FloatScratch` | Open scratch notes |

`:GitDiffPicker` shows diff hunks, `:GitLogLine` shows the current line's history,
and `:GitBlame` shows line blame. `GitRebaseStatus` displays information;
use Neogit, LazyGit, or Git commands to perform a rebase. Scratch notes are
stored locally.

## Creating and saving files

Press `Space f n`, run `:NewFile`, or choose **New file** on the dashboard.
Enter a filename or path relative to the current project, then detect the type
from its extension or search for a language. Choosing a language adds its usual
extension when the name has none. The file is created on the first save.

`Ctrl+S` saves a named file. For an unnamed buffer it asks for a path and a
filetype; canceling leaves the buffer open. Closing a modified unnamed buffer
offers save, discard, or cancel. Existing files are not silently overwritten;
missing parent directories must be created before saving.

## Project workspaces

Press `Space p w` or run `:Workspace` to pick a recent project. Choose
**Open a folder...** to add a project, or run `:WorkspaceOpen` followed by
its folder path. Each workspace tab uses the project folder as its working
directory. Existing project tabs stay open, including unsaved edits and
running terminals.

When switching projects or quitting normally, Neovim saves file tabs,
split positions, the active file and cursor positions, and other listed
files for the project. Use `:WorkspaceSave` to save the layout on demand.
When the project has no open tabs, the picker rebuilds its saved layout.
The snapshot contains file paths and layout data in the coding profile's
local state directory. Unsaved text, terminal sessions, and plugin windows
stay in the live editor.

## AI session workspaces

Press `Space a s` or run `:AISessions` to see open Codex and Claude panels and
grid sessions across projects. Each row shows the project folder, session name,
status, and available token usage. Choose **Focus** to show the session,
**Rename** to change its display name, or **Close** to end its process after
confirmation. Display names last for the current Neovim session.

For a single bottom panel, use `:CodexPrompt` or `:ClaudePrompt` (interactive
aliases `:Codex_Prompt` and `:Claude_Prompt`). These start the real CLI in the
current project. Press `Esc` twice to leave terminal input, then use `:AIHide`
to hide the panel while its process continues. Run the prompt command again to
reopen it; use `:AIStop` from the panel to stop the process. Closing Neovim
also ends its terminal processes.

With Node.js on PATH, per-session hooks reopen a hidden panel after a response;
Claude can also reopen for a permission request. If you switch tabs, a
notification is shown instead of changing tabs. Codex's panel uses a temporary
per-process notification override, so the global Codex `notify` command does
not run for that panel. Other sessions retain their existing settings. The
status line shows panel state and token usage. Codex **Session total** is
cumulative for the session and updates after each response. Claude **Input
context** shows the latest input token count for the context window, including
cached input. `—` means usage is
unavailable; for example, Codex may not have a readable transcript. The Claude
panel temporarily uses its own CLI status line for the counter, overriding any
custom Claude status line in that panel. CLI permissions and approval settings
are unchanged.

Install the external [Codex CLI](https://learn.chatgpt.com/docs/codex/cli) and/or
[Claude Code](https://code.claude.com/docs/en/setup), sign in using their own
instructions. Check `codex --version` and `claude --version` in the terminal
you use to start Neovim. `Space a c` and `Space a C` open the Codex and Claude panels.
The commands below create a dedicated **Neovim tab page** with one or more sessions:

| Command | Action |
| --- | --- |
| `:Codex` / `:Claude` | Open one CLI session |
| `:Codex 8` / `:Claude 8` | Open eight independent sessions |
| `:Codex1` through `:Codex8` | Open the specified number of Codex sessions |
| `:Claude1` through `:Claude8` | Open the specified number of Claude sessions |
| `:CodexEnd` / `:ClaudeEnd` | Close all Codex / Claude workspace tabs |

Counts must be whole numbers from 1 to 8. `:Codex_8`, `:Claude_8`,
`:Codex_End`, and `:Claude_End` are interactive command-line abbreviations.
For Codex grids, the status line shows the focused session number and its
cumulative token total after a response. It shows `—` when the count is not
available. Each grid session uses its own Codex notification override, so the
global Codex `notify` command does not run for those sessions. Node.js is
required for this indicator. The indicator is hidden in narrow windows.
Use the forms without underscores in scripts and mappings.

Your code stays in its original tab. In the AI tab, Bufferline hides the file
tabs so you can focus on the sessions. One session fills the tab, two are stacked
vertically, and three to eight are arranged in two columns. Each session starts
at the current project root. Enlarge the terminal when using many sessions.

Use `gt` and `gT` to switch Neovim tabs. In normal mode, `Ctrl+H` / `Ctrl+J` / `Ctrl+K` / `Ctrl+L` moves
between splits, and `i` enters terminal input mode. Press Esc twice to return
to normal mode.

`:CodexEnd` closes all Codex workspace tabs; `:ClaudeEnd` closes all Claude
workspace tabs. Both return to the original coding tab if it is still open.
Closing a session ends its process. Sign-in, permissions, and account usage
are managed by the CLIs.

To focus or enlarge a session that is already running, use:

| Command | Action |
| --- | --- |
| `:CT1` through `:CT8` | Focus a Codex session |
| `:CCT1` through `:CCT8` | Focus a Claude session |
| `:MC1` through `:MC8` | Enlarge a Codex session |
| `:MCC1` through `:MCC8` | Enlarge a Claude session |
| `:UC` | Close the enlarged view and return to the grid |

The enlarged view uses the same terminal buffer, so restoring the grid keeps
the process running and preserves the split layout. These commands do not start
new sessions. Lowercase aliases such as `:ct2`, `:mc2`, and `:uc` work when typed
interactively; use uppercase command names in scripts. Press `i` to enter
terminal input mode after switching sessions.

`:CodexVoice` and `:ClaudeVoice` each open a separate single-session tab and
show voice or dictation instructions. `:VoiceHelp` shows those instructions
without starting a session. In a supported Codex CLI, enter terminal input mode
and use `F8` or `/voice settings`; see the
[official OpenAI documentation](https://learn.chatgpt.com/docs/changelog).
For Windows dictation in the Claude terminal, enter input mode and press `Win+H`.

If an AI workspace is the only remaining Neovim tab, open another tab with
`:tabnew` before using `:CodexEnd` or `:ClaudeEnd`. A failed close keeps the
workspace available so you can retry.

## Azure and cloud tools

Follow the [Windows cloud setup guide](nvim-code/SETUP-CLOUD-TOOLS.md) for optional
Azure CLI, PowerShell Az, Terraform CLI, and Bicep language-server installation.
Mason manages the configured Bash, YAML, Terraform, and Azure Pipelines servers.

| Keys | Command | Action |
| --- | --- | --- |
| `Space z t` | `:AzureTerminal` | Open a project terminal |
| `Space z l` | `:AzureLogin` | Run `az login` |
| `Space z a` | `:AzureAccount` | Show the active Azure account |
| `Space z g` | `:AzureGroups` | List resource groups |
| `Space z r` | `:AzureResources` | List resources |
| `Space z p` | `:AzurePowerShell` | Open PowerShell 7 and import Az when installed |

The account and resource commands use your current Azure sign-in.
`:AzurePowerShell` shows an installation command if Az is missing. Use
`Connect-AzAccount` inside that terminal to sign in to Azure PowerShell.

Bicep uses regular LSP shortcuts for diagnostics, completion, hover, definitions,
references, rename, and code actions. Restart Neovim after installing `bicep-ls`.
`.bicepparam` uses the Bicep parameter filetype. Bicep CLI (`bicep` or `az bicep`)
and the language server (`bicep-ls`) are separate tools.

Azure Pipelines LSP requires a workspace containing `azure-pipelines.yml` or
`azure-pipelines.yaml`. Microsoft schema patterns also cover templates in
`Azure-Pipelines/` and `Pipelines/`. General YAML uses yamlls. Terraform `.tf`
and `.tfvars` use terraform-ls; formatting requires the Terraform CLI. Bash
support applies to shell files detected as `sh` or `bash`.

Project detection also recognizes `bicepconfig.json`, pipeline files, `.terraform`,
and `main.tf`. Azure Functions debugging is an optional addition and requires
a .NET debug adapter and the relevant tools.

## CSV and TSV tables

Opening `.csv` or `.tsv` enables csvview.nvim's aligned table view with borders
and an automatically detected sticky header. CSV uses commas and TSV uses tabs.
Lines starting with `#` or `//` are treated as comments.

`Space c v` / `:CsvViewToggle` toggles the display. `:CsvViewEnable`,
`:CsvViewDisable`, and `:CsvViewInfo` enable, disable, or inspect it. For example:

```vim
:CsvViewEnable delimiter=; header_lnum=1
```

You can edit the file normally while the table view is active. Tab and `Shift+Tab`
keep their usual behavior.

## Image and PDF previews

Open a supported file in the explorer, use `:edit`, or run
`:ImagePreview path/to/image.jpg`. With no argument, `:ImagePreview` uses the
current file. Use filename completion for paths with spaces; the command accepts
the whole path without shell quotes.

Each preview opens in a separate **WezTerm tab** named after the file. Previous
previews stay open. Neovim returns to your previous code buffer instead of
displaying the image or PDF as binary text.

| Format | Viewer |
| --- | --- |
| PNG, JPG/JPEG, GIF | Direct `wezterm imgcat` |
| WebP, AVIF, SVG, BMP, TIF/TIFF | ImageMagick converts to a temporary PNG |
| PDF | ImageMagick converts page 1 to a temporary PNG |

Neovim must run inside WezTerm, with `wezterm.exe` in `PATH` and `WEZTERM_PANE`
inherited from the terminal. Extra formats need
[ImageMagick](https://imagemagick.org/script/download.php#windows).
PDF reading may need Ghostscript and a local ImageMagick policy that permits
PDF conversion. Conversion failures appear in notifications.

`:ImagePreviewClose` closes the latest preview; `:ImagePreviewCloseAll` closes
all previews created by this Neovim process. The WezTerm tab close button or
`Ctrl+Shift+W` can close one directly. Neovim closes its preview panes and deletes
temporary files on exit. The viewer runs through Windows Command Prompt
(`cmd.exe`).

## Markdown and Obsidian

Markdown rendering loads when a Markdown file opens. `Space m r` toggles the
rendering. Code blocks and headings retain transparent backgrounds so the
WezTerm wallpaper can remain visible.

Obsidian is optional and loads through an `:Obsidian` command or its shortcuts.
The vault path is selected in this order:

1. `vim.g.nvim_obsidian_vault`, set before the plugin loads.
2. The `OBSIDIAN_VAULT` environment variable.
3. `~/Documents/Obsidian`, expanded for the current user.

Point it at an existing vault in a PowerShell session before starting Neovim:

```powershell
$env:OBSIDIAN_VAULT = Join-Path $HOME 'Documents\Obsidian'
nvim
```

For a persistent local setting, use Windows' user environment variables or:

```powershell
[Environment]::SetEnvironmentVariable('OBSIDIAN_VAULT', (Join-Path $HOME 'Documents\Obsidian'), 'User')
```

Restart WezTerm after changing persistent environment variables. They are local
machine settings and do not need to be added to the shared Lua files.

| Keys | Action |
| --- | --- |
| `Space o q` | Quick-switch notes |
| `Space o s` | Search the vault |
| `Space o n` | Create a note |
| `Space o t` | Open today's daily note |
| `Space o b` | Show backlinks |
| `Space o c` | Check the vault and plugin setup |

Run `:Obsidian` once to load its integration, then open a note in the configured
vault. Note and tag completion uses the plugin's built-in language server with
Blink. Markdown rendering also works for files outside the vault.

`Space m p` toggles a browser preview for Markdown and Mermaid diagrams.
Use `:MarkdownPreview`, `:MarkdownPreviewStop`, or `:MarkdownPreviewToggle`.
The `markdown-preview.nvim` build downloads its preview application during
plugin installation; allow that build to finish. If the command fails, inspect
`:Lazy` and `:messages`, rebuild the plugin, and check that a browser is available.
`Space m r` continues to toggle the separate in-editor Markdown renderer.

## Japanese writing profile

The optional `nvim-jp/` profile is a separate Japanese writing and study
workspace. Install it and the PowerShell launcher using the
[profile guide](NeovimProfiles/README.md). Interactive `nvim` with no arguments
shows a workspace menu; `nvim-code` and `nvim-jp` choose directly. File arguments,
headless commands, redirected input/output, and CI skip the menu and use coding.
Scripts can call `nvim-code` to select the coding profile without prompting.
Direct `nvim.exe` calls honor `NVIM_APPNAME`; without it they use the default `nvim` profile.

In the Japanese profile, run `:JPSetup` to confirm an existing Obsidian vault,
then `:JPToday`, `:JPWriting`, or `:JPVocabAdd`. It includes vocabulary search and
quizzes, Kana charts, 80 first-grade Kanji, exercises, writing progress, and
optional reviewed Anki cards. `:JPHelp` lists the `Space j` shortcuts.
`:JPMarkdownToggle` / `Space j R` toggles in-editor Markdown decoration.

Plugins, parser installations, undo history, and study logs are isolated by
`NVIM_APPNAME=nvim-jp`. Personal vault/Anki settings live in Git-ignored
`jp-settings.json`. Plugin caches are created locally.
Restart the profile after configuring the vault. Both profiles use Neovim 0.12+.
See [Japanese help](nvim-jp/JP-HELP.md).

Press **S** on the Japanese dashboard or run `:JapaneseStudyQueue` to review
due cards and earlier mistakes in a short session and then resume your lesson.

Use `:JapaneseStudyBackup` to export study progress and flashcards, and
`:JapaneseStudyRestore` to preview and apply a backup.

## WezTerm and wallpapers

### Classic terminal appearance

The companion WezTerm configuration includes an optional classic preset with a
dark background and the `PxPlus IBM VGA8` font. Install that font separately
from [The Ultimate Oldschool PC Font Pack](https://int10h.org/oldschool-pc-fonts/)
and restart WezTerm. If it is unavailable, the preset falls back to Consolas;
WezTerm can use additional fallback fonts for Japanese and symbols.

After installing the companion WezTerm configuration, set the Windows user
environment variable in PowerShell, close all WezTerm windows, and reopen it:

```powershell
[Environment]::SetEnvironmentVariable('WEZTERM_APPEARANCE', 'classic', 'User')
```

The preset hides the Neovim wallpaper and uses Neovim's built-in `vim` color
scheme in the coding profile. The environment variable affects coding-profile
Neovim sessions started by other terminals as well. To return to the normal
appearance, run the command
below, then close and reopen WezTerm:

```powershell
[Environment]::SetEnvironmentVariable('WEZTERM_APPEARANCE', $null, 'User')
```

Sources for the included wallpapers are listed in
[image credits](nvim-code/backgrounds/CREDITS.md).

Install the companion configuration at `$HOME\.wezterm.lua`. WezTerm uses
Tokyo Night colors and displays a darkened wallpaper while Neovim is active.
It restores the normal terminal appearance when Neovim exits or the selected
image is missing. The terminal window stays opaque.

| Keys or command | Action |
| --- | --- |
| `Space u b` / `:BackgroundPick` | Choose an image |
| `Space u B` / `:BackgroundFolder` | Open the image folder in Windows Explorer |
| `Ctrl+Tab` / `Ctrl+Shift+Tab` | Cycle Neovim buffers while active, terminal tabs otherwise |
| `Alt+Enter` | Toggle WezTerm fullscreen |
| `Ctrl+Shift+L` | Open the WezTerm debug overlay |

`Space u b` opens the Wallpaper Manager. Random startup rotation is the default;
choose Manual in Settings to keep an image. The
[wallpaper guide](nvim-code/backgrounds/README.md#choose-a-wallpaper) covers folder
browsing, favorites, startup modes, supported formats, and custom image folders.
WezTerm checks the selection about once a second. Both applications must use
the same `NVIM_BACKGROUND_DIR`; environment overrides `XDG_CONFIG_HOME` and
`NVIM_APPNAME` also affect the default image folder.

## Customization and privacy

Neovim resolves configuration, data, and cache paths using `stdpath()`. View
the actual locations inside the editor:

```vim
:lua print(vim.fn.stdpath("config"))
:lua print(vim.fn.stdpath("data"))
:lua print(vim.fn.stdpath("cache"))
```

Use `vim.fn.expand("~/...")`, `vim.fs.joinpath()`, and environment variables
for new local paths. PowerShell discovery uses `PATH`, `ProgramFiles`, and
`SystemRoot`; no fixed drive or username is required.

The main settings are in `nvim-code/lua/config/options.lua`, editor shortcuts in
`nvim-code/lua/config/keymaps.lua`, and plugin settings under `nvim-code/lua/plugins/`.
WezTerm's appearance, wallpaper brightness, and terminal shortcuts are set in
`WezTerminal-Config/.wezterm.lua`. Choose a locally installed Nerd Font in
WezTerm to display all icons.

Choosing a wallpaper creates a local selection file containing a relative image
path. Git ignores selections, logs, sessions, editor temporary files, and local
validation backups. It also ignores `.env` files, `.terraform/`, Terraform state
and plan files, and crash logs. Keep private vault paths and credentials in
local settings.

Ignore rules apply to untracked files. They do not remove files that Git already
tracks, and they do not filter a ZIP you create manually. Review the files you
share, especially archives and backups that may contain old private paths.

Filenames, project names, recent files, and buffer paths are visible in the
editor. Keep this in mind when sharing screenshots or your screen.

Git controls the author name and email attached to commits. To review the
identities in the repository's history, run:

```powershell
git log --all --format='%h %an <%ae>'
```

If you prefer a public alias and a GitHub noreply address for future commits,
set them for this repository. Replace both placeholders with your own values:

```powershell
git config user.name 'YOUR_PUBLIC_ALIAS'
git config user.email 'YOUR_GITHUB_NOREPLY_EMAIL'
```

Copy your actual noreply address from GitHub's email settings; see
[GitHub's commit email instructions](https://docs.github.com/en/account-and-profile/setting-up-and-managing-your-personal-account-on-github/managing-email-preferences/setting-your-commit-email-address).
Changing these settings affects future commits. Existing commits keep their
original author and committer details unless the history is rewritten.

## Plugin management

Use `:Lazy` to inspect plugin status. `:Lazy restore` returns installed plugins
to the versions recorded in `lazy-lock.json`. `:Lazy update` installs newer
versions and can change the lockfile. Keep the lockfile when sharing the config.
Plugins without a lockfile entry are installed when first needed.

Use `:Mason` to inspect language tools, `:MasonUpdate` to refresh its registry,
and `:MasonInstall` to install packages. Mason's tool-installer also requests the
configured formatters, debugpy, and Tree-sitter CLI automatically.

With the compiler available, parsers can be installed explicitly:

```vim
:TSInstall bash bicep csv hcl java json lua markdown markdown_inline powershell python query regex terraform toml tsv vim vimdoc yaml
:TSUpdate
```

`TSInstall` adds the requested parsers; `TSUpdate` updates installed parsers
after a plugin update. Reopen the file if highlighting has not attached yet.

## Troubleshooting

| Symptom | What to check |
| --- | --- |
| Config appears unchanged | Print `stdpath("config")`; check for a nested `nvim-code/nvim-code` folder and environment overrides. |
| Plugin installation fails | Check Git, network access, `:Lazy`, and `:messages`. |
| File picker or grep fails | Verify `fzf --version` and `rg --version` in the terminal used to launch Neovim. |
| Icons appear as boxes | Configure a Nerd Font in WezTerm. |
| No syntax highlighting | Run `:checkhealth nvim-treesitter`, verify CLI/compiler availability, then `:TSInstall` and reopen the file. |
| No Python diagnostics | Inspect BasedPyright/Ruff in `:Mason`; restart after installation and activate the project environment. |
| PowerShell LSP is disabled | Install PowerShell Editor Services, check `pwsh`/`powershell.exe`, then restart Neovim. |
| Java server does not start | Check JDK and Python versions, jdtls in `:Mason`, and `:JdtShowLogs` after the plugin loads. |
| Format shortcut has no effect | Inspect `:ConformInfo`; install the provider and check `PATH`. |
| Debugging fails | Check debugpy in `:Mason`, the application interpreter, and messages in the debug REPL. |
| Obsidian reports no workspace | Set `OBSIDIAN_VAULT` to an existing vault and restart Neovim. |
| Wallpaper is missing | Check `$HOME\.wezterm.lua`, the background folder, the selection filename, and `NVIM_BACKGROUND_DIR` in both processes. |
| `Ctrl+Tab` changes terminal tabs | Restart Neovim inside WezTerm; try `Space b n/p` and verify the companion config is loaded. |
| Graphics rendering fails | Try `config.front_end = "OpenGL"` in your local WezTerm config. |
| AI sessions fail | Check the CLI in PATH, use a whole count from 1 to 8, and enlarge the terminal for many splits. |
| AI focus or zoom command has no session | Open a workspace first, then choose a session number that exists. Use `:UC` to restore the grid. |
| LazyGit does not open | Check `lazygit --version` in the terminal used to launch Neovim. |
| AI underscore alias fails in a script | Use `Codex8`, `Claude8`, `CodexEnd`, or `ClaudeEnd`; underscore forms are interactive abbreviations. |
| Bicep LSP is absent | Verify `bicep-ls` in PATH and restart; installing Bicep CLI alone is insufficient. |
| Terraform formatting fails | Check `terraform version`; Mason installs the language server separately. |
| Azure shortcuts fail | Check `az version`, authentication/account, and PowerShell 7/Az for `AzurePowerShell`. |
| Image preview fails | Run Neovim inside WezTerm, check `wezterm` in PATH, and inspect `:messages`. |
| Image or PDF conversion fails | Check `magick -version`; PDF may also need Ghostscript and policy support. |

If an external program is missing, Neovim shows a notification. Use `:messages`
or `Space u n` to review notifications you missed.

## Validate the configuration

Run these from the repository folder in PowerShell. They do not install plugins
or change your active Neovim configuration:

```powershell
nvim --headless -u NONE -i NONE -n -l tools/verify-config.lua
nvim --headless -u NONE -i NONE -n -l tools/verify-coding.lua
nvim --headless -u NONE -i NONE -n -l tools/verify-workspaces.lua
nvim --headless -u NONE -i NONE -n -l tools/verify-ai-panel.lua
nvim --headless -u NONE -i NONE -n -l tools/verify-ai-controls.lua
nvim --headless -u NONE -i NONE -n -l tools/verify-japanese.lua
nvim --headless -u NONE -i NONE -n -l tools/verify-japanese-content.lua
nvim --headless -u NONE -i NONE -n -l tools/verify-japanese-queue.lua
nvim --headless -u NONE -i NONE -n -l tools/verify-japanese-backup.lua
nvim --headless -u NONE -i NONE -n -l tools/verify-focus.lua
powershell -NoProfile -ExecutionPolicy Bypass -File tools/verify-profiles.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tools/verify-setup.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tools/verify-isolation.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tools/verify-startup.ps1
nvim --headless -u NONE -i NONE -n -l tools/verify-docs.lua
python tools/verify-wallpapers.py
wezterm --config-file '.\WezTerminal-Config\.wezterm.lua' show-keys
```

The first command checks Lua syntax, documentation links, and shortcuts. It also
tests path handling with sample Windows profiles, wallpaper selection,
debugger loading, Obsidian settings, parser installation retries, Java caches,
cloud tools, AI sessions, and preview commands.

The startup smoke test uses a plugin-manager double and isolated temporary
directories; it checks both profiles load, not the actual plugins. Other checks
also simulate plugin behavior. Test interactive features in your normal Neovim
session as well. The last command loads the WezTerm configuration and
prints its keybindings.

To smoke-test coding startup with a locally installed plugin cache, pass its
`lazy` directory to `tools/verify-startup.ps1 -PluginSource <path>`. The script
copies that cache to a temporary directory, disables automatic installation, and
does not modify the original cache. This only exercises startup and does not
verify every plugin, language server, or interactive feature.

The additional commands verify Japanese note creation and preservation in an isolated test vault, plus PowerShell argument forwarding, profile isolation, environment restoration, and CI launches. They do not activate the launcher in your current shell.

The setup check exercises preview, installation, upgrade, and rollback in
temporary profile directories. The wallpaper check verifies the file format
and basic integrity of bundled PNG and JPEG assets.

For documentation changes, `tools/verify-docs.lua` checks local links, translated
heading and table coverage, exact shortcut/command labels, shared code examples,
and screenshot actions. Update English and its translations together. Keep the
wallpaper walkthrough in `nvim-code/backgrounds/README*.md`; other guides should link
to it. English-only profile links must say so in translated pages. These checks
do not assess translation quality or fetch external URLs.
