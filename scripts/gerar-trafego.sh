#!/usr/bin/env bash
# Uso: ./scripts/gerar-trafego.sh [normal|erros|lento] [segundos]
MODO=${1:-normal}; DUR=${2:-60}; BASE=${BASE:-http://localhost:3000}
FIM=$((SECONDS+DUR)); i=0
echo "Modo=$MODO por ${DUR}s em $BASE (Ctrl+C para parar)"
while [ $SECONDS -lt $FIM ]; do
  i=$((i+1))
  curl -s "$BASE/api/produtos"  >/dev/null
  curl -s "$BASE/api/usuarios"  >/dev/null
  case "$MODO" in
    normal) curl -s "$BASE/api/processamento" >/dev/null &
            [ $((i%10)) -eq 0 ] && curl -s "$BASE/api/erro" >/dev/null
            [ $((i%15)) -eq 0 ] && curl -s "$BASE/api/not-found-demo" >/dev/null ;;
    erros)  curl -s "$BASE/api/erro" >/dev/null; curl -s "$BASE/api/erro" >/dev/null ;;   # dispara alerta 5xx
    lento)  for k in 1 2 3; do curl -s "$BASE/api/processamento" >/dev/null & done ;;     # dispara alerta P95
  esac
  sleep 0.5
done
wait; echo "Fim."
