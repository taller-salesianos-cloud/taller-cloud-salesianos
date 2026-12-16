#!/usr/bin/env bash
# Borra todos los votos de un entorno (por ejemplo, antes de la charla).
# Uso: ./scripts/reset-votos.sh <dev|pre|pro> [region]
set -euo pipefail

ENTORNO="${1:?Uso: $0 <dev|pre|pro> [region]}"
REGION="${2:-eu-south-2}"
TABLA="encuesta-${ENTORNO}-votos"

for OPCION in $(aws dynamodb scan --table-name "$TABLA" --region "$REGION" \
    --projection-expression opcion --query "Items[].opcion.S" --output text); do
  aws dynamodb delete-item --table-name "$TABLA" --region "$REGION" \
    --key "{\"opcion\":{\"S\":\"$OPCION\"}}"
  echo "Borrado: $OPCION"
done
echo "Votos de $ENTORNO a cero."
