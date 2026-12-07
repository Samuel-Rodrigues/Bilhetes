#!/bin/zsh
# Compila o Bilhetes em Release e instala em /Applications (a pasta Aplicativos do Finder).
# Uso: scripts/instalar.sh          (instala)
#      scripts/instalar.sh --abrir  (instala e abre)
# As notas ficam em ~/Library/Application Support/Bilhetes e não são tocadas.
set -euo pipefail
cd "$(dirname "$0")/.."

DESTINO="/Applications"
if [[ ! -w "$DESTINO" ]]; then
  echo "Sem permissão para gravar em $DESTINO (a conta precisa ser de administrador)." >&2
  exit 1
fi

echo "Compilando (Release)…"
xcodebuild -project Bilhetes.xcodeproj -scheme Bilhetes -configuration Release \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath build \
  -allowProvisioningUpdates -allowProvisioningDeviceRegistration build -quiet

# Encerra a cópia aberta (ela grava as notas ao encerrar) antes de substituir o app.
if pgrep -x Bilhetes >/dev/null; then
  osascript -e 'quit app id "com.samuelrodrigues.Bilhetes"' 2>/dev/null || pkill -x Bilhetes || true
  for _ in {1..20}; do pgrep -x Bilhetes >/dev/null || break; sleep 0.25; done
fi

rm -rf "$DESTINO/Bilhetes.app"
cp -R build/Build/Products/Release/Bilhetes.app "$DESTINO/"
echo "Instalado em $DESTINO/Bilhetes.app"

# Versões antigas deste script instalavam em ~/Applications: remove essa cópia para não haver duas.
if [[ -d "$HOME/Applications/Bilhetes.app" ]]; then
  rm -rf "$HOME/Applications/Bilhetes.app"
  echo "Removida a cópia antiga em ~/Applications/Bilhetes.app"
fi

if [[ "${1:-}" == "--abrir" ]]; then
  open "$DESTINO/Bilhetes.app"
fi
