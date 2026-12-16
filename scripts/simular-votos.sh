#!/usr/bin/env bash
# Manda votos aleatorios a una API, para ensayar o para provocar la alarma en dev.
# Uso: ./scripts/simular-votos.sh <api_url> [numero_de_votos]
set -uo pipefail

API_URL="${1:?Uso: $0 <api_url> [numero_de_votos]}"
TOTAL="${2:-20}"
# Lee las opciones actuales de la propia API
mapfile -t OPCIONES < <(curl -s "$API_URL/results" | python3 -c 'import json,sys; [print(r["opcion"]) for r in json.load(sys.stdin)["resultados"]]')
if [ "${#OPCIONES[@]}" -eq 0 ]; then echo "No se han podido leer las opciones de $API_URL"; exit 1; fi
OK=0; FALLOS=0

for i in $(seq 1 "$TOTAL"); do
  OPCION="${OPCIONES[$RANDOM % ${#OPCIONES[@]}]}"
  CODIGO=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$API_URL/vote" \
    -H "content-type: application/json" -d "$(python3 -c 'import json,sys; print(json.dumps({"opcion": sys.argv[1]}))' "$OPCION")")
  if [ "$CODIGO" = "200" ]; then OK=$((OK+1)); else FALLOS=$((FALLOS+1)); fi
  echo "Voto $i ($OPCION): $CODIGO"
done

echo "----"
echo "Correctos: $OK · Fallidos: $FALLOS"
