#!/bin/zsh
# Gera o Bilhetes assinado com Developer ID (iCloud de produção) e instala em /Applications.
# Uso: scripts/instalar.sh          (instala)
#      scripts/instalar.sh --abrir  (instala e abre)
# As notas ficam em ~/Library/Application Support/Bilhetes e não são tocadas.
# Para gerar o zip notarizado que roda em qualquer Mac, use scripts/distribuir.sh.
set -euo pipefail
cd "$(dirname "$0")/.."

DESTINO="/Applications"
if [[ ! -w "$DESTINO" ]]; then
  echo "Sem permissão para gravar em $DESTINO (a conta precisa ser de administrador)." >&2
  exit 1
fi

echo "Arquivando (Release)…"
rm -rf build/Bilhetes.xcarchive build/export
xcodebuild archive -project Bilhetes.xcodeproj -scheme Bilhetes -configuration Release \
  -destination 'generic/platform=macOS' -archivePath build/Bilhetes.xcarchive -derivedDataPath build \
  -allowProvisioningUpdates -quiet

echo "Assinando com Developer ID…"
xcodebuild -exportArchive -archivePath build/Bilhetes.xcarchive -exportPath build/export \
  -exportOptionsPlist Config/ExportOptions-DeveloperID.plist -allowProvisioningUpdates -quiet

# Encerra a cópia aberta (ela grava as notas ao encerrar) antes de substituir o app.
if pgrep -x Bilhetes >/dev/null; then
  osascript -e 'quit app id "com.samuelrodrigues.Bilhetes"' 2>/dev/null || pkill -x Bilhetes || true
  for _ in {1..20}; do pgrep -x Bilhetes >/dev/null || break; sleep 0.25; done
fi

rm -rf "$DESTINO/Bilhetes.app"
cp -R build/export/Bilhetes.app "$DESTINO/"
echo "Instalado em $DESTINO/Bilhetes.app"

# Versões antigas deste script instalavam em ~/Applications: remove essa cópia para não haver duas.
if [[ -d "$HOME/Applications/Bilhetes.app" ]]; then
  rm -rf "$HOME/Applications/Bilhetes.app"
  echo "Removida a cópia antiga em ~/Applications/Bilhetes.app"
fi

if [[ "${1:-}" == "--abrir" ]]; then
  open "$DESTINO/Bilhetes.app"
fi
