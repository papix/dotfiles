# local / secret ファイルを管理する

このリポジトリでは、平文 secret を Git に入れません。PC ごとの差分は local file に寄せ、secret 本体は OS 側の secret manager、1Password、pass などに保存します。漏洩が疑われる場合は、Git から消すより先に revoke / rotate してください。

## 置き場所を選ぶ

| 用途 | 置き場所 | 補足 |
|------|----------|------|
| PC 固有の非 secret | `~/.zshrc.local` | alias、PATH、プロキシなど。対話 shell 用。 |
| 起動初期に必要な軽量 export | `~/.zshenv.local` | 全 zsh 起動で読まれるため、重い処理を書かない。 |
| repo / worktree 固有 | `.env.local`, `.env.*.local` | Git では ignore する。`wt new --copy-local-env` で新規 worktree にコピーできる。 |
| worktree へコピーしたい追加ファイル | `.worktreeinclude`, `${XDG_CONFIG_HOME:-$HOME/.config}/wt/include` | PC 固有の allowlist。共有したい pattern は別途 tracked example を検討する。 |
| secret 本体 | OS secret manager、1Password、pass など | local file には参照や wrapper など最小限の glue だけ置く。 |
| Git に載せたい暗号化ファイル | SOPS / age など | 必要になったときだけ導入する。今回の dotfiles では必須化しない。 |

## local file をバックアップする

`backup-local-files` は、Git で管理しない local 設定を復元できるように archive を作ります。出力先は `${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/local-backups/` です。backup directory は `700`、archive は `600` になります。

既定では secret 候補の内容を保存しません。archive には manifest と、repo 直下の `.worktreeinclude` が通常ファイルの場合だけ含めます。

```bash
backup-local-files
backup-local-files --dry-run
backup-local-files --list ~/.local/state/dotfiles/local-backups/local-files-YYYYmmdd-HHMMSS.tar.gz
```

復元性を優先して secret 候補も保存したい場合だけ、明示的に `--include-secrets` を使います。対象には `~/.zshenv.local` / `~/.zshrc.local`、repo 内の ignored/untracked な `.env*` / `*.local`、`${XDG_CONFIG_HOME:-$HOME/.config}/wt/include`、`${XDG_CONFIG_HOME:-$HOME/.config}/gitleaks/gitleaks.local.toml` が含まれます。

```bash
backup-local-files --include-secrets
```

自動 restore はありません。復元時は `backup-local-files --list <archive>` で確認し、temp directory に展開してから必要なファイルだけ手動で戻してください。

```bash
tmpdir="$(mktemp -d)"
tar -xzf ~/.local/state/dotfiles/local-backups/local-files-YYYYmmdd-HHMMSS.tar.gz -C "$tmpdir"
```

`.worktreeinclude` と `${XDG_CONFIG_HOME:-$HOME/.config}/wt/include` は repo-relative pattern だけを扱います。絶対 path、`..`、tracked file、gitignore されていない file は除外されます。symlink はリンク自体だけを保存し、リンク先の内容は追跡しません。

## `~/.zshenv.local` の注意点

`~/.zshenv.local` はすべての zsh 起動で読まれます。非対話 shell、補完、スクリプト実行でも評価されるため、遅い処理や対話を要求する処理を書くと shell 全体が不安定になります。

避ける例:

```zsh
export API_TOKEN="$(op read 'op://Private/example/token')"
```

代わりに、次のいずれかを使ってください。

- `~/.zshrc.local` で対話 shell のときだけ secret manager を呼ぶ。
- 明示 wrapper で `op run` / `op read` を実行する。
- 権限 `600` の cache file を作り、短時間だけ再利用する。

例:

```zsh
# ~/.zshrc.local
alias npm-with-token='op run --env-file ~/.config/op/npm.env -- npm'
```

## local file の権限

secret や secret 参照を含む local file は、自分以外が読めない権限にします。

```bash
chmod 600 ~/.zshenv.local
chmod 600 ~/.zshrc.local
chmod 600 "${XDG_CONFIG_HOME:-$HOME/.config}/wt/include"
chmod 600 "${XDG_CONFIG_HOME:-$HOME/.config}/gitleaks/gitleaks.local.toml"
```

`setup.sh --doctor` はこれらの候補を確認し、group / other permission bit がある通常ファイルを警告します。警告は修正を促すためのもので、doctor 自体は失敗しません。

```bash
bash setup.sh --doctor
bash setup.sh --doctor --json
```

## worktree に local env をコピーする

`wt new --copy-local-env` は ignored かつ untracked な `.env.local` / `.env.*.local` を新規 worktree にコピーします。`.worktreeinclude` または `${XDG_CONFIG_HOME:-$HOME/.config}/wt/include` に書いた ignored file も allowlist として扱います。

```bash
wt new --copy-local-env feature/example
```

このコピーは新規 worktree 作成時だけ行われます。tracked file、symlink、既存 target file はスキップされます。

## 非対話 shell と Git hooks の環境初期化

`env-paths.sh` は XDG defaults、anyenv/mise shims、`~/.local/bin` の PATH 初期化だけを担当します。`env-common.sh` は `env-paths.sh` を読み込んだうえで、`DOTFILES_ENABLE_NPM_TOKEN_FROM_GH=1` のときだけ npm token cache を扱います。

Husky の `init.sh` は `env-paths.sh` だけを読みます。Git hooks 内では `NPM_TOKEN` を増やしません。

## 漏洩したとき

既に漏れた secret は、ファイル削除や履歴修正だけでは無効化されません。先に発行元で revoke / rotate し、影響範囲を確認してください。その後に Git 履歴、hook、GitHub secret scanning、gitleaks の結果を見て再発防止を行います。
