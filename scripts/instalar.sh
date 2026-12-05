#!/bin/zsh
# Compila o Bilhetes em Release e instala em ~/Applications.
# Uso: scripts/instalar.sh          (instala)
#      scripts/instalar.sh --abrir  (instala e abre)
# As notas ficam em ~/Library/Application Support/Bilhetes e não são tocadas.
set -euo pipefail
cd "$(dirname "$0")/.."

echo "Compilando (Release)…"
xcodebuild -project Bilhetes.xcodeproj -scheme Bilhetes -configuration Release \
  -destination 'platform=macOS' -derivedDataPath build build -quiet

# Encerra a cópia aberta (ela grava as notas ao encerrar) antes de substituir o app.
if pgrep -x Bilhetes >/dev/null; then
  osascript -e 'quit app id "com.samuelrodrigues.Bilhetes"' 2>/dev/null || pkill -x Bilhetes || true
  for _ in {1..20}; do pgrep -x Bilhetes >/dev/null || break; sleep 0.25; done
fi

mkdir -p "$HOME/Applications"
rm -rf "$HOME/Applications/Bilhetes.app"
cp -R build/Build/Products/Release/Bilhetes.app "$HOME/Applications/"
echo "Instalado em ~/Applications/Bilhetes.app"

if [[ "${1:-}" == "--abrir" ]]; then
  open "$HOME/Applications/Bilhetes.app"
fi
