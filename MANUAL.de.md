# Windows-Benutzerhandbuch

**Sprachen:** [English](MANUAL.md) | [Français](MANUAL.fr.md) | Deutsch | [日本語](MANUAL.ja.md)

**Diese Neovim- und WezTerm-Konfiguration ist für Windows bestimmt.** Das Handbuch behandelt Installation, alltägliche Tastenkürzel, optionale Werkzeuge und Anpassungen. Die Beispiele verwenden PowerShell und ermitteln Pfade für den aktuellen Benutzer.

## Inhalt

- [Installation und erster Start](#installation-und-erster-start)
- [Aktualisieren und Wiederherstellen](#aktualisieren-und-wiederherstellen)
- [Dashboard und Benachrichtigungen](#dashboard-und-benachrichtigungen)
- [Bearbeiten und Tastenkürzel](#bearbeiten-und-tastenkürzel)
- [Dateisuche und Explorer](#dateisuche-und-explorer)
- [Sprachunterstützung und Formatierung](#sprachunterstützung-und-formatierung)
- [Python-Debugging](#python-debugging)
- [Git und Projektterminals](#git-und-projektterminals)
- [Projektarbeitsbereiche](#projektarbeitsbereiche)
- [Arbeitsbereiche für KI-Sitzungen](#arbeitsbereiche-für-ki-sitzungen)
- [Azure und Cloud-Werkzeuge](#azure-und-cloud-werkzeuge)
- [CSV- und TSV-Tabellen](#csv--und-tsv-tabellen)
- [Bild- und PDF-Vorschauen](#bild--und-pdf-vorschauen)
- [Markdown und Obsidian](#markdown-und-obsidian)
- [Japanisches Schreibprofil](#japanisches-schreibprofil)
- [WezTerm und Hintergrundbilder](#wezterm-und-hintergrundbilder)
- [Anpassungen und Datenschutz](#anpassungen-und-datenschutz)
- [Pluginverwaltung](#pluginverwaltung)
- [Fehlerbehebung](#fehlerbehebung)
- [Konfiguration prüfen](#konfiguration-prüfen)

## Installation und erster Start

Folge den [Installationsschritten im README](README.de.md#installation-unter-windows). Der Kopierbefehl legt Dateien direkt im Neovim-Konfigurationsverzeichnis ab. Prüfe, dass darin kein zusätzlicher `nvim`-Ordner entstanden ist. Der erste Start benötigt Internet, um Plugins und Sprachwerkzeuge herunterzuladen.

Öffne nach der Installation von Befehlszeilenwerkzeugen ein neues PowerShell-Fenster, damit der aktualisierte `PATH` übernommen wird. Prüfe die grundlegenden Werkzeuge:

```powershell
nvim --version
git --version
fzf --version
rg --version
wezterm --version
```

Die festgelegte Tree-sitter-Version [benötigt](https://github.com/nvim-treesitter/nvim-treesitter/blob/a2f694478be07f89c2d03cc17858a8745a400c4b/README.md) Neovim 0.12 oder neuer, Tree-sitter CLI 0.26.1 oder neuer, `curl`, `tar` und einen C-Compiler. Mason installiert die CLI automatisch; installiere den Compiler separat. Starte WezTerm bei Verwendung von MSVC aus Developer PowerShell, damit Neovim den Compiler und dessen Umgebung findet.

Die Sprachserverinstallation beginnt beim Öffnen einer Quelldatei. Formatierer und debugpy werden kurz nach dem Start installiert. Lass die erste Sitzung offen, bis `:Lazy` und `:Mason` den Abschluss anzeigen, und starte Neovim neu. Nach Abschluss der Mason-Installationen versucht Neovim die Parserinstallation erneut.

Prüfe die Einrichtung mit diesen Befehlen:

```vim
:checkhealth
:Mason
:ConformInfo
:messages
```

## Aktualisieren und Wiederherstellen

Mit dem [PowerShell-Installationsskript (Englisch)](NeovimProfiles/README.md#install-or-update-a-profile) kannst du eine Profilaktualisierung oder Wiederherstellung vorab prüfen und ausführen. Die folgenden manuellen Schritte decken auch den Wechsel vom bisherigen Standardprofil und die Wiederherstellung von WezTerm ab.

### Vom bisherigen Standardprofil wechseln

Das Coding-Profil verwendet jetzt `NVIM_APPNAME=nvim-code` mit eigenen Konfigurations-, Daten-, Status- und Cacheverzeichnissen. Schließe Neovim und behalte das bisherige `nvim`-Profil als Sicherung. Installiere das neue Profil nach der README; ein vorhandenes `nvim-code` wird dabei gesichert. Übernimm persönliche Lua-Einstellungen, Bilder und Hintergrundauswahl gezielt. Installiere Plugins und Werkzeuge neu, statt alte Caches zu kopieren. Prüfe Sitzungen und persönliche Daten, bevor du alte Dateien entfernst. `nvim-jp` bleibt unverändert. Ohne gesetztes `NVIM_APPNAME` startet `nvim.exe` weiterhin das alte Standardprofil. XDG-Variablen können die Verzeichnisse ändern.

### Eine installierte Konfiguration aktualisieren

1. Speichere deine Arbeit und schließe alle Neovim-Prozesse mit dieser
   Konfiguration. Committe oder stash deine Änderungen im Repository und führe
   `git pull --ff-only` aus. Prüfe geänderte Voraussetzungen.
2. Wiederhole den Neovim-Installationsblock aus dem README. Er verschiebt die
   installierte Konfiguration in eine Sicherung mit Zeitstempel und gibt deren
   Pfad aus. Nutze den separaten WezTerm-Block nur, wenn du auch die
   Terminalkonfiguration ersetzen möchtest.
3. Übernimm vor dem nächsten Start mit diesem Block Hintergrundauswahl,
   Favoriten und Startmodus aus dem Standardbildordner. Gib den in Schritt 2
   ausgegebenen Sicherungspfad ein.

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

Kopiere eigene Bilder aus dem alten `backgrounds`-Ordner an dieselbe Stelle
im neuen Ordner. Ein externer `NVIM_BACKGROUND_DIR` samt Auswahl bleibt
unverändert. Vergleiche deine Lua-Anpassungen sowie WezTerm-Schrift- und
Darstellungseinstellungen mit den Sicherungen und übernimm sie gezielt.
Alle alten Lua-Dateien zurückzukopieren würde das Update ersetzen. Die
[Profilanleitung (Englisch)](NeovimProfiles/README.md#install-the-japanese-profile)
erklärt die Übernahme der separaten `jp-settings.json`.

Starte Neovim, führe `:Lazy restore` für die Versionen aus der neuen
`lazy-lock.json` aus und starte erneut. Prüfe `:checkhealth`, `:Mason` und
`:ConformInfo`. Nutze `:Lazy update` nur für beabsichtigte Pluginupdates.

### Eine Konfigurationssicherung wiederherstellen

Schließe Neovim. Wähle im folgenden PowerShell-Block die gewünschte Sicherung
mit Zeitstempel. Die aktuelle Konfiguration wird vorher separat aufbewahrt.
Das funktioniert auch, wenn die Installation nach dem Sichern gescheitert ist
und der aktive Konfigurationsordner fehlt.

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

Starte Neovim, führe `:Lazy restore` aus und starte erneut, um die Pluginversionen
dieser Sicherung zu verwenden. Plugindaten, Mason-Werkzeuge und persönliche
Vault-Dateien werden dadurch nicht zurückgesetzt. Für WezTerm: schließen,
die aktuelle `$HOME\.wezterm.lua` unter einem neuen Sicherungsnamen ablegen,
die gewünschte `.wezterm.lua.backup-*` nach `$HOME\.wezterm.lua` kopieren und
WezTerm wieder öffnen.

## Dashboard und Benachrichtigungen

Das Snacks-Dashboard erscheint beim Start ohne Datei. Mit `:Dashboard` oder `Space u D` öffnest du es erneut. Mit `x` oder `:DashboardClose` schließt du das aktive Dashboard und öffnest einen leeren Puffer.

Mit `:CTodo` erstellst du ein lokales Kanban-Board für das aktuelle Projekt. `Space t d` oder `:ToDo` öffnet es; im Dashboard zeigt `d` alle Boards. Mit `a` fügst du Aufgaben hinzu, mit Tab wählst du die Spalte, mit `h` / `l` verschiebst du Aufgaben. `Space f t` sucht weiterhin TODO-Kommentare im Code.

Enter öffnet die Checkliste einer Karte. Mit `a` fügst du einen Schritt hinzu, mit Space hakst du ihn ab oder öffnest ihn erneut, und mit `d` setzt oder löschst du sein Zieldatum (`YYYY-MM-DD`). Enter öffnet die Schrittaktionen. Auf dem Board öffnet `m` die Kartenaktionen.

| Dashboard-Taste | Aktion |
| --- | --- |
| `f` / `g` / `r` | Datei suchen / Text suchen / zuletzt verwendete Datei öffnen |
| `e` / `n` | Explorer öffnen / Datei erstellen |
| `l` / `c` | Plugins verwalten / Konfigurationsdatei suchen |
| `t` / `Shift+Q` | Terminalpanel öffnen / Neovim beenden |

`Space u n` oder `:Notifications` öffnet den Benachrichtigungsverlauf. `Space u d`, `Space u N` und `:NotifyDismiss` blenden sichtbare Benachrichtigungen aus.

## Bearbeiten und Tastenkürzel

Neovim verwendet den Normalmodus für Navigation und Befehle, den Einfügemodus zum Schreiben und den visuellen Modus für Auswahlen. Mit `i` schreibst du, mit `Esc` kehrst du zum Normalmodus zurück und mit `v` wählst du Text aus. Befehle beginnst du im Normalmodus mit `:`.

Die Leader-Taste ist **Leertaste**, der lokale Leader ist **Backslash**. Bei `Space b c` drückst du die Tasten im Normalmodus nacheinander. Großbuchstaben sind relevant. Drücke die Leertaste und warte, bis Which-Key die verfügbaren Kürzel anzeigt.

| Tasten oder Befehl | Aktion |
| --- | --- |
| `Ctrl+S` | Im Normal- oder Einfügemodus speichern |
| `Space f n` / `:NewFile` | Neue Datei mit Namen und Dateityp erstellen |
| `:w` / `:q` / `:wq` | Speichern / Fenster schließen / speichern und schließen |
| `Esc` | Suchhervorhebung im Normalmodus löschen |
| `/text`, dann `n` / `N` | Suchen, nächster / vorheriger Treffer |
| `u` / `Ctrl+R` | Rückgängig / wiederholen |
| `Ctrl+H` / `Ctrl+J` / `Ctrl+K` / `Ctrl+L` | Linke / untere / obere / rechte Teilansicht fokussieren |
| `Space s v` / `Space s h` | Vertikale / horizontale Teilansicht erstellen |
| `Space s c` | Aktuelle Teilansicht schließen |
| `Ctrl+Tab` / `Ctrl+Shift+Tab` | Nächster / vorheriger Buffer, über WezTerm weitergeleitet |
| `Space b n` / `Space b p` | Nächster / vorheriger Buffer mit Leader-Tasten |
| `Space b P` | Buffer anhand seiner angezeigten Kennzeichnung auswählen |
| `Space b c` | Aktuellen Buffer schließen |
| `Space b o` | Andere Buffer schließen; ungespeicherte bleiben erhalten |
| `Space b l` / `Space b r` | Buffer links / rechts schließen |
| `Space u u` | Baum des Änderungsverlaufs umschalten |
| `Space u z` | Zen-Modus umschalten |
| `Space u n` | Benachrichtigungsverlauf anzeigen |

Die oberen Tabs zeigen **Buffer**, meist offene Dateien. WezTerm hat eigene Terminaltabs. Speichere geänderte Dateien vor dem Schließen, um Rückfragen oder ein verweigertes Schließen zu vermeiden.

Die Vervollständigung verwendet Blinks [Super-Tab-Voreinstellung](https://cmp.saghen.dev/configuration/keymap). Tab übernimmt einen Vorschlag oder geht im Snippet weiter; `Shift+Tab` geht darin zurück. `Ctrl+Space` öffnet die Vervollständigung, `Ctrl+N/P` wählt Vorschläge aus und `Ctrl+E` schließt das Menü. Dokumentation öffnet sich nach kurzer Verzögerung automatisch. Automatische Klammerpaare und das Bearbeiten umschließender Zeichen sind ebenfalls aktiviert.

## Dateisuche und Explorer

| Tasten | Aktion |
| --- | --- |
| `Ctrl+P` / `Space f f` | Datei suchen |
| `Ctrl+Shift+F` / `Space f g` | Projekttext durchsuchen |
| `Space f b` | Offenen Buffer auswählen |
| `Space f r` | Kürzlich geöffnete Datei auswählen |
| `Space f s` / `Space f S` | Dokument- / Arbeitsbereichssymbole des Sprachservers |
| `Space f t` | TODO-Kommentare suchen |
| `]t` / `[t` | Nächster / vorheriger TODO-Kommentar |
| `Ctrl+B` | Dateiexplorer öffnen oder schließen |

Im Explorer öffnet Enter einen Eintrag, `v` oder `Ctrl+V` eine vertikale und `s` oder `Ctrl+S` eine horizontale Teilansicht. `Ctrl+B` schließt den Explorer. `Ctrl+S` hat somit zwei Funktionen: im Explorer eine Teilansicht öffnen und im Editor eine Datei speichern. Beim Öffnen bleibt der Explorer verfügbar; Terminal-, Dashboard- und Diagnosefenster werden nicht ersetzt. Umbenennen und Verschieben benachrichtigen den Sprachserver über Snacks, damit Dateiverweise aktualisiert werden können.

Der Explorer folgt der aktiven Datei und zeigt versteckte sowie von Git ignorierte Dateien. Die Dateiauswahl durchsucht das aktuelle Arbeitsverzeichnis. Starte Neovim im Projektordner oder wechsle mit `:cd`. Textsuche unter Windows benötigt ripgrep; siehe [Windows-Hinweise zu fzf-lua](https://github.com/ibhagwan/fzf-lua/blob/main/README-Win.md).

## Sprachunterstützung und Formatierung

`:checkhealth coding` prüft Profilpfade, Abhängigkeiten und Installationseinstellungen. Mit `$env:NVIM_CODE_AUTO_INSTALL = '0'` vor dem Start lassen sich Sprachwerkzeuge und Tree-sitter-Parser manuell über `:Mason` und `:TSInstall` verwalten. Die Plugin-Installation bleibt aktiviert; entferne die Variable für die automatische Installation.

Mason installiert Werkzeuge im Neovim-Datenverzeichnis. Unterstützte Sprachen und Werkzeuge:

| Sprache oder Funktion | Werkzeuge | Voraussetzungen außerhalb Neovims |
| --- | --- | --- |
| Python | BasedPyright, Ruff, debugpy | Python; Node.js/npm für BasedPyright |
| PowerShell | PowerShell Editor Services | PowerShell, vorzugsweise Version 7 |
| Java | jdtls | JDK 21+ für den Server, Python 3.9+ für dessen Starter |
| Lua | Lua-Sprachserver, StyLua | Von Mason verwaltete Binärdateien |
| JSON- / YAML-Formatierung | Prettier | Node.js/npm |
| YAML / Azure Pipelines | yamlls, azure_pipelines_ls | Node.js/npm |
| Bash / Shellskripte | bashls, shfmt | Node.js/npm für den Server; Bash zum Ausführen |
| Terraform / HCL | terraformls, terraform_fmt | Terraform CLI zum Formatieren und Prüfen |
| Azure Bicep / Parameter | bicep-ls | .NET SDK und separat installierter Bicep-Sprachserver |
| CSV / TSV | csvview.nvim und Syntaxparser | Kein externer Server nötig |
| Syntaxhervorhebung | Tree-sitter-Parser | Tree-sitter CLI, curl, tar, C-Compiler |

Die Java-Serveranforderungen stehen unter [nvim-jdtls](https://github.com/mfussenegger/nvim-jdtls#configuration). Dein Projekt kann eine andere Java-Version verwenden. Maven- und Gradle-Projekte werden umfassender unterstützt als einzelne Java-Dateien.

Öffne `:Mason`, um den Installationsfortschritt zu prüfen. Die eingerichteten Werkzeuge kannst du auch manuell installieren:

```vim
:MasonInstall basedpyright ruff powershell-editor-services jdtls lua-language-server debugpy stylua prettier tree-sitter-cli
:MasonInstall bash-language-server yaml-language-server terraform-ls azure-pipelines-language-server shfmt
```

Starte Neovim nach der Sprachserverinstallation neu. PowerShell Editor Services benötigt ein PowerShell-Programm und das Dienstskript von Mason. Bei fehlendem jdtls erscheint eine Java-Benachrichtigung.

| Tasten | Sprachserveraktion |
| --- | --- |
| `gd` / `gD` | Definition / Deklaration |
| `gi` / `gr` | Implementierung / Referenzen |
| `K` | Dokumentation zum Symbol unter dem Cursor |
| `F2` | Symbol umbenennen |
| `Space c a` | Codeaktionen im normalen oder visuellen Modus |
| `Space c d` | Diagnosen für die aktuelle Zeile |
| `]d` / `[d` | Nächste / vorherige Diagnose |
| `Space x x` | Projektdiagnosen umschalten |
| `Space x X` | Diagnosen des aktuellen Buffers umschalten |
| `Space x s` | Symbolansicht umschalten |

Diese Kürzel sind verfügbar, wenn ein Sprachserver an die Datei angebunden ist. Prüfe Server mit `:checkhealth vim.lsp` und Startfehler mit `:messages`.

Formatierung erfolgt **manuell** mit `Space c f`. Python nutzt Ruff, Lua StyLua, JSON/YAML Prettier, Bash shfmt und Terraform `terraform fmt`. Andere Sprachen verwenden bei Verfügbarkeit den Formatierer des angebundenen Sprachservers. Beim Speichern wird nicht automatisch formatiert. `:ConformInfo` zeigt den verfügbaren Formatierer der aktuellen Datei.

Für Java organisiert `Space j o` Imports, `Space j v` extrahiert eine Variable und `Space j c` eine Konstante. Jedes Java-Projekt hat einen eigenen Arbeitsbereichscache, auch bei gleichnamigen Projektordnern. Bei einem neuen Cache muss jdtls das Projekt gegebenenfalls zunächst indizieren.

## Python-Debugging

Öffne eine Python-Datei und prüfe, dass debugpy in Mason vollständig installiert ist. Der Adapter verwendet Masons debugpy-Interpreter. Aktiviere für den Anwendungsinterpreter die virtuelle Projektumgebung vor dem Neovim-Start oder setze bei Bedarf `require("dap-python").resolve_python` in deiner lokalen Konfiguration.

| Tasten | Aktion |
| --- | --- |
| `F9` | Haltepunkt umschalten |
| `F5` | Debugging starten / fortsetzen |
| `F10` | Funktion überspringen |
| `F11` / `Shift+F11` | In Funktion hinein / aus Funktion heraus |
| `Space d r` | Debug-REPL öffnen |
| `Space d t` | Sitzung beenden |

Die Debugoberfläche lädt mit dem Debugger, öffnet sich beim Start oder Anhängen und schließt am Sitzungsende. Wähle bei Nachfrage eine Python-Startkonfiguration. Diese Einrichtung unterstützt Python-Debugging. Java-Debugging benötigt einen zusätzlichen Adapter und weitere Einstellungen.

## Git und Projektterminals

Weitere Review-Befehle sind `:CodeDiff` für Änderungen nebeneinander,
`:CodeDiff history %` für den Dateiverlauf und `:MiniDiffOverlay` für Inline-Änderungen.
`:InclineToggle` schaltet Dateinamen in Splits um; `:Oil` öffnet einen bearbeitbaren
Ordner neben Neo-tree. `:AICopyPath` kopiert den relativen Dateinamen und die Cursorzeile.
`:AICopyContext` kopiert die aktuelle Zeile mit Position und Codeblock;
mit `:'<,'>AICopyContext` kopierst du zuvor ausgewählte Zeilen.
Web- und Markdown-Formatierer versuchen zuerst prettierd, dann prettier. Astro benötigt
zusätzlich prettier-plugin-astro im Projekt. Formatiere weiterhin manuell mit `Space c f`.
Siehe die [Upgrade-Notizen (Englisch)](nvim-code/UPGRADE_NOTES.md).

| Tasten | Aktion |
| --- | --- |
| `Space g g` | Neogit-Status öffnen |
| `Space g c` | Commitoberfläche öffnen |
| `Space g p` / `Space g P` | Push / Pull |
| `Space g l` | Git-Verlauf anzeigen |
| `Space g d` | Diffansicht öffnen |
| `Space g H` | Verlauf der aktuellen Datei anzeigen |
| `]h` / `[h` | Nächster / vorheriger geänderter Abschnitt |
| `Space g h` | Abschnittsvorschau |
| `Space g s` / `Space g r` | Aktuellen Abschnitt vormerken / zurücksetzen |
| `Space g b` | Autor der aktuellen Zeile anzeigen |
| `Space t t` | Terminal an der Projektwurzel umschalten |
| `Esc`, `Esc` | Terminaleingabemodus verlassen |

Das Zurücksetzen eines Abschnitts verwirft dessen Änderungen. Push und Pull nutzen deine vorhandenen Git-Zugangsdaten und Remotekonfiguration. Diese Neovim-Konfiguration setzt keinen Git-Autornamen und keine E-Mail-Adresse.

Das Terminal startet an der Projektwurzel. Diese wird anhand von Git, Python-Projektdateien, Java-Builddateien, PowerShell-Analyseeinstellungen oder Obsidian-Vault-Markierungen erkannt. Ohne erkannte Wurzel wird das aktuelle Arbeitsverzeichnis verwendet.

`Space a c` startet Codex, `Space a C` startet Claude Code. Installiere die CLIs, melde dich an und prüfe ihre Verfügbarkeit in `PATH`, bevor du diese Kürzel nutzt.

Mit `:TerminalPanel` öffnest du ein unteres Terminalpanel; `:TerminalFloat` / `Space t f` öffnet ein schwebendes Terminal. `:TerminalNew` / `Space t N` startet eine weitere Sitzung. Alle verwenden die aktuelle Projektwurzel.

| Tasten | Befehl | Aktion |
| --- | --- | --- |
| `Space g G` | `:LazyGitFloat` | LazyGit öffnen; benötigt `lazygit` |
| `Space g B` | `:GitBrowse` | Aktuelle Datei beim entfernten Git-Host öffnen |
| `Space g L` | `:GitLogPicker` | Commits durchsuchen |
| `Space g F` | `:GitBranches` | Branches durchsuchen |
| `Space g S` | `:GitStatusPicker` | Geänderte Dateien durchsuchen |
| `Space g R` | `:GitRebaseStatus` | Git-Status und aktuellen Commit-Graph anzeigen |
| `Space u .` | `:FloatScratch` | Lokale Notizen öffnen |

`:GitDiffPicker` zeigt Diff-Blöcke, `:GitLogLine` den Verlauf der aktuellen Zeile und `:GitBlame` deren Urheberinformationen. `GitRebaseStatus` zeigt Informationen; einen Rebase führst du mit Neogit, LazyGit oder Git-Befehlen aus. Notizen werden lokal gespeichert.

## Projektarbeitsbereiche

Drücke `Space p w` oder verwende `:Workspace`, um ein zuletzt verwendetes
Projekt auszuwählen. Wähle **Open a folder...**, um ein Projekt hinzuzufügen,
oder gib seinen Ordnerpfad nach `:WorkspaceOpen` ein. Jeder Arbeitsbereichs-Tab
verwendet den Projektordner als Arbeitsverzeichnis. Offene Projekt-Tabs bleiben
mit ungespeicherten Änderungen und laufenden Terminals erhalten.

Beim Projektwechsel oder normalen Beenden speichert Neovim Datei-Tabs,
Fensteraufteilung, aktive Datei, Cursorpositionen und weitere gelistete Dateien
des Projekts. Mit `:WorkspaceSave` kannst du das Layout direkt speichern.
Wenn kein Projekt-Tab geöffnet ist, stellt die Auswahl das gespeicherte Layout
wieder her. Dateipfade und Layoutdaten liegen im lokalen Statusverzeichnis des
Coding-Profils. Ungespeicherter Text, Terminalsitzungen und Pluginfenster bleiben
in der laufenden Neovim-Sitzung.

## Arbeitsbereiche für KI-Sitzungen

Drücke `Space a s` oder verwende `:AISessions`, um Codex- und Claude-Sitzungen
aller Projekte anzuzeigen. Die Auswahl zeigt Ordner, Namen, Status und
verfügbare Tokenzahlen. **Focus** öffnet die ausgewählte Sitzung, **Rename**
ändert ihren Anzeigenamen und **Close** beendet nach Bestätigung ihren Prozess.
Die Anzeigenamen gelten für die laufende Neovim-Sitzung.

`:CodexPrompt` und `:ClaudePrompt` öffnen das jeweilige CLI unten im aktuellen Projekt; `:Codex_Prompt` und `:Claude_Prompt` sind interaktive Aliasnamen. Mit zweimal `Esc` und `:AIHide` bleibt der Prozess im Hintergrund aktiv. Der Prompt-Befehl öffnet das Fenster erneut; `:AIStop` beendet den fokussierten Prozess. Beim Beenden von Neovim endet auch der Prozess. Mit Node.js öffnet sich das Fenster nach einer Antwort erneut; bei anderem aktivem Tab erscheint eine Benachrichtigung. Die Statuszeile zeigt für Codex **Session total** (Sitzungssumme nach jeder Antwort) und für Claude **Input context** (aktueller Eingabekontext); `—` bedeutet nicht verfügbar. Die Werte sind keine Kontingente. Im Claude-Fenster ersetzt die lokale Einstellung dessen eigene Statuszeile. Für dieses Codex-Fenster ersetzt der prozesslokale Hook die globale `notify`-Einstellung; andere Sitzungen bleiben unverändert.

Installiere die externe [Codex CLI](https://learn.chatgpt.com/docs/codex/cli) und/oder [Claude Code](https://code.claude.com/docs/en/setup) und melde dich nach deren Anleitung an. Prüfe `codex --version` und `claude --version` im Terminal, aus dem du Neovim startest. `Space a c` und `Space a C` öffnen die Panels für Codex und Claude. Die folgenden Befehle erstellen eine eigene **Neovim-Tabseite** mit einer oder mehreren Sitzungen:

| Befehl | Aktion |
| --- | --- |
| `:Codex` / `:Claude` | Eine CLI-Sitzung öffnen |
| `:Codex 8` / `:Claude 8` | Acht unabhängige Sitzungen öffnen |
| `:Codex1` bis `:Codex8` | Angegebene Anzahl Codex-Sitzungen öffnen |
| `:Claude1` bis `:Claude8` | Angegebene Anzahl Claude-Sitzungen öffnen |
| `:CodexEnd` / `:ClaudeEnd` | Alle Codex- / Claude-Arbeitsbereichstabs schließen |

Die Anzahl muss eine ganze Zahl von 1 bis 8 sein. `:Codex_8`, `:Claude_8`, `:Codex_End` und `:Claude_End` sind interaktive Befehlszeilenabkürzungen. Verwende in Skripten und Tastenbelegungen die Formen ohne Unterstriche.

Dein Code bleibt im ursprünglichen Tab. Im KI-Tab versteckt Bufferline die Dateitabs, damit die Sitzungen im Mittelpunkt stehen. Eine Sitzung füllt den Tab, zwei werden vertikal gestapelt, drei bis acht in zwei Spalten angeordnet. Jede Sitzung startet an der aktuellen Projektwurzel. Vergrößere das Terminal bei vielen Sitzungen.

Mit `gt` und `gT` wechselst du Neovim-Tabs. Im Normalmodus wechselt `Ctrl+H` / `Ctrl+J` / `Ctrl+K` / `Ctrl+L` zwischen Teilansichten; `i` aktiviert die Terminaleingabe. Zweimal Esc führt zurück zum Normalmodus.

`:CodexEnd` schließt alle Codex-Arbeitsbereichstabs; `:ClaudeEnd` alle Claude-Arbeitsbereichstabs. Beide kehren zum ursprünglichen Codetab zurück, sofern er noch offen ist. Das Schließen einer Sitzung beendet ihren Prozess. Anmeldung, Berechtigungen und Kontonutzung verwalten die CLIs.

Mit diesen Befehlen wechselst du zu bereits laufenden Sitzungen oder vergrößerst deren Ansicht:

| Befehl | Aktion |
| --- | --- |
| `:CT1` bis `:CT8` | Codex-Sitzung fokussieren |
| `:CCT1` bis `:CCT8` | Claude-Sitzung fokussieren |
| `:MC1` bis `:MC8` | Codex-Sitzung vergrößern |
| `:MCC1` bis `:MCC8` | Claude-Sitzung vergrößern |
| `:UC` | Vergrößerte Ansicht schließen und Raster wiederherstellen |

Die vergrößerte Ansicht zeigt denselben Terminalpuffer. Der Prozess läuft weiter, und die Aufteilung bleibt erhalten. Diese Befehle starten keine neuen Sitzungen. Kleingeschriebene Aliase wie `:ct2`, `:mc2` und `:uc` funktionieren bei interaktiver Eingabe; verwende in Skripten die großgeschriebenen Namen. Mit `i` wechselst du zur Terminaleingabe.

`:CodexVoice` und `:ClaudeVoice` öffnen jeweils eine separate Sitzung mit Hinweisen zu Sprache oder Diktat. `:VoiceHelp` zeigt nur die Hinweise. Unterstützte Codex-CLI-Versionen bieten `F8` und `/voice settings`; siehe die [offizielle OpenAI-Dokumentation](https://learn.chatgpt.com/docs/changelog). Für Windows-Diktat im Claude-Terminal wechsle zur Eingabe und drücke `Win+H`.

Wenn nur der KI-Tab übrig ist, öffne vor `:CodexEnd` oder `:ClaudeEnd` mit `:tabnew` einen weiteren Tab. Nach einem fehlgeschlagenen Schließen kannst du es erneut versuchen.

## Azure und Cloud-Werkzeuge

Folge der [Windows-Cloud-Einrichtungsanleitung](nvim-code/SETUP-CLOUD-TOOLS.de.md), um optional Azure CLI, PowerShell Az, Terraform CLI und den Bicep-Sprachserver zu installieren. Mason verwaltet die eingerichteten Bash-, YAML-, Terraform- und Azure-Pipelines-Server.

| Tasten | Befehl | Aktion |
| --- | --- | --- |
| `Space z t` | `:AzureTerminal` | Projektterminal öffnen |
| `Space z l` | `:AzureLogin` | `az login` ausführen |
| `Space z a` | `:AzureAccount` | Aktives Azure-Konto anzeigen |
| `Space z g` | `:AzureGroups` | Ressourcengruppen auflisten |
| `Space z r` | `:AzureResources` | Ressourcen auflisten |
| `Space z p` | `:AzurePowerShell` | PowerShell 7 öffnen und vorhandenes Az importieren |

Konto- und Ressourcenbefehle verwenden deine aktuelle Azure-Anmeldung. Fehlt Az, zeigt `:AzurePowerShell` den Installationsbefehl. Melde dich mit `Connect-AzAccount` in diesem Terminal bei Azure PowerShell an.

Bicep verwendet normale LSP-Kürzel für Diagnosen, Vervollständigung, Dokumentation, Definitionen, Referenzen, Umbenennen und Codeaktionen. Starte Neovim nach der Installation von `bicep-ls` neu. `.bicepparam` verwendet den Bicep-Parameterdateityp. Bicep CLI (`bicep` oder `az bicep`) und Sprachserver (`bicep-ls`) sind separate Werkzeuge.

Azure Pipelines LSP benötigt einen Arbeitsbereich mit `azure-pipelines.yml` oder `azure-pipelines.yaml`. Microsoft-Schemapatterns erfassen auch Vorlagen in `Azure-Pipelines/` und `Pipelines/`. Allgemeines YAML verwendet yamlls. Terraform-Dateien `.tf` und `.tfvars` verwenden terraform-ls; Formatierung benötigt Terraform CLI. Bash-Unterstützung gilt für als `sh` oder `bash` erkannte Shell-Dateien.

Die Projekterkennung berücksichtigt auch `bicepconfig.json`, Pipelinedateien, `.terraform` und `main.tf`. Azure-Functions-Debugging ist eine optionale Erweiterung und benötigt einen .NET-Debugadapter sowie die passenden Werkzeuge.

## CSV- und TSV-Tabellen

Beim Öffnen von `.csv` oder `.tsv` aktiviert csvview.nvim eine ausgerichtete Tabellenansicht mit Rahmen und automatisch erkannter fester Kopfzeile. CSV verwendet Kommas, TSV Tabulatoren. Zeilen mit `#` oder `//` am Anfang gelten als Kommentare.

`Space c v` / `:CsvViewToggle` schaltet die Anzeige um. Mit `:CsvViewEnable`, `:CsvViewDisable` und `:CsvViewInfo` aktivierst, deaktivierst oder prüfst du sie. Beispiel:

```vim
:CsvViewEnable delimiter=; header_lnum=1
```

Während der Tabellenansicht kannst du normal weiterarbeiten. Tab und `Shift+Tab` behalten ihre gewohnte Funktion.

## Bild- und PDF-Vorschauen

Öffne eine unterstützte Datei im Explorer, verwende `:edit` oder `:ImagePreview path/to/image.jpg`. Ohne Argument verwendet `:ImagePreview` die aktuelle Datei. Nutze Dateinamenvervollständigung bei Pfaden mit Leerzeichen; der Befehl akzeptiert den vollständigen Pfad ohne Shell-Anführungszeichen.

Jede Vorschau öffnet einen eigenen **WezTerm-Tab**, benannt nach der Datei. Frühere Vorschauen bleiben offen. Neovim kehrt zum vorherigen Codebuffer zurück, anstatt Bild oder PDF als Binärtext anzuzeigen.

| Format | Anzeige |
| --- | --- |
| PNG, JPG/JPEG, GIF | Direkt mit `wezterm imgcat` |
| WebP, AVIF, SVG, BMP, TIF/TIFF | ImageMagick konvertiert in ein temporäres PNG |
| PDF | ImageMagick konvertiert Seite 1 in ein temporäres PNG |

Neovim muss in WezTerm laufen, mit `wezterm.exe` in `PATH` und vom Terminal geerbtem `WEZTERM_PANE`. Weitere Formate benötigen [ImageMagick](https://imagemagick.org/script/download.php#windows). Für PDF-Dateien können Ghostscript und eine lokale ImageMagick-Richtlinie nötig sein, die PDF-Konvertierung erlaubt. Konvertierungsfehler erscheinen als Benachrichtigungen.

`:ImagePreviewClose` schließt die letzte Vorschau; `:ImagePreviewCloseAll` alle Vorschauen dieses Neovim-Prozesses. Mit dem WezTerm-Schließknopf oder `Ctrl+Shift+W` lässt sich eine direkt schließen. Beim Beenden schließt Neovim seine Vorschaufenster und löscht temporäre Dateien. Der Betrachter läuft über die Windows-Eingabeaufforderung (`cmd.exe`).

## Markdown und Obsidian

Die Markdown-Darstellung lädt beim Öffnen einer Markdown-Datei. `Space m r` schaltet sie um. Codeblöcke und Überschriften behalten transparente Hintergründe, damit das WezTerm-Hintergrundbild sichtbar bleibt.

Obsidian ist optional und lädt über `:Obsidian` oder seine Kürzel. Der Vault-Pfad wird in dieser Reihenfolge gewählt:

1. `vim.g.nvim_obsidian_vault`, vor dem Laden des Plugins gesetzt.
2. Die Umgebungsvariable `OBSIDIAN_VAULT`.
3. `~/Documents/Obsidian`, für den aktuellen Benutzer aufgelöst.

Gib vor dem Neovim-Start in PowerShell einen vorhandenen Vault an:

```powershell
$env:OBSIDIAN_VAULT = Join-Path $HOME 'Documents\Obsidian'
nvim
```

Für eine dauerhafte lokale Einstellung verwende Windows-Benutzerumgebungsvariablen oder:

```powershell
[Environment]::SetEnvironmentVariable('OBSIDIAN_VAULT', (Join-Path $HOME 'Documents\Obsidian'), 'User')
```

Starte WezTerm nach dauerhaften Umgebungsänderungen neu. Diese Einstellungen gehören zur lokalen Maschine und müssen nicht in geteilte Lua-Dateien aufgenommen werden.

| Tasten | Aktion |
| --- | --- |
| `Space o q` | Schnell zwischen Notizen wechseln |
| `Space o s` | Vault durchsuchen |
| `Space o n` | Notiz erstellen |
| `Space o t` | Heutige Tagesnotiz öffnen |
| `Space o b` | Rückverweise anzeigen |
| `Space o c` | Vault und Plugineinrichtung prüfen |

Führe einmal `:Obsidian` aus, um die Integration zu laden, und öffne eine Notiz im eingerichteten Vault. Notiz- und Tagvervollständigung verwendet den eingebauten Sprachserver des Plugins mit Blink. Markdown-Darstellung funktioniert auch außerhalb des Vaults.

`Space m p` schaltet die Browser-Vorschau für Markdown und Mermaid um.
Die Befehle heißen `:MarkdownPreview`, `:MarkdownPreviewStop` und `:MarkdownPreviewToggle`.
Der Build von `markdown-preview.nvim` lädt die Vorschauanwendung herunter.
Warte auf dessen Abschluss; prüfe bei Fehlern `:Lazy`, `:messages` und den Browser
und führe den Plugin-Build erneut aus. `Space m r` steuert weiterhin die Markdown-Darstellung im Editor.

## Japanisches Schreibprofil

Das optionale Profil `nvim-jp/` bietet einen eigenen Arbeitsbereich zum
Japanischschreiben und Lernen. Die [Profilanleitung (Englisch)](NeovimProfiles/README.md)
erklärt die Installation und den PowerShell-Starter. Interaktives `nvim` ohne
Argumente zeigt eine Auswahl; `nvim-code` und `nvim-jp` wählen direkt.
Dateiargumente, Headless-Aufrufe, umgeleitete Ein-/Ausgabe und CI starten Coding ohne Menü.
Skripte starten das Coding-Profil mit `nvim-code` ohne Menü. `nvim.exe` verwendet `NVIM_APPNAME` oder ohne diese Variable das Standardprofil `nvim`.

Mit `:JPSetup` bestätigst du einen vorhandenen Obsidian-Vault. Danach öffnen
`:JPToday`, `:JPWriting` und `:JPVocabAdd` Tagebuch, Schreibnotiz und Vokabeleingabe.
Enthalten sind Vokabelsuche, selbst bewertete Quizfragen, Kana-Tabellen, 80 Kanji
der ersten Schulklasse, Übungen, Fortschritt und optionale bestätigte Anki-Karten.
`:JPHelp` zeigt die `Space j`-Kürzel; `Space j R` / `:JPMarkdownToggle` schaltet die Markdown-Darstellung um.

`NVIM_APPNAME=nvim-jp` trennt Plugins, Parser, Rückgängigverlauf und Lernprotokolle.
Vault und Anki werden lokal in der von Git ignorierten `jp-settings.json`
gespeichert. Plugin-Caches werden lokal angelegt. Nach der Vault-Einrichtung das Profil neu starten.
Beide Profile verwenden Neovim 0.12+. Siehe [Japanisch-Hilfe (Englisch)](nvim-jp/JP-HELP.md).

Drücke **S** im Japanisch-Dashboard oder verwende `:JapaneseStudyQueue` für
eine kurze Wiederholung fälliger Karten und früherer Fehler. Danach kannst du
deine Lektion fortsetzen.

Mit `:JapaneseStudyBackup` exportierst du Lernfortschritt und Karteikarten.
Mit `:JapaneseStudyRestore` prüfst du eine Sicherung vor der Wiederherstellung.

## WezTerm und Hintergrundbilder

Die Quellen der enthaltenen Hintergrundbilder stehen in den [Bildnachweisen](nvim-code/backgrounds/CREDITS.de.md).

Installiere die ergänzende Konfiguration unter `$HOME\.wezterm.lua`. WezTerm verwendet Tokyo-Night-Farben und zeigt bei aktivem Neovim ein abgedunkeltes Hintergrundbild. Beim Beenden Neovims oder fehlendem Bild wird das normale Terminalaussehen wiederhergestellt. Das Terminalfenster bleibt undurchsichtig.

| Tasten oder Befehl | Aktion |
| --- | --- |
| `Space u b` / `:BackgroundPick` | Bild auswählen |
| `Space u B` / `:BackgroundFolder` | Bildordner im Windows-Explorer öffnen |
| `Ctrl+Tab` / `Ctrl+Shift+Tab` | Bei aktivem Neovim Buffer wechseln, sonst Terminaltabs |
| `Alt+Enter` | WezTerm-Vollbild umschalten |
| `Ctrl+Shift+L` | WezTerm-Debuganzeige öffnen |

`Space u b` öffnet den Wallpaper Manager. Standardmäßig wird das Bild beim
Start zufällig gewählt; Manual unter Settings behält es bei. Die
[Hintergrundbildanleitung](nvim-code/backgrounds/README.de.md#hintergrundbild-auswählen) erklärt
Ordner, Favoriten, Startmodi, Formate und eigene Bildordner. WezTerm prüft die
Auswahl etwa einmal pro Sekunde. Beide Anwendungen brauchen denselben
`NVIM_BACKGROUND_DIR`; `XDG_CONFIG_HOME` und `NVIM_APPNAME` beeinflussen auch den Standardordner.

## Anpassungen und Datenschutz

Neovim ermittelt Konfigurations-, Daten- und Cachepfade über `stdpath()`. Die tatsächlichen Orte zeigst du im Editor an:

```vim
:lua print(vim.fn.stdpath("config"))
:lua print(vim.fn.stdpath("data"))
:lua print(vim.fn.stdpath("cache"))
```

Verwende `vim.fn.expand("~/...")`, `vim.fs.joinpath()` und Umgebungsvariablen für neue lokale Pfade. PowerShell wird über `PATH`, `ProgramFiles` und `SystemRoot` gefunden; ein festes Laufwerk oder ein Benutzername ist nicht erforderlich.

Die Haupteinstellungen stehen in `nvim-code/lua/config/options.lua`, Editorkürzel in `nvim-code/lua/config/keymaps.lua` und Plugineinstellungen in `nvim-code/lua/plugins/`. WezTerm-Aussehen, Hintergrundhelligkeit und Terminalkürzel stehen in `WezTerminal-Config/.wezterm.lua`. Wähle in WezTerm eine lokal installierte Nerd Font, um alle Symbole anzuzeigen.

Eine Hintergrundauswahl erstellt eine lokale Datei mit relativem Bildpfad. Git ignoriert Auswahlen, Protokolle, Sitzungen, temporäre Editordateien und lokale Validierungssicherungen. Auch `.env`, `.terraform/`, Terraform-Zustands- und Plandateien sowie Absturzprotokolle werden ignoriert. Private Vault-Pfade und Zugangsdaten gehören in lokale Einstellungen.

Ignorierregeln gelten für nicht verfolgte Dateien. Sie entfernen keine bereits von Git verfolgten Dateien und filtern keine manuell erstellten ZIP-Archive. Prüfe freigegebene Dateien, besonders Archive und Sicherungen mit möglichen alten privaten Pfaden.

Dateinamen, Projektnamen, zuletzt verwendete Dateien und Bufferpfade sind im Editor sichtbar. Beachte das bei Screenshots und Bildschirmfreigaben.

Git legt den Autornamen und die E-Mail-Adresse von Commits fest. Prüfe die Identitäten im Repositoryverlauf mit:

```powershell
git log --all --format='%h %an <%ae>'
```

Für einen öffentlichen Alias und eine GitHub-noreply-Adresse bei zukünftigen Commits setze diese Werte für das Repository. Ersetze beide Platzhalter durch deine eigenen Angaben:

```powershell
git config user.name 'YOUR_PUBLIC_ALIAS'
git config user.email 'YOUR_GITHUB_NOREPLY_EMAIL'
```

Kopiere deine tatsächliche noreply-Adresse aus den GitHub-E-Mail-Einstellungen; siehe [GitHubs Anleitung zur Commit-E-Mail-Adresse](https://docs.github.com/en/account-and-profile/setting-up-and-managing-your-personal-account-on-github/managing-email-preferences/setting-your-commit-email-address). Diese Einstellungen betreffen zukünftige Commits. Bestehende behalten ursprüngliche Autoren- und Committerangaben, sofern die Historie nicht umgeschrieben wird.

## Pluginverwaltung

Prüfe den Pluginstatus mit `:Lazy`. `:Lazy restore` stellt die in `lazy-lock.json` erfassten Versionen wieder her. `:Lazy update` installiert neuere Versionen und kann die Lockdatei ändern. Behalte sie beim Weitergeben der Konfiguration. Plugins ohne Lockdateieintrag werden bei der ersten Verwendung installiert.

Mit `:Mason` prüfst du Sprachwerkzeuge, mit `:MasonUpdate` aktualisierst du die Registrierung und mit `:MasonInstall` installierst du Pakete. Masons tool-installer fordert außerdem automatisch die eingerichteten Formatierer, debugpy und Tree-sitter CLI an.

Bei verfügbarem Compiler lassen sich Parser ausdrücklich installieren:

```vim
:TSInstall bash bicep csv hcl java json lua markdown markdown_inline powershell python query regex terraform toml tsv vim vimdoc yaml
:TSUpdate
```

`TSInstall` fügt angeforderte Parser hinzu; `TSUpdate` aktualisiert installierte Parser nach einem Pluginupdate. Öffne die Datei erneut, falls die Hervorhebung noch nicht aktiv ist.

## Fehlerbehebung

| Symptom | Prüfen |
| --- | --- |
| Konfiguration wirkt unverändert | `stdpath("config")` ausgeben; verschachteltes `nvim-code/nvim-code` und Umgebungsüberschreibungen prüfen. |
| Plugininstallation scheitert | Git, Netzwerk, `:Lazy` und `:messages` prüfen. |
| Dateiauswahl oder Textsuche scheitert | `fzf --version` und `rg --version` im Neovim-Startterminal prüfen. |
| Symbole erscheinen als Kästchen | Nerd Font in WezTerm einstellen. |
| Keine Syntaxhervorhebung | `:checkhealth nvim-treesitter` ausführen, CLI und Compiler prüfen, dann `:TSInstall` und Datei erneut öffnen. |
| Keine Python-Diagnosen | BasedPyright/Ruff in `:Mason` prüfen, nach Installation neu starten und Projektumgebung aktivieren. |
| PowerShell LSP deaktiviert | PowerShell Editor Services installieren, `pwsh`/`powershell.exe` prüfen, Neovim neu starten. |
| Java-Server startet nicht | JDK- und Python-Versionen, jdtls in `:Mason` und nach Pluginladen `:JdtShowLogs` prüfen. |
| Formatierkürzel ohne Wirkung | `:ConformInfo` prüfen, Formatierer installieren und `PATH` kontrollieren. |
| Debugging scheitert | debugpy in `:Mason`, Anwendungsinterpreter und Debug-REPL-Meldungen prüfen. |
| Obsidian findet keinen Arbeitsbereich | `OBSIDIAN_VAULT` auf bestehenden Vault setzen und Neovim neu starten. |
| Hintergrund fehlt | `$HOME\.wezterm.lua`, Bildordner, Auswahldatei und `NVIM_BACKGROUND_DIR` in beiden Prozessen prüfen. |
| `Ctrl+Tab` wechselt Terminaltabs | Neovim innerhalb WezTerms neu starten, `Space b n/p` versuchen und ergänzende Konfiguration prüfen. |
| Grafikdarstellung scheitert | `config.front_end = "OpenGL"` in der lokalen WezTerm-Konfiguration versuchen. |
| KI-Sitzungen scheitern | CLI in PATH prüfen, ganze Zahl von 1 bis 8 verwenden und Terminal für viele Teilansichten vergrößern. |
| KI-Sitzung lässt sich nicht fokussieren oder vergrößern | Zuerst einen Arbeitsbereich öffnen und eine vorhandene Sitzungsnummer wählen. `:UC` stellt das Raster wieder her. |
| LazyGit öffnet sich nicht | `lazygit --version` im Terminal prüfen, aus dem Neovim gestartet wird. |
| KI-Unterstrichalias scheitert im Skript | `Codex8`, `Claude8`, `CodexEnd` oder `ClaudeEnd` nutzen; Unterstrichformen sind interaktive Abkürzungen. |
| Bicep LSP fehlt | `bicep-ls` in PATH prüfen und neu starten; Bicep CLI allein genügt nicht. |
| Terraform-Formatierung scheitert | `terraform version` prüfen; Mason installiert den Sprachserver separat. |
| Azure-Kürzel scheitern | `az version`, Anmeldung/Konto und PowerShell 7/Az für `AzurePowerShell` prüfen. |
| Bildvorschau scheitert | Neovim in WezTerm starten, `wezterm` in PATH und `:messages` prüfen. |
| Bild- oder PDF-Konvertierung scheitert | `magick -version` prüfen; PDFs benötigen eventuell Ghostscript und passende Richtlinien. |

Bei fehlenden externen Programmen zeigt Neovim eine Benachrichtigung. Verpasste Meldungen findest du über `:messages` oder `Space u n`.

## Konfiguration prüfen

Führe diese Befehle im Repositoryordner in PowerShell aus. Sie installieren keine Plugins und verändern deine aktive Neovim-Konfiguration nicht:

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

Der erste Befehl prüft Lua-Syntax, Dokumentationslinks und Tastenkürzel. Er testet außerdem Pfade mit Windows-Beispielprofilen, Hintergrundauswahl, Debuggerladen, Obsidian-Einstellungen, erneute Parserinstallationsversuche, Java-Caches, Cloud-Werkzeuge, KI-Sitzungen und Vorschaubefehle.

Die Prüfungen simulieren Pluginverhalten. Teste interaktive Funktionen auch in deiner normalen Neovim-Sitzung. Der letzte Befehl lädt die WezTerm-Konfiguration und gibt ihre Tastenbelegungen aus.

Die zusätzlichen Befehle prüfen japanische Notizen in einem isolierten Test-Vault sowie PowerShell-Argumente, Profiltrennung, Wiederherstellung der Umgebung und CI-Aufrufe. Der Starter wird dabei nicht in deiner aktuellen Shell aktiviert.

Die Installationsprüfung testet Vorschau, Installation, Aktualisierung und
Wiederherstellung in temporären Profilordnern. Die Bildprüfung kontrolliert
das Dateiformat und die grundlegende Integrität der mitgelieferten PNG- und JPEG-Dateien.

Bei Dokumentationsänderungen prüft `tools/verify-docs.lua` lokale Links,
Gliederungs- und Tabellenumfang der Übersetzungen, genaue Tasten- und Befehlsnamen,
gemeinsame Codebeispiele und Screenshot-Aktionen. Aktualisiere Englisch und die
Übersetzungen gemeinsam. Die Hintergrundbildanleitung gehört in
`nvim-code/backgrounds/README*.md`; andere Anleitungen verlinken darauf. Markiere Links
auf englische Profilseiten als solche. Die Prüfung bewertet keine Übersetzungsqualität
und ruft keine externen URLs ab.
