#!/usr/bin/env bash
# Crea matrículas de ejemplo, para ensayar o para enseñar el panel con datos.
# Uso: ./scripts/simular-matriculas.sh <api_url> [numero]
set -uo pipefail

API_URL="${1:?Uso: $0 <api_url> [numero]}"
TOTAL="${2:-15}"
NOMBRES=("Lucía Martín" "Hugo García" "Sara López" "Daniel Pérez" "Paula Sánchez" "Álvaro Gómez"
         "Marta Ruiz" "Pablo Díaz" "Elena Moreno" "Adrián Muñoz" "Carmen Romero" "Diego Alonso")
# Lee los ciclos actuales de la propia API (servicio de consulta)
# (sin mapfile: el bash que trae macOS es el 3.2 y no lo tiene)
CICLOS=()
while IFS= read -r c; do CICLOS+=("$c"); done < <(curl -s "$API_URL/ciclos" | python3 -c 'import json,sys; [print(c) for c in json.load(sys.stdin)["ciclos"]]' 2>/dev/null)
if [ "${#CICLOS[@]}" -eq 0 ]; then echo "No se han podido leer los ciclos de $API_URL"; exit 1; fi
OK=0; FALLOS=0

for i in $(seq 1 "$TOTAL"); do
  NOMBRE="${NOMBRES[$RANDOM % ${#NOMBRES[@]}]}"
  CICLO="${CICLOS[$RANDOM % ${#CICLOS[@]}]}"
  CURSO=$(( RANDOM % 2 + 1 ))
  CUERPO=$(python3 -c 'import json,sys; print(json.dumps({"nombre": sys.argv[1], "ciclo": sys.argv[2], "curso": int(sys.argv[3])}))' "$NOMBRE" "$CICLO" "$CURSO")
  CODIGO=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$API_URL/matriculas" -H "content-type: application/json" -d "$CUERPO")
  if [ "$CODIGO" = "201" ]; then OK=$((OK+1)); else FALLOS=$((FALLOS+1)); fi
  echo "Matrícula $i ($NOMBRE · $CICLO $CURSO.º): $CODIGO"
done

echo "----"
echo "Correctas: $OK · Fallidas: $FALLOS"
