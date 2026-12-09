#!/bin/zsh
# Compila o Clipport e assina com o certificado local "Meetport Local Development" (chaveiro
# próprio, o mesmo do Meetport). Assinatura estável = a permissão de Acessibilidade (para colar)
# continua valendo depois de recompilar; com ad-hoc o macOS a esquece a cada build.
# Uso: ./build.sh [Debug|Release]   → build.noindex/Build/Products/<config>/Clipport.app
set -euo pipefail
cd "$(dirname "$0")"
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
CONFIG="${1:-Debug}"
IDENTITY="Meetport Local Development"
KC="$HOME/Library/Keychains/meetport-dev.keychain-db"
security unlock-keychain -p "$(cat "$HOME/Library/Application Support/Meetport-Lab/.dev-keychain-password")" "$KC"
xcodegen generate -q
xcodebuild -project Clipport.xcodeproj -scheme Clipport -configuration "$CONFIG" -derivedDataPath build.noindex -quiet 2>&1 \
  | grep -vE "IDERunDestination|Using the first of multiple|platform:macOS|^\{|^\}" || true
APP="build.noindex/Build/Products/$CONFIG/Clipport.app"
codesign --force --deep --options runtime --entitlements App/Clipport.entitlements --keychain "$KC" --sign "$IDENTITY" "$APP"
codesign -dr - "$APP" 2>&1 | grep designated
echo "$APP"
