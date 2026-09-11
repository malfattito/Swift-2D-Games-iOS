#!/bin/sh
# Guardiao da regra de dependencia (o irmao do tool/check_core_imports.dart do
# motor Dart): o core (Sources/SGames2D) e o jogo (Sources/Game) nao podem
# importar frameworks de interface ou de dispositivo. Tudo isso vive em
# Sources/SGames2DHost e em Sources/AppiOS. Sai com 1 ao encontrar violacao.
set -u
cd "$(dirname "$0")/.." || exit 2

forbidden='UIKit|AppKit|CoreMotion|Metal|MetalKit|GameController|SwiftUI|AVKit|WatchKit|CoreHaptics'
status=0

for dir in Sources/SGames2D Sources/Game; do
	hits=$(grep -rnE "^[[:space:]]*(@testable[[:space:]]+)?import[[:space:]]+($forbidden)([[:space:]]|$)" "$dir" || true)
	if [ -n "$hits" ]; then
		echo "ERRO: $dir importa framework de plataforma (mova para Sources/SGames2DHost):"
		echo "$hits"
		status=1
	fi

	hits=$(grep -rn "AVAudioSession" "$dir" || true)
	if [ -n "$hits" ]; then
		echo "ERRO: $dir usa AVAudioSession (so existe em iOS/tvOS; use SGAudioSession no host):"
		echo "$hits"
		status=1
	fi

	hits=$(grep -rnE "^[[:space:]]*import[[:space:]]+SGames2DHost" "$dir" || true)
	if [ -n "$hits" ]; then
		echo "ERRO: $dir importa o host; a dependencia e host -> core, nunca o contrario:"
		echo "$hits"
		status=1
	fi
done

if [ $status -eq 0 ]; then
	echo "check_core_imports: ok (core e jogo sem frameworks de plataforma)"
fi
exit $status
