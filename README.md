# dotfiles

## インストール

### 必要なもの

- Git
- cURL
- zsh
- unzip

```bash
git clone git@github.com:papix/dotfiles.git ~/.ghq/github.com/papix/dotfiles
cd ~/.ghq/github.com/papix/dotfiles
bash setup.sh --doctor
bash setup.sh --dry-run
bash setup.sh
```

`setup.sh` は macOS / Linux で zsh が利用可能な場合、対話環境でデフォルトシェルを zsh に変更します（失敗時は警告して継続）。Homebrew パッケージは `Brewfile` / `Brewfile.<os>` / `Brewfile.minimal*` を使って `brew bundle` で適用します。

### セットアッププロファイル

- `full` (デフォルト): 開発ツール一式をインストール
- `minimal`: 最小構成のみをインストール

```bash
# 最小構成
./setup.sh --profile=minimal
```

### 環境変数

| 変数 | 説明 |
|------|------|
| `ALLOW_HOMEBREW_INSTALL=1` | Homebrew 公式インストーラの実行を許可（Linux） |
| `DISABLE_AUTO_TMUX=1` | Linux の tmux 自動起動を無効化 |
| `DOTFILES_ENABLE_NPM_TOKEN_FROM_GH=1` | `NPM_TOKEN` 未設定時に `gh auth token` を npm token として使う |
| `DOTFILES_CLAUDE_ARGS` | `work` が起動する `claude` へ渡す追加引数 |
| `DOTFILES_CODEX_ARGS` | `work` が起動する `codex` へ渡す追加引数 |

### Secrets

秘密情報の本体は OS 側の secret manager などで管理し、平文 secret を Git に入れないでください。PC 固有の設定や secret 参照は `~/.zshenv.local` / `~/.zshrc.local` などの gitignore 対象ファイルに置きます。用途別の置き場所と権限確認は [local / secret ファイルを管理する](docs/how-to/manage-local-secrets.md) を参照してください。

`backup-local-files` は local 設定の復元用 archive を `${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/local-backups/` に作成します。既定では secret 候補の内容を保存しません。復元性を優先する場合だけ `backup-local-files --include-secrets` を明示してください。

GitHub CLI のトークンを npm token として使う場合は、`DOTFILES_ENABLE_NPM_TOKEN_FROM_GH=1` を設定したときだけ `gh auth token` から安全な権限で `XDG_CACHE_HOME` 配下にキャッシュします。

### Git hooks

- `setup.sh` は `push.default=nothing` と `core.hooksPath=${XDG_CONFIG_HOME:-$HOME/.config}/git/hooks` を global Git config に設定します。既存の global `core.hooksPath` が別値の場合は `dotfiles.previousHooksPath` に退避し、global dispatcher から chain します。
- global `pre-push`: `refs/heads/main` / `refs/heads/master` / `refs/heads/develop` への push を拒否します。delete push は対象外です。必要な場合だけ `VIBE_ALLOW_PROTECTED_PUSH=1 git push ...` で明示許可できます。
- global hook は `${GIT_DIR}/hooks/pre-push` などの repo-local hook が存在し、自分自身でない場合に chain します。ただし repo-local `core.hooksPath` は global 設定を上書きするため、`.githooks` などを使うリポジトリでは global hook は実行されません。
- `pre-commit`: `${XDG_CONFIG_HOME:-$HOME/.config}/gitleaks/gitleaks.local.toml` がある場合は staged 変更を `gitleaks` で検査し、その後 `prek` に委譲します。`.pre-commit-config.yaml` があるリポジトリで設定済み hook を実行し、このリポジトリでは `lint-shell` と `gitleaks protect --staged` を実行します。
- `pre-push`: push 対象コミットに対して `gitleaks` を実行し、その後 `prek` に委譲します。`.pre-commit-config.yaml` / `prek.toml` がないリポジトリでは従来通り push 対象コミットの `gitleaks` だけを実行します。このリポジトリでは `bash test/run.sh`、`bash bin/lint-shell`、`shfmt -d`、`actionlint`、working tree / history の `gitleaks detect` を実行し、GitHub Actions CI 相当の検証を push 前に止めます。
- `gitleaks.local.toml` は gitleaks 公式の自動読み込み先ではなく、dotfiles の hook が読む XDG 準拠のローカル rules fragment です。デフォルトでは `${HOME}/.ghq/github.com/papix` と `${HOME}/.worktrees/github.com/papix` 配下だけで、標準設定またはリポジトリの `.gitleaks.toml` にローカルルールを追加した一時 config を生成して実行します。
- GitHub Actions の `CI` でも `secret-scan` ジョブが `gitleaks` を実行します。
- 既存リポジトリに適用する場合は、各リポジトリで `git init` を実行してください。
- `prek` の hook は `SKIP=lint-shell,gitleaks git commit -m 'message'` や `SKIP=test-run,actionlint git push` のように個別スキップできます。pre-push の push 範囲 scan だけを一時的にスキップする場合は `SKIP=gitleaks git push`、CI 相当の secret scan だけをスキップする場合は `SKIP=gitleaks-working-tree,gitleaks-history git push` を使います。

