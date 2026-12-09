#!/bin/sh
# 署名に使う鍵を一度だけ作る。既にあるものは作り直さない。
#   identity.p12 / password  アプリに署名する自己署名の証明書。毎回同じ証明書で署名すると、更新してもアクセシビリティの許可が残る
#   sparkle-ed25519          Sparkle の更新ファイルに署名する EdDSA の秘密鍵。公開鍵は Resources/sparkle-public-key に書き出す
# どちらもなくすと、利用者に許可を与え直してもらったり、自動更新が届かなくなったりするので、必ず別の場所にもバックアップする。
#   保存先  AICLIP_SIGNING_DIR (既定 ~/.ai-clipboard-signing)
set -e
cd "$(dirname "$0")/.."
DIR="${AICLIP_SIGNING_DIR:-$HOME/.ai-clipboard-signing}"
NAME="AI Clipboard Self-Signed"
mkdir -p "$DIR"
chmod 700 "$DIR"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

if [ -f "$DIR/identity.p12" ]; then
  echo "証明書は既にあります: $DIR/identity.p12"
else
  cat > "$WORK/cert.cnf" <<EOF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
subjectKeyIdentifier = hash
EOF
  # 有効期限は 20 年。期限が切れても署名済みのアプリは動くが、新しい署名ができなくなる
  openssl req -x509 -newkey rsa:2048 -nodes -days 7300 -config "$WORK/cert.cnf" \
    -keyout "$WORK/key.pem" -out "$WORK/cert.pem" 2>/dev/null
  PASSWORD="$(openssl rand -hex 24)"
  # macOS の security コマンドが読めるよう、古い形式 (-legacy) で書き出す
  openssl pkcs12 -export -legacy -name "$NAME" -inkey "$WORK/key.pem" -in "$WORK/cert.pem" \
    -out "$DIR/identity.p12" -passout "pass:$PASSWORD"
  printf '%s' "$PASSWORD" > "$DIR/password"
  chmod 600 "$DIR/identity.p12" "$DIR/password"
  echo "証明書を作りました: $DIR/identity.p12"
  echo "  SHA-1: $(openssl x509 -in "$WORK/cert.pem" -noout -fingerprint -sha1 | cut -d= -f2 | tr -d :)"
fi

if [ -f "$DIR/sparkle-ed25519" ]; then
  echo "Sparkle の鍵は既にあります: $DIR/sparkle-ed25519"
else
  # Sparkle の generate_keys はログインキーチェーンに保存するので使わず、openssl で作る。
  # sign_update --ed-key-file が読む形 (32 バイトの秘密鍵を base64) で書き出す
  openssl genpkey -algorithm ed25519 -out "$WORK/ed.pem"
  openssl pkey -in "$WORK/ed.pem" -outform DER | tail -c 32 | base64 > "$DIR/sparkle-ed25519"
  chmod 600 "$DIR/sparkle-ed25519"
  openssl pkey -in "$WORK/ed.pem" -pubout -outform DER | tail -c 32 | base64 > Resources/sparkle-public-key
  echo "Sparkle の鍵を作りました: $DIR/sparkle-ed25519 (公開鍵: Resources/sparkle-public-key)"
fi
echo "$DIR の中身を、パスワード管理アプリなど別の場所にもバックアップしてください。"
