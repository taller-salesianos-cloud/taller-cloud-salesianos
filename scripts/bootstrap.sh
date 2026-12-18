#!/usr/bin/env bash
# Aplica el bootstrap en la cuenta de un entorno (una vez por cuenta).
# Cada entorno tiene su workspace local de Terraform: terraform.tfstate.d/<entorno>/
#
# Uso: ./scripts/bootstrap.sh <dev|pre|pro> [opciones de terraform apply]
# Perfil de AWS por entorno (se ignora el AWS_PROFILE que tengas exportado,
# para no desplegar nunca un entorno en la cuenta de otro):
#   dev -> jag-dev · pre -> jag-pre · pro -> jag-prod
set -euo pipefail

ENTORNO="${1:?Uso: $0 <dev|pre|pro>}"
shift
case "$ENTORNO" in
  dev) PERFIL=jag-dev ;; pre) PERFIL=jag-pre ;; pro) PERFIL=jag-prod ;;
  *) echo "Entorno no válido: $ENTORNO"; exit 1 ;;
esac
export AWS_PROFILE="$PERFIL"

# La cuenta esperada sale de la configuración del perfil, no de las credenciales:
# si no coinciden, Terraform se niega a seguir (allowed_account_ids)
CUENTA=$(aws configure get sso_account_id --profile "$PERFIL")
echo ">> Bootstrap de $ENTORNO en la cuenta $CUENTA (perfil $AWS_PROFILE)"

cd "$(dirname "$0")/../bootstrap"
terraform init -input=false >/dev/null
terraform workspace select -or-create "$ENTORNO"
terraform apply -var="entorno=$ENTORNO" -var="aws_account_id=$CUENTA" "$@"
