# セキュリティガイドライン

## 基本原則

1. **最小権限の原則**: 必要最小限の権限で実行
2. **機密情報の保護**: APIキーやパスワードの適切な管理
3. **入力検証**: 外部入力は必ず検証

## 機密情報の管理

### Secret manager（推奨）

Secrets は OS 側の secret manager やユーザー管理の secret store に保存し、tracked file には書かないでください。local file には secret 参照や最小限の glue だけを置きます。用途別の置き場所は [local / secret ファイルを管理する](../how-to/manage-local-secrets.md) を参照してください。

### ローカル環境変数
```bash
# ~/.zshrc.local に記載（gitignore対象）
export API_KEY="$(op read 'op://Private/example/api-key')"
```

`~/.zshenv.local` は全 zsh 起動で読まれるため、`op read` など遅い・対話的な secret manager 呼び出しは書かないでください。必要な場合は `~/.zshrc.local`、明示 wrapper、または権限 `600` の cache を使います。

### ファイル権限
```bash
# 機密ファイルは600に設定
chmod 600 ~/.ssh/id_rsa
chmod 600 ~/.zshenv.local
chmod 600 ~/.zshrc.local
chmod 600 "${XDG_CONFIG_HOME:-$HOME/.config}/wt/include"
chmod 600 "${XDG_CONFIG_HOME:-$HOME/.config}/gitleaks/gitleaks.local.toml"
```

`setup.sh --doctor` は local secret 候補の権限を警告として確認します。

## シェルスクリプト

### 安全なパス設定
```bash
# cron環境など限定的なPATHで実行される場合
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
```

### コマンドインジェクション対策
```bash
# 悪い例
eval "echo $USER_INPUT"

# 良い例
printf '%s\n' "$USER_INPUT"
```

### 引用符の適切な使用
```bash
# 変数は必ずダブルクォート
if [ -f "$FILE_PATH" ]; then
    cat "$FILE_PATH"
fi
```

## ネットワーク通信

### HTTPS優先
```bash
# HTTPではなくHTTPSを使用
git clone https://github.com/user/repo.git
```

### SSH設定
```bash
# ~/.ssh/config
Host github.com
    HostName github.com
    User git
    IdentityFile ~/.ssh/id_rsa
    StrictHostKeyChecking yes
```

## ログとエラー処理

### 機密情報のマスク
```bash
# パスワードをログに出力しない
echo "Connecting to database..." >&2
# echo "Password: $DB_PASSWORD" >&2  # NG
```

### 一時ファイルの安全な処理
```bash
# mktempを使用
TEMP_FILE=$(mktemp)
trap 'rm -f "$TEMP_FILE"' EXIT

# 処理
echo "data" > "$TEMP_FILE"
```

## 定期的なセキュリティチェック

### 依存関係の更新
```bash
# Homebrewパッケージの更新
brew update && brew upgrade

# 古いパッケージの確認
brew outdated
```

### 権限の確認
```bash
# dotfiles内の実行権限確認
find . -type f -perm +111 -ls
```
