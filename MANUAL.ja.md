# Windows ユーザーマニュアル

**言語：** [English](MANUAL.md) | [Français](MANUAL.fr.md) | [Deutsch](MANUAL.de.md) | 日本語

**この Neovim・WezTerm 設定は Windows 向けです。** インストール、日常のショートカット、任意のツール、カスタマイズについて説明します。例では PowerShell を使い、現在のユーザーに合わせてパスを解決します。

## 目次

- [インストールと初回起動](#インストールと初回起動)
- [更新と復元](#更新と復元)
- [ダッシュボードと通知](#ダッシュボードと通知)
- [編集とショートカット](#編集とショートカット)
- [ファイル検索とエクスプローラー](#ファイル検索とエクスプローラー)
- [言語サポートと整形](#言語サポートと整形)
- [Python のデバッグ](#python-のデバッグ)
- [Git とプロジェクトターミナル](#git-とプロジェクトターミナル)
- [プロジェクトワークスペース](#プロジェクトワークスペース)
- [AI セッションのワークスペース](#ai-セッションのワークスペース)
- [Azure とクラウドツール](#azure-とクラウドツール)
- [CSV・TSV の表](#csvtsv-の表)
- [画像・PDF のプレビュー](#画像pdf-のプレビュー)
- [Markdown と Obsidian](#markdown-と-obsidian)
- [日本語学習プロファイル](#日本語学習プロファイル)
- [WezTerm と壁紙](#wezterm-と壁紙)
- [カスタマイズとプライバシー](#カスタマイズとプライバシー)
- [プラグイン管理](#プラグイン管理)
- [トラブルシューティング](#トラブルシューティング)
- [設定の検証](#設定の検証)

## インストールと初回起動

[README のインストール手順](README.ja.md#windows-へのインストール)に従ってください。コピーコマンドは Neovim の設定ディレクトリに直接ファイルを配置します。その中に余分な `nvim` フォルダーが作成されていないことを確認してください。初回起動時は、プラグインと言語ツールのダウンロードにインターネット接続が必要です。

コマンドラインツールをインストールした後は、新しい PowerShell ウィンドウを開き、更新された `PATH` を反映させてください。基本ツールが利用できるか確認します。

```powershell
nvim --version
git --version
fzf --version
rg --version
wezterm --version
```

固定された Tree-sitter のバージョンは、Neovim 0.12 以降、Tree-sitter CLI 0.26.1 以降、`curl`、`tar`、C コンパイラを[必要とします](https://github.com/nvim-treesitter/nvim-treesitter/blob/a2f694478be07f89c2d03cc17858a8745a400c4b/README.md)。Mason が CLI を自動インストールします。コンパイラは別途インストールしてください。MSVC を使用する場合は Developer PowerShell から WezTerm を起動し、Neovim がコンパイラと環境設定を見つけられるようにします。

言語サーバーのインストールは、ソースファイルを開くと始まります。整形ツールと debugpy は起動直後からインストールされます。`:Lazy` と `:Mason` に完了が表示されるまで初回のセッションを開いたままにし、その後 Neovim を再起動してください。Mason のツールインストールが終わると、Neovim はパーサーのインストールを再試行します。

次のコマンドで設定を確認してください。

```vim
:checkhealth
:Mason
:ConformInfo
:messages
```

## 更新と復元

[PowerShell セットアップスクリプト（英語）](NeovimProfiles/README.md#install-or-update-a-profile)で、プロファイルの更新やバックアップからの復元を事前に確認して実行できます。以下の手順では、以前の既定プロファイルからの移行や WezTerm の設定の復元も扱います。

### 以前の既定プロファイルから移行する

コーディング用は `NVIM_APPNAME=nvim-code` を使用し、設定・データ・状態・キャッシュが別になります。Neovim をすべて閉じ、以前の `nvim` をバックアップとして残してください。README に従って新しいプロファイルをインストールすると、既存の `nvim-code` はバックアップされます。個人用 Lua 設定、画像、壁紙の選択は必要なものを個別に移してください。古いキャッシュをコピーせず、プラグインとツールを再インストールします。古いファイルを削除する前にセッションと個人データを確認してください。`nvim-jp` は変更されません。`NVIM_APPNAME` が未設定なら `nvim.exe` は引き続き既定プロファイルを起動します。XDG の設定によってパスは変わります。

### インストール済みの設定を更新する

1. 作業を保存し、この設定を使う Neovim をすべて閉じます。リポジトリ内の自分の変更を
   コミットまたは stash してから `git pull --ff-only` を実行し、必要なツールの変更を確認します。
2. README の Neovim インストール用ブロックを再実行します。既存の設定は日時付きの
   バックアップへ移動され、そのパスが表示されます。ターミナル設定も置き換える場合だけ、
   独立した WezTerm 用ブロックを実行してください。
3. Neovim を再起動する前に、次のブロックで既定の画像フォルダーの壁紙選択、
   お気に入り、起動モードを引き継ぎます。手順 2 で表示されたバックアップ先を入力します。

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

自分で追加した画像は、古い `backgrounds` から新しいフォルダー内の同じ場所にコピーします。
外部の `NVIM_BACKGROUND_DIR` とその選択情報は変更されません。Lua の個人設定や
WezTerm のフォント・外観はバックアップと比較し、必要な変更を取り込んでください。
古い Lua ファイルをすべて戻すと更新内容が置き換わります。別プロファイルの
`jp-settings.json` の引き継ぎは[プロファイルガイド（英語）](NeovimProfiles/README.md#install-the-japanese-profile)をご覧ください。

Neovim を開き、`:Lazy restore` で新しい `lazy-lock.json` のバージョンに合わせて再起動します。
`:checkhealth`、`:Mason`、`:ConformInfo` を確認してください。
`:Lazy update` はプラグインのバージョンを意図的に更新するときに使います。

### 設定のバックアップを復元する

Neovim を閉じ、次の PowerShell ブロックで復元する日時付きバックアップを選びます。
現在の設定は先に別のフォルダーへ保存します。バックアップ後にインストールが失敗し、
現在の設定フォルダーがなくなった場合も同じ手順で復元できます。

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

Neovim を起動して `:Lazy restore` を実行し、もう一度再起動するとバックアップの
プラグインのリビジョンを使用できます。プラグインのデータ、Mason のツール、保管庫の個人ファイルは
設定フォルダーの復元では元に戻りません。WezTerm は終了してから、現在の `$HOME\.wezterm.lua`
を別のバックアップ名に変更し、選んだ `.wezterm.lua.backup-*` を `$HOME\.wezterm.lua`
へコピーして再起動してください。

## ダッシュボードと通知

ファイルを指定せずに Neovim を起動すると Snacks ダッシュボードが開きます。`:Dashboard` または `Space u D` で再度開けます。ダッシュボードで `x` または `:DashboardClose` を使うと、空のバッファに切り替わります。

`:CTodo` で現在のプロジェクトにローカルなカンバンボードを作成します。`Space t d` または `:ToDo` で開き、ダッシュボードの `d` ですべてのボードを表示します。`a` でタスクを追加し、Tab で列を選び、`h` / `l` で移動します。`Space f t` は引き続きコード内の TODO コメントを検索します。

Enter でカードのチェックリストを開きます。`a` で項目を追加し、Space で完了と未完了を切り替え、`d` で目標日（`YYYY-MM-DD`）を設定または削除します。Enter で項目の操作メニューを開きます。ボードでは `m` でカードの操作メニューを開きます。

| ダッシュボードのキー | 操作 |
| --- | --- |
| `f` / `g` / `r` | ファイル検索 / テキスト検索 / 最近のファイルを開く |
| `e` / `n` | エクスプローラーを開く / ファイルを作成 |
| `l` / `c` | プラグイン管理 / 設定ファイル検索 |
| `t` / `Shift+Q` | ターミナルパネルを開く / Neovim を終了 |

`Space u n` または `:Notifications` で通知履歴を開きます。`Space u d`、`Space u N`、`:NotifyDismiss` は表示中の通知を閉じます。

## 編集とショートカット

Neovim には、移動とコマンド用のノーマルモード、文字入力用の挿入モード、範囲選択用のビジュアルモードがあります。`i` で入力を開始し、`Esc` でノーマルモードに戻り、`v` で選択します。ノーマルモードで `:` を入力するとコマンドを実行できます。

リーダーキーは **Space**、ローカルリーダーは **バックスラッシュ** です。`Space b c` は、ノーマルモードで順番にキーを押すことを意味します。大文字と小文字は区別されます。Space を押して待つと、Which-Key が利用可能なショートカットを表示します。

| キーまたはコマンド | 操作 |
| --- | --- |
| `Ctrl+S` | ノーマルモードまたは挿入モードで保存 |
| `Space f n` / `:NewFile` | 名前とファイルタイプを選んで新規ファイルを作成 |
| `:w` / `:q` / `:wq` | 保存 / ウィンドウを閉じる / 保存して閉じる |
| `Esc` | ノーマルモードで検索結果の強調表示を消す |
| `/text`、続いて `n` / `N` | 検索、次 / 前の一致箇所 |
| `u` / `Ctrl+R` | 元に戻す / やり直す |
| `Ctrl+H` / `Ctrl+J` / `Ctrl+K` / `Ctrl+L` | 左 / 下 / 上 / 右の分割へ移動 |
| `Space s v` / `Space s h` | 縦 / 横に分割 |
| `Space s c` | 現在の分割を閉じる |
| `Ctrl+Tab` / `Ctrl+Shift+Tab` | WezTerm 経由で次 / 前のバッファへ移動 |
| `Space b n` / `Space b p` | リーダーキーで次 / 前のバッファへ移動 |
| `Space b P` | 表示されたラベルでバッファを選択 |
| `Space b c` | 現在のバッファを閉じる |
| `Space b o` | 他のバッファを閉じる。未保存のバッファは保持 |
| `Space b l` / `Space b r` | 左 / 右のバッファを閉じる |
| `Space u u` | 変更履歴のツリー表示を切り替え |
| `Space u z` | Zen モードを切り替え |
| `Space u n` | 通知履歴を表示 |

上部のタブは **バッファ** を表し、通常は開いているファイルです。WezTerm には別のターミナルタブがあります。確認表示や閉じる操作の拒否を避けるため、変更したファイルは閉じる前に保存してください。

補完には Blink の [super-tab プリセット](https://cmp.saghen.dev/configuration/keymap)を使用します。Tab は候補を確定するかスニペット内を進み、`Shift+Tab` はスニペット内を戻ります。`Ctrl+Space` で補完を開き、`Ctrl+N/P` で候補を選択し、`Ctrl+E` でメニューを閉じます。少し待つとドキュメントが自動表示されます。括弧の自動ペア入力と、囲み文字の編集も有効です。

## ファイル検索とエクスプローラー

| キー | 操作 |
| --- | --- |
| `Ctrl+P` / `Space f f` | ファイルを検索 |
| `Ctrl+Shift+F` / `Space f g` | プロジェクト内のテキストを検索 |
| `Space f b` | 開いているバッファを選択 |
| `Space f r` | 最近開いたファイルを選択 |
| `Space f s` / `Space f S` | 言語サーバーによる文書 / ワークスペースのシンボル |
| `Space f t` | TODO コメントを検索 |
| `]t` / `[t` | 次 / 前の TODO コメント |
| `Ctrl+B` | ファイルエクスプローラーを開閉 |

エクスプローラーでは Enter で項目を開き、`v` または `Ctrl+V` で縦に、`s` または `Ctrl+S` で横に分割します。`Ctrl+B` はエクスプローラーを閉じます。そのため `Ctrl+S` は、エクスプローラーでは分割、エディターでは保存という 2 つの役割があります。ファイルを開いてもエクスプローラーは残り、ターミナル、ダッシュボード、診断のウィンドウは置き換えません。名前変更や移動は Snacks を通して言語サーバーに通知し、ファイルへの参照を更新できるようにします。

エクスプローラーは現在のファイルに追従し、隠しファイルと Git が無視するファイルも表示します。ファイル選択は現在の作業ディレクトリを検索します。プロジェクトフォルダーから Neovim を起動するか、`:cd` で移動してください。Windows のテキスト検索には ripgrep が必要です。[fzf-lua の Windows 向け説明](https://github.com/ibhagwan/fzf-lua/blob/main/README-Win.md)をご覧ください。

## 言語サポートと整形

`:checkhealth coding` でプロファイルのパス、依存関係、インストール設定を確認できます。起動前に `$env:NVIM_CODE_AUTO_INSTALL = '0'` を設定すると、言語ツールと Tree-sitter パーサーを `:Mason` と `:TSInstall` で手動管理できます。プラグインの自動インストールは継続します。ツールの自動インストールを戻すには変数を削除してください。

Mason は Neovim のデータディレクトリにツールをインストールします。対応言語とツールは次のとおりです。

| 言語または機能 | ツール | Neovim 外で必要なもの |
| --- | --- | --- |
| Python | BasedPyright、Ruff、debugpy | Python。BasedPyright には Node.js/npm |
| PowerShell | PowerShell Editor Services | PowerShell。推奨はバージョン 7 |
| Java | jdtls | サーバーには JDK 21+、起動には Python 3.9+ |
| Lua | Lua 言語サーバー、StyLua | Mason が管理する実行ファイル |
| JSON / YAML の整形 | Prettier | Node.js/npm |
| YAML / Azure Pipelines | yamlls、azure_pipelines_ls | Node.js/npm |
| Bash / シェルスクリプト | bashls、shfmt | サーバーには Node.js/npm、実行には Bash |
| Terraform / HCL | terraformls、terraform_fmt | 整形と検証には Terraform CLI |
| Azure Bicep / パラメーター | bicep-ls | .NET SDK と別途インストールする Bicep 言語サーバー |
| CSV / TSV | csvview.nvim と構文パーサー | 外部サーバーは不要 |
| 構文の強調表示 | Tree-sitter パーサー | Tree-sitter CLI、curl、tar、C コンパイラ |

Java サーバーの要件は [nvim-jdtls](https://github.com/mfussenegger/nvim-jdtls#configuration)をご覧ください。プロジェクト自体は別の Java バージョンを対象にできます。Maven・Gradle プロジェクトは、単独の Java ファイルより充実したサポートがあります。

`:Mason` でインストール状況を確認できます。設定済みのツールを手動でインストールすることも可能です。

```vim
:MasonInstall basedpyright ruff powershell-editor-services jdtls lua-language-server debugpy stylua prettier tree-sitter-cli
:MasonInstall bash-language-server yaml-language-server terraform-ls azure-pipelines-language-server shfmt
```

言語サーバーをインストールしたら Neovim を再起動してください。PowerShell Editor Services には PowerShell の実行ファイルと Mason のサービススクリプトが必要です。jdtls がない場合は Java の通知が表示されます。

| キー | 言語サーバーの操作 |
| --- | --- |
| `gd` / `gD` | 定義 / 宣言 |
| `gi` / `gr` | 実装 / 参照 |
| `K` | ホバーのドキュメント |
| `F2` | シンボルの名前変更 |
| `Space c a` | ノーマルまたはビジュアルモードのコードアクション |
| `Space c d` | 現在の行の診断 |
| `]d` / `[d` | 次 / 前の診断 |
| `Space x x` | プロジェクトの診断表示を切り替え |
| `Space x X` | 現在のバッファの診断表示を切り替え |
| `Space x s` | シンボルパネルを切り替え |

これらは言語サーバーがファイルに接続されているときに使えます。`:checkhealth vim.lsp` でサーバーを確認し、`:messages` で起動エラーを確認してください。

整形は **手動** で、`Space c f` を押します。Python は Ruff、Lua は StyLua、JSON/YAML は Prettier、Bash は shfmt、Terraform は `terraform fmt` を使用します。他の言語は、利用可能な場合に接続済みの言語サーバーの整形機能を使用します。保存時の自動整形は行いません。`:ConformInfo` で現在のファイルに利用できる整形ツールを確認してください。

Java 専用の操作は、`Space j o` で import の整理、`Space j v` で変数の抽出、`Space j c` で定数の抽出です。同名のプロジェクトフォルダーでも、各 Java プロジェクトに専用のワークスペースキャッシュがあります。新しいキャッシュを初めて使う際、jdtls がプロジェクトを索引化する場合があります。

## Python のデバッグ

Python ファイルを開き、Mason で debugpy のインストール完了を確認してください。アダプターは Mason の debugpy インタープリターを使用します。アプリケーション用インタープリターについては、Neovim 起動前にプロジェクトの仮想環境を有効にするか、必要に応じてローカル設定で `require("dap-python").resolve_python` を指定してください。

| キー | 操作 |
| --- | --- |
| `F9` | ブレークポイントを切り替え |
| `F5` | デバッグを開始 / 続行 |
| `F10` | ステップオーバー |
| `F11` / `Shift+F11` | ステップイン / ステップアウト |
| `Space d r` | デバッグ REPL を開く |
| `Space d t` | セッションを終了 |

デバッガー UI はデバッガーとともに読み込まれ、起動または接続時に開き、セッション終了時に閉じます。求められた場合は Python の起動設定を選択してください。この構成は Python デバッグに対応しています。Java のデバッグには追加アダプターと設定が必要です。

## Git とプロジェクトターミナル

追加のレビューコマンドは、左右比較の `:CodeDiff`、ファイル履歴の
`:CodeDiff history %`、インライン変更表示の `:MiniDiffOverlay` です。
`:InclineToggle` は分割ウィンドウのファイル名表示を切り替え、`:Oil` は Neo-tree と併用できる
編集可能なディレクトリを開きます。`:AICopyPath` は相対パスとカーソル行をコピーします。
`:AICopyContext` は現在行を位置情報とコードブロック付きでコピーし、
行を選択して `:'<,'>AICopyContext` を実行すると範囲をコピーできます。
Web と Markdown の整形は prettierd、次に prettier を試します。Astro ではプロジェクトに
prettier-plugin-astro も必要です。整形は引き続き `Space c f` で手動実行します。
[更新メモ（英語）](nvim-code/UPGRADE_NOTES.md)も参照してください。

| キー | 操作 |
| --- | --- |
| `Space g g` | Neogit の状態を開く |
| `Space g c` | コミット画面を開く |
| `Space g p` / `Space g P` | push / pull |
| `Space g l` | Git 履歴を表示 |
| `Space g d` | 差分を開く |
| `Space g H` | 現在のファイルの履歴を表示 |
| `]h` / `[h` | 次 / 前の変更ハンク |
| `Space g h` | ハンクをプレビュー |
| `Space g s` / `Space g r` | 現在のハンクをステージ / リセット |
| `Space g b` | 現在の行の変更者を表示 |
| `Space t t` | プロジェクトルートのターミナルを切り替え |
| `Esc`, `Esc` | ターミナル入力モードを終了 |

ハンクのリセットは、そのハンクの変更を破棄します。push と pull は既存の Git 認証情報とリモート設定を使用します。この Neovim 設定は、Git の作者名やメールアドレスを設定しません。

ターミナルはプロジェクトルートで開きます。ルートは Git、Python プロジェクトファイル、Java ビルドファイル、PowerShell 解析設定、Obsidian 保管庫の目印から判定します。見つからない場合は現在の作業ディレクトリを使用します。

`Space a c` は Codex、`Space a C` は Claude Code を起動します。使用前に CLI をインストールしてサインインし、`PATH` からコマンドを実行できることを確認してください。

`:TerminalPanel` は下部のターミナルパネル、`:TerminalFloat` / `Space t f` はフローティングターミナルを開きます。`:TerminalNew` / `Space t N` は別のセッションを開始します。いずれも現在のプロジェクトルートを使います。

| キー | コマンド | 操作 |
| --- | --- | --- |
| `Space g G` | `:LazyGitFloat` | LazyGit を開く。`lazygit` が必要 |
| `Space g B` | `:GitBrowse` | 現在のファイルをリモート Git ホストで開く |
| `Space g L` | `:GitLogPicker` | コミットを確認 |
| `Space g F` | `:GitBranches` | ブランチを確認 |
| `Space g S` | `:GitStatusPicker` | 変更したファイルを確認 |
| `Space g R` | `:GitRebaseStatus` | Git の状態と最近のコミットグラフを表示 |
| `Space u .` | `:FloatScratch` | ローカルのメモを開く |

`:GitDiffPicker` は差分、`:GitLogLine` は現在の行の履歴、`:GitBlame` は行の作者情報を表示します。`GitRebaseStatus` は情報を表示するコマンドです。リベースは Neogit、LazyGit、Git コマンドで行ってください。メモはローカルに保存されます。

## プロジェクトワークスペース

`Space p w` または `:Workspace` で最近使ったプロジェクトを選べます。新しい
プロジェクトは **Open a folder...** を選ぶか、`:WorkspaceOpen` にフォルダーのパスを
指定して追加します。各ワークスペースのタブはプロジェクトフォルダーを作業ディレクトリ
として使います。プロジェクトを切り替えても、既存のタブや未保存の編集内容、実行中の
ターミナルは保持されます。

プロジェクトの切り替え時や通常の終了時に、ファイルタブ、分割ウィンドウの配置、
アクティブなファイル、カーソル位置、バッファ一覧にあるほかのファイルを保存します。
任意のタイミングで保存するには `:WorkspaceSave` を使います。プロジェクトのタブが
開いていなければ、選択時に保存済みの配置を復元します。ファイルのパスと配置は
コーディングプロファイルのローカル状態ディレクトリに保存されます。未保存のテキスト、
ターミナルセッション、プラグインのウィンドウは実行中の Neovim セッションに残ります。

## AI セッションのワークスペース

`Space a s` または `:AISessions` で、全プロジェクトの Codex と Claude の
セッションを一覧表示します。フォルダー、名前、状態、取得できたトークン数を確認できます。
**Focus** は選択したセッションを表示し、**Rename** は表示名を変更し、**Close** は
確認後にそのプロセスを終了します。表示名は現在の Neovim セッションに適用されます。

`:CodexPrompt` と `:ClaudePrompt` は現在のプロジェクトの下部に各 CLI を開きます。`:Codex_Prompt` と `:Claude_Prompt` は対話用の別名です。`Esc` を2回押してから `:AIHide` を実行するとプロセスを動かしたまま隠せます。元のコマンドで再表示し、`:AIStop` で選択中のプロセスを停止します。Neovim を終了するとプロセスも終了します。Node.js があれば応答後にパネルが再表示され、別タブでは通知されます。ステータス行は Codex のセッション累計 **Session total**（応答後に更新）と Claude の現在の入力コンテキスト **Input context** を表示し、取得できない場合は `—` を表示します。利用枠ではありません。Claude パネルでは独自のステータス行が一時的に置き換わります。この Codex パネルではプロセス固有のフックがグローバルの `notify` 設定を置き換え、他のセッションには影響しません。

外部の [Codex CLI](https://learn.chatgpt.com/docs/codex/cli) または [Claude Code](https://code.claude.com/docs/en/setup) をインストールし、それぞれの案内に従ってサインインしてください。Neovim を起動するターミナルで `codex --version` と `claude --version` を確認します。`Space a c` と `Space a C` は、それぞれ Codex と Claude のパネルを開きます。次のコマンドは、1 つ以上のセッションを含む専用の **Neovim タブページ** を作成します。

| コマンド | 操作 |
| --- | --- |
| `:Codex` / `:Claude` | CLI セッションを 1 つ開く |
| `:Codex 8` / `:Claude 8` | 独立したセッションを 8 個開く |
| `:Codex1` から `:Codex8` | 指定数の Codex セッションを開く |
| `:Claude1` から `:Claude8` | 指定数の Claude セッションを開く |
| `:CodexEnd` / `:ClaudeEnd` | Codex / Claude のワークスペースタブをすべて閉じる |

個数は 1 から 8 の整数です。`:Codex_8`、`:Claude_8`、`:Codex_End`、`:Claude_End` は対話的なコマンドラインの略記です。スクリプトやキーマッピングでは、アンダースコアのない形式を使ってください。

コードは元のタブに残ります。AI タブでは Bufferline がファイルタブを非表示にするため、セッションに集中できます。1 セッションはタブ全体、2 セッションは縦に配置し、3 から 8 セッションは 2 列に配置します。各セッションは現在のプロジェクトルートで開始します。多数のセッションではターミナルを大きくしてください。

`gt` と `gT` で Neovim のタブを切り替えます。ノーマルモードの `Ctrl+H` / `Ctrl+J` / `Ctrl+K` / `Ctrl+L` で分割間を移動し、`i` でターミナル入力に入ります。Esc を 2 回押すとノーマルモードに戻ります。

`:CodexEnd` は Codex の全ワークスペースタブ、`:ClaudeEnd` は Claude の全ワークスペースタブを閉じます。元のコードタブが開いていれば、どちらもそこへ戻ります。セッションを閉じると、そのプロセスが終了します。サインイン、権限、アカウントの使用量は各 CLI が管理します。

起動済みのセッションを選択したり、大きく表示したりするには次のコマンドを使います。

| コマンド | 操作 |
| --- | --- |
| `:CT1` から `:CT8` | Codex セッションを選択 |
| `:CCT1` から `:CCT8` | Claude セッションを選択 |
| `:MC1` から `:MC8` | Codex セッションを拡大 |
| `:MCC1` から `:MCC8` | Claude セッションを拡大 |
| `:UC` | 拡大表示を閉じてグリッドへ戻る |

拡大表示には同じターミナルバッファを使うため、プロセスは動き続け、分割レイアウトも維持されます。これらのコマンドは新しいセッションを起動しません。小文字の別名 `:ct2`、`:mc2`、`:uc` は対話入力で使えます。スクリプトでは大文字のコマンド名を使ってください。`i` でターミナル入力に入ります。

`:CodexVoice` と `:ClaudeVoice` はそれぞれ別のセッションを開き、音声または音声入力の案内を表示します。`:VoiceHelp` は案内のみ表示します。対応する Codex CLI では `F8` と `/voice settings` を使えます。[OpenAI 公式ドキュメント](https://learn.chatgpt.com/docs/changelog)をご覧ください。Claude ターミナルで Windows の音声入力を使うには、入力モードにして `Win+H` を押します。

AI タブだけが残っている場合は、`:CodexEnd` または `:ClaudeEnd` の前に `:tabnew` で別のタブを開いてください。閉じる操作に失敗しても、再試行できます。

## Azure とクラウドツール

Azure CLI、PowerShell Az、Terraform CLI、Bicep 言語サーバーを追加する場合は、[Windows クラウド設定ガイド](nvim-code/SETUP-CLOUD-TOOLS.ja.md)に従ってください。設定済みの Bash、YAML、Terraform、Azure Pipelines のサーバーは Mason が管理します。

| キー | コマンド | 操作 |
| --- | --- | --- |
| `Space z t` | `:AzureTerminal` | プロジェクトターミナルを開く |
| `Space z l` | `:AzureLogin` | `az login` を実行 |
| `Space z a` | `:AzureAccount` | 現在の Azure アカウントを表示 |
| `Space z g` | `:AzureGroups` | リソースグループを一覧表示 |
| `Space z r` | `:AzureResources` | リソースを一覧表示 |
| `Space z p` | `:AzurePowerShell` | PowerShell 7 を開き、インストール済みなら Az を読み込む |

アカウントとリソースのコマンドは、現在の Azure サインイン状態を使用します。Az がない場合、`:AzurePowerShell` はインストールコマンドを表示します。そのターミナルで `Connect-AzAccount` を使い、Azure PowerShell にサインインしてください。

Bicep は通常の LSP ショートカットで、診断、補完、ホバー、定義、参照、名前変更、コードアクションを操作します。`bicep-ls` のインストール後は Neovim を再起動してください。`.bicepparam` は Bicep パラメーターファイルの種類を使用します。Bicep CLI（`bicep` または `az bicep`）と言語サーバー（`bicep-ls`）は別のツールです。

Azure Pipelines LSP には、`azure-pipelines.yml` または `azure-pipelines.yaml` を含むワークスペースが必要です。Microsoft のスキーマパターンは `Azure-Pipelines/` と `Pipelines/` 内のテンプレートも対象にします。一般的な YAML は yamlls を使用します。Terraform の `.tf` と `.tfvars` は terraform-ls を使い、整形には Terraform CLI が必要です。Bash サポートは `sh` または `bash` と判定されたシェルファイルに適用されます。

プロジェクト判定は `bicepconfig.json`、パイプラインファイル、`.terraform`、`main.tf` も認識します。Azure Functions のデバッグは任意の追加機能で、.NET デバッグアダプターと関連ツールが必要です。

## CSV・TSV の表

`.csv` または `.tsv` を開くと、csvview.nvim が枠線付きの整列した表を表示し、固定ヘッダーを自動判定します。CSV はコンマ、TSV はタブを区切りに使用します。`#` または `//` で始まる行はコメントとして扱います。

`Space c v` / `:CsvViewToggle` で表示を切り替えます。`:CsvViewEnable`、`:CsvViewDisable`、`:CsvViewInfo` は有効化、無効化、情報確認に使います。例：

```vim
:CsvViewEnable delimiter=; header_lnum=1
```

表表示中も通常どおり編集できます。Tab と `Shift+Tab` の動作は変わりません。

## 画像・PDF のプレビュー

対応ファイルをエクスプローラーで開くか、`:edit` または `:ImagePreview path/to/image.jpg` を使います。引数がない場合、`:ImagePreview` は現在のファイルを使用します。スペースを含むパスはファイル名補完を使ってください。コマンドはシェルの引用符なしでパス全体を受け付けます。

各プレビューは、ファイル名を付けた別の **WezTerm タブ** で開きます。前のプレビューは開いたままです。Neovim は画像や PDF をバイナリテキストとして表示せず、元のコードバッファに戻ります。

| 形式 | 表示方法 |
| --- | --- |
| PNG、JPG/JPEG、GIF | `wezterm imgcat` で直接表示 |
| WebP、AVIF、SVG、BMP、TIF/TIFF | ImageMagick で一時 PNG に変換 |
| PDF | ImageMagick で 1 ページ目を一時 PNG に変換 |

Neovim は WezTerm 内で実行し、`PATH` に `wezterm.exe` があり、ターミナルから `WEZTERM_PANE` を継承している必要があります。追加形式には [ImageMagick](https://imagemagick.org/script/download.php#windows) が必要です。PDF の読み込みには Ghostscript と、PDF 変換を許可するローカルの ImageMagick ポリシーが必要な場合があります。変換失敗は通知に表示されます。

`:ImagePreviewClose` は最新のプレビューを閉じ、`:ImagePreviewCloseAll` はこの Neovim プロセスが作成した全プレビューを閉じます。WezTerm のタブを閉じるボタンや `Ctrl+Shift+W` でも個別に閉じられます。Neovim 終了時にはプレビューペインと一時ファイルを片付けます。表示処理は Windows コマンドプロンプト（`cmd.exe`）で実行します。

## Markdown と Obsidian

Markdown ファイルを開くと表示機能が読み込まれます。`Space m r` で切り替えます。コードブロックと見出しの背景は透明なため、WezTerm の壁紙が見えます。

Obsidian は任意で、`:Obsidian` コマンドまたはショートカットで読み込みます。保管庫のパスは次の順で選択します。

1. プラグイン読み込み前に指定した `vim.g.nvim_obsidian_vault`。
2. `OBSIDIAN_VAULT` 環境変数。
3. 現在のユーザーに合わせて展開した `~/Documents/Obsidian`。

Neovim 起動前の PowerShell セッションで、既存の保管庫を指定してください。

```powershell
$env:OBSIDIAN_VAULT = Join-Path $HOME 'Documents\Obsidian'
nvim
```

永続的なローカル設定には、Windows のユーザー環境変数、または次のコマンドを使います。

```powershell
[Environment]::SetEnvironmentVariable('OBSIDIAN_VAULT', (Join-Path $HOME 'Documents\Obsidian'), 'User')
```

永続的な環境変数を変更したら WezTerm を再起動してください。これらはローカルのマシン設定なので、共有する Lua ファイルに追加する必要はありません。

| キー | 操作 |
| --- | --- |
| `Space o q` | ノートを素早く切り替え |
| `Space o s` | 保管庫を検索 |
| `Space o n` | ノートを作成 |
| `Space o t` | 今日のデイリーノートを開く |
| `Space o b` | バックリンクを表示 |
| `Space o c` | 保管庫とプラグイン設定を確認 |

一度 `:Obsidian` を実行して連携機能を読み込み、設定した保管庫のノートを開いてください。ノートとタグの補完は、プラグイン内蔵の言語サーバーと Blink を使用します。Markdown 表示は保管庫の外でも動作します。

`Space m p` で Markdown と Mermaid のブラウザープレビューを切り替えます。
`:MarkdownPreview`、`:MarkdownPreviewStop`、`:MarkdownPreviewToggle` も使えます。
`markdown-preview.nvim` のビルドでプレビュー用アプリをダウンロードするため、完了まで待ってください。
失敗時は `:Lazy` と `:messages`、ブラウザーを確認し、プラグインを再ビルドしてください。
`Space m r` は従来どおりエディター内の Markdown 表示を切り替えます。

## 日本語学習プロファイル

任意の `nvim-jp/` は、日本語の作文と学習用の独立した設定です。
[プロファイルガイド（英語）](NeovimProfiles/README.md)にインストールと PowerShell ランチャーの手順があります。
対話的な `nvim` を引数なしで実行すると選択メニューが出ます。`nvim-code` と `nvim-jp` は直接起動します。
ファイル引数、headless、入出力のリダイレクト、CI ではメニューを省略し Coding を使います。
スクリプトは `nvim-code` でメニューなしにコーディング用を起動できます。`nvim.exe` は `NVIM_APPNAME` に従い、未設定なら既定の `nvim` を使います。

`:JPSetup` で既存の Obsidian 保管庫を確認した後、`:JPToday`、`:JPWriting`、`:JPVocabAdd` を使います。
単語検索、自己評価式クイズ、仮名表、小学一年生の漢字 80 字、練習、作文の進捗、確認後に送る任意の Anki カードを備えます。
`:JPHelp` に `Space j` のキー一覧があります。`Space j R` / `:JPMarkdownToggle` でエディター内の Markdown 表示を切り替えます。

`NVIM_APPNAME=nvim-jp` によりプラグイン、パーサー、undo 履歴、学習ログを分離します。
保管庫と Anki の個人設定は Git が無視する `jp-settings.json` に保存します。
プラグインキャッシュはローカルに作成します。保管庫の設定後にプロファイルを再起動してください。
両プロファイルで Neovim 0.12 以降を使用します。[日本語学習ヘルプ（英語）](nvim-jp/JP-HELP.md)も参照してください。

日本語学習ダッシュボードで **S** を押すか `:JapaneseStudyQueue` を実行すると、
復習期限のカードと以前間違えた練習問題を短時間で見直し、レッスンを再開できます。

`:JapaneseStudyBackup` で進捗と学習カードをエクスポートし、`:JapaneseStudyRestore` で内容を確認して復元できます。

## WezTerm と壁紙

付属の壁紙の出典は[画像クレジット](nvim-code/backgrounds/CREDITS.ja.md)に記載されています。

補助設定を `$HOME\.wezterm.lua` に配置してください。WezTerm は Tokyo Night の配色を使い、Neovim の使用中は暗くした壁紙を表示します。Neovim 終了時、または選択画像が見つからない場合は通常のターミナル表示に戻ります。ターミナルウィンドウは不透明です。

| キーまたはコマンド | 操作 |
| --- | --- |
| `Space u b` / `:BackgroundPick` | 画像を選択 |
| `Space u B` / `:BackgroundFolder` | Windows エクスプローラーで画像フォルダーを開く |
| `Ctrl+Tab` / `Ctrl+Shift+Tab` | Neovim 使用中はバッファ、それ以外はターミナルタブを切り替え |
| `Alt+Enter` | WezTerm の全画面を切り替え |
| `Ctrl+Shift+L` | WezTerm のデバッグ表示を開く |

`Space u b` で壁紙マネージャーを開きます。既定では起動時にランダム選択し、
Settings の Manual で画像を固定できます。[壁紙ガイド](nvim-code/backgrounds/README.ja.md#壁紙を選ぶ)に
フォルダー参照、お気に入り、起動モード、対応形式、独自フォルダーの手順があります。
WezTerm は約 1 秒ごとに選択を確認します。両方のアプリケーションに同じ `NVIM_BACKGROUND_DIR`
が必要です。`XDG_CONFIG_HOME` と `NVIM_APPNAME` も既定の画像フォルダーに影響します。

## カスタマイズとプライバシー

Neovim は `stdpath()` で設定、データ、キャッシュのパスを解決します。実際の場所をエディターで確認できます。

```vim
:lua print(vim.fn.stdpath("config"))
:lua print(vim.fn.stdpath("data"))
:lua print(vim.fn.stdpath("cache"))
```

新しいローカルパスには `vim.fn.expand("~/...")`、`vim.fs.joinpath()`、環境変数を使ってください。PowerShell の検出には `PATH`、`ProgramFiles`、`SystemRoot` を使い、固定ドライブやユーザー名は不要です。

基本設定は `nvim-code/lua/config/options.lua`、編集ショートカットは `nvim-code/lua/config/keymaps.lua`、プラグイン設定は `nvim-code/lua/plugins/` にあります。WezTerm の外観、壁紙の明るさ、ターミナルのショートカットは `WezTerminal-Config/.wezterm.lua` で設定します。すべてのアイコンを表示するには、ローカルにインストールした Nerd Font を WezTerm で選んでください。

壁紙を選ぶと相対画像パスを含むローカル選択ファイルが作成されます。Git は選択、ログ、セッション、エディターの一時ファイル、ローカル検証バックアップを無視します。`.env`、`.terraform/`、Terraform の状態・プランファイル、クラッシュログも無視します。非公開の保管庫パスや認証情報はローカル設定に保存してください。

除外規則は未追跡のファイルに適用されます。すでに Git が追跡するファイルは削除せず、手動で作成した ZIP の内容も除外しません。共有ファイル、特に以前の非公開パスを含む可能性があるアーカイブやバックアップを確認してください。

ファイル名、プロジェクト名、最近使ったファイル、バッファのパスはエディターに表示されます。スクリーンショットや画面を共有する際は、この点に注意してください。

コミットの作者名とメールアドレスは Git が管理します。リポジトリ履歴の情報を確認するには次を実行します。

```powershell
git log --all --format='%h %an <%ae>'
```

今後のコミットに公開用の別名と GitHub の noreply アドレスを使用したい場合は、このリポジトリに設定します。2 つのプレースホルダーを自分の値に置き換えてください。

```powershell
git config user.name 'YOUR_PUBLIC_ALIAS'
git config user.email 'YOUR_GITHUB_NOREPLY_EMAIL'
```

実際の noreply アドレスは GitHub のメール設定からコピーしてください。[GitHub のコミット用メールアドレスの説明](https://docs.github.com/en/account-and-profile/setting-up-and-managing-your-personal-account-on-github/managing-email-preferences/setting-your-commit-email-address)をご覧ください。変更は今後のコミットに適用されます。履歴を書き換えない限り、既存のコミットの作者・コミッター情報は変わりません。

## プラグイン管理

`:Lazy` でプラグインの状態を確認します。`:Lazy restore` は `lazy-lock.json` に記録されたバージョンに戻します。`:Lazy update` は新しいバージョンをインストールし、ロックファイルを変更する場合があります。設定を共有する際はロックファイルを保持してください。記録のないプラグインは最初に必要になったときにインストールされます。

`:Mason` で言語ツールを確認し、`:MasonUpdate` でレジストリを更新、`:MasonInstall` でパッケージをインストールします。Mason の tool-installer は設定済みの整形ツール、debugpy、Tree-sitter CLI も自動で要求します。

コンパイラが利用できれば、パーサーを明示的にインストールできます。

```vim
:TSInstall bash bicep csv hcl java json lua markdown markdown_inline powershell python query regex terraform toml tsv vim vimdoc yaml
:TSUpdate
```

`TSInstall` は指定パーサーを追加し、`TSUpdate` はプラグイン更新後にインストール済みのパーサーを更新します。強調表示が有効にならない場合はファイルを開き直してください。

## トラブルシューティング

| 症状 | 確認する内容 |
| --- | --- |
| 設定が変わらない | `stdpath("config")` を表示し、二重の `nvim-code/nvim-code` フォルダーや環境変数の上書きを確認。 |
| プラグインのインストール失敗 | Git、ネットワーク、`:Lazy`、`:messages` を確認。 |
| ファイル選択やテキスト検索の失敗 | Neovim を起動するターミナルで `fzf --version` と `rg --version` を確認。 |
| アイコンが四角になる | WezTerm に Nerd Font を設定。 |
| 構文の強調表示がない | `:checkhealth nvim-treesitter` を実行し、CLI・コンパイラを確認後、`:TSInstall` を実行してファイルを開き直す。 |
| Python の診断がない | `:Mason` の BasedPyright/Ruff を確認し、インストール後に再起動してプロジェクト環境を有効にする。 |
| PowerShell LSP が無効 | PowerShell Editor Services をインストールし、`pwsh`/`powershell.exe` を確認後、Neovim を再起動。 |
| Java サーバーが起動しない | JDK・Python のバージョン、`:Mason` の jdtls、プラグイン読み込み後の `:JdtShowLogs` を確認。 |
| 整形キーが動作しない | `:ConformInfo` を確認し、整形ツールをインストールして `PATH` を確認。 |
| デバッグ失敗 | `:Mason` の debugpy、アプリ用インタープリター、デバッグ REPL のメッセージを確認。 |
| Obsidian にワークスペースがない | `OBSIDIAN_VAULT` に既存の保管庫を指定し、Neovim を再起動。 |
| 壁紙がない | `$HOME\.wezterm.lua`、画像フォルダー、選択ファイル、両プロセスの `NVIM_BACKGROUND_DIR` を確認。 |
| `Ctrl+Tab` がターミナルタブを切り替える | WezTerm 内で Neovim を再起動し、`Space b n/p` と補助設定の読み込みを確認。 |
| グラフィック表示の失敗 | ローカルの WezTerm 設定で `config.front_end = "OpenGL"` を試す。 |
| AI セッションの失敗 | PATH 内の CLI、1 から 8 の整数を確認し、分割数が多い場合はターミナルを大きくする。 |
| 選択・拡大する AI セッションがない | 先にワークスペースを開き、存在するセッション番号を選ぶ。`:UC` でグリッドに戻す。 |
| LazyGit が開かない | Neovim を起動するターミナルで `lazygit --version` を確認。 |
| スクリプトで AI のアンダースコア略記が失敗 | `Codex8`、`Claude8`、`CodexEnd`、`ClaudeEnd` を使う。アンダースコア付きは対話用の略記。 |
| Bicep LSP がない | PATH 内の `bicep-ls` を確認して再起動。Bicep CLI だけでは不足。 |
| Terraform 整形の失敗 | `terraform version` を確認。Mason の言語サーバーとは別に必要。 |
| Azure ショートカットの失敗 | `az version`、認証・アカウント、`AzurePowerShell` 用の PowerShell 7/Az を確認。 |
| 画像プレビューの失敗 | WezTerm 内で Neovim を実行し、PATH 内の `wezterm` と `:messages` を確認。 |
| 画像・PDF 変換の失敗 | `magick -version` を確認。PDF は Ghostscript と適切なポリシーも必要な場合がある。 |

外部プログラムがない場合は Neovim が通知します。見逃した通知は `:messages` または `Space u n` で確認できます。

## 設定の検証

リポジトリのフォルダーで PowerShell から次を実行してください。プラグインをインストールせず、使用中の Neovim 設定も変更しません。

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

最初のコマンドは Lua の構文、ドキュメントのリンク、ショートカットを確認します。また、Windows のサンプルプロファイルでのパス処理、壁紙選択、デバッガー読み込み、Obsidian 設定、パーサーインストールの再試行、Java キャッシュ、クラウドツール、AI セッション、プレビューコマンドも検証します。

これらはプラグインの動作を模擬する確認です。対話的な機能は通常の Neovim セッションでも試してください。最後のコマンドは WezTerm 設定を読み込み、キーバインドを表示します。

追加のコマンドは、独立したテスト保管庫で日本語ノートの作成と既存内容の保持を確認し、PowerShell の引数、プロファイル分離、環境変数の復元、CI 起動も検証します。現在のシェルにランチャーを登録しません。

セットアップの検証では、一時プロファイルフォルダーでプレビュー、インストール、更新、復元を試します。
画像の検証では、同梱の PNG と JPEG の形式と基本的な整合性を確認します。

ドキュメントを変更したら `tools/verify-docs.lua` でローカルリンク、翻訳の見出しと表の網羅性、
ショートカットとコマンドの正確な表記、共通コード例、画像の操作案内を確認します。英語と翻訳を一緒に
更新してください。壁紙の詳しい手順は `nvim-code/backgrounds/README*.md` にまとめ、ほかのガイドから
リンクします。英語のみのプロファイルページへのリンクには英語であることを明記します。
この検証では翻訳の自然さを評価せず、外部 URL にもアクセスしません。