## 便利コマンド

- `vless <file...>`: nvim の閲覧専用モードで開き、外部更新時は自動で再読込します。
- `iterm-notify [message...]`: iTerm2 の OSC 9 通知を送ります。SSH + tmux 経由でも通知でき、非アクティブな tmux window で実行した場合は window list に通知印を残します。
- `backup-local-files [--include-secrets] [--dry-run]`: local 設定の復元用 archive を作ります。`--list <archive>` で中身を確認できます。
- `work`: tmux 内で、Claude / Codex / shell の作業レイアウトを開きます。`~/.local/bin/work` に配置される script でも利用できます。
- `wt`: git worktree を明示的に作成・表示・削除します。`wt new` は名前省略時に `worktree-YYYYmmdd-HHMMSS` 形式で自動命名します。`wt where` は現在の worktree 種別・branch・path を表示し、`wt done` は clean な linked worktree を削除して安全に消せる branch だけ `git branch -d` で片付けます。`wt new --copy-local-env` は ignored な `.env.local` / `.env.*.local` と、`.worktreeinclude` / `${XDG_CONFIG_HOME:-$HOME/.config}/wt/include` で allowlist した ignored なファイルを新規 worktree にコピーします。`wt open` / `wt remove` は引数なしで peco 選択できます。`wt doctor` は既定で現在の repository に絞って cleanup 候補を表示し、`--all-repos` で管理下 worktree を横断表示します。`~/.local/bin/wt` に配置される script なので、Claude / Codex などの非対話 shell からも利用できます。script 実行時は対象 worktree path を出力します。`setup.sh` は `bin/*` の実行可能ファイルだけを `~/.local/bin` にリンクし、内部 helper の `bin/lib` はリンクしません。`wt` は repo 側の `bin/lib/wt` を読むため、単体コピーではなく symlink 経由で利用してください。
- `Ctrl+B`: 現在の Git リポジトリの `[branch]` / `[worktree]` を peco で選び、現在の shell で切り替えます。

## 破壊的変更 (Breaking Changes)

### v2.0 (2025-12)

- **HackGen フォントのインストールがオプション化**: デフォルトではインストールされません。`--with-hackgen` オプションを指定してください。
- **Homebrew 自動インストールがオプション化**: Homebrew が未インストールの場合、デフォルトではスキップされます。`--allow-homebrew-install` オプションを指定してください。
- **`ALLOW_UNVERIFIED_DOWNLOAD` 環境変数の廃止**: HackGen はバージョン固定 + 埋め込みチェックサムで検証するため、この環境変数は無視されます。

### 新しい使用例

```bash
# 通常実行（オプション機能はスキップ）
./setup.sh

# まず診断だけ確認
./setup.sh --doctor

# 実行前に適用内容を確認
./setup.sh --dry-run

# HackGen フォントをインストール
./setup.sh --with-hackgen

# Homebrew 自動インストールを許可
./setup.sh --allow-homebrew-install

# 最小構成を適用
./setup.sh --profile=minimal

# 両方有効
./setup.sh --allow-homebrew-install --with-hackgen
```

## 謝辞

- https://github.com/masawada/dotfiles/
