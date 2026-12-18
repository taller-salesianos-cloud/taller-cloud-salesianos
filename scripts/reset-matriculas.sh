#!/usr/bin/env bash
# Borra todas las matrículas de un entorno (por ejemplo, antes de la charla).
# Uso: ./scripts/reset-matriculas.sh <dev|pre|pro> [region]
set -euo pipefail

ENTORNO="${1:?Uso: $0 <dev|pre|pro> [region]}"
REGION="${2:-eu-west-1}"
TABLA="matriculas-${ENTORNO}"
# Cada entorno en su cuenta
case "$ENTORNO" in dev) export AWS_PROFILE=jag-dev ;; pre) export AWS_PROFILE=jag-pre ;; pro) export AWS_PROFILE=jag-prod ;; *) echo "Entorno no válido"; exit 1 ;; esac

for ID in $(aws dynamodb scan --table-name "$TABLA" --region "$REGION" \
    --projection-expression id --query "Items[].id.S" --output text); do
  aws dynamodb delete-item --table-name "$TABLA" --region "$REGION" \
    --key "{\"id\":{\"S\":\"$ID\"}}"
  echo "Borrada: $ID"
done
echo "Matrículas de $ENTORNO borradas."
