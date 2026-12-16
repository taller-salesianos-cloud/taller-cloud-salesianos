#!/usr/bin/env bash
# Prueba automática tras cada despliegue: registra un voto de prueba.
# Si falla, el job falla y el pipeline NO pasa al siguiente entorno.
# Uso: ./scripts/prueba-despliegue.sh <api_url>
set -euo pipefail

API_URL="${1:?Uso: $0 <api_url>}"
INTENTOS=4

echo "Esperando 15 s a que se apliquen los cambios de permisos..."
sleep 15

for i in $(seq 1 "$INTENTOS"); do
  CODIGO=$(curl -s -o /tmp/respuesta.json -w "%{http_code}" \
    -X POST "$API_URL/vote" \
    -H "content-type: application/json" \
    -d '{"opcion":"__prueba__"}' || echo "000")

  if [ "$CODIGO" = "200" ]; then
    echo "OK: la API responde y guarda votos (intento $i)."
    exit 0
  fi

  echo "Intento $i/$INTENTOS: la API ha respondido $CODIGO"
  sleep 5
done

echo "ERROR: la API no guarda votos. Se para el despliegue."
cat /tmp/respuesta.json 2>/dev/null || true
exit 1
