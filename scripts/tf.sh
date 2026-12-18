#!/usr/bin/env bash
# Terraform en local, contra el MISMO estado que usa el pipeline.
# Hace lo mismo que GitHub Actions: init con el backend del entorno y luego
# plan/apply/destroy/output con envs/comun.tfvars + envs/<entorno>/terraform.tfvars.
#
# Uso: ./scripts/tf.sh <dev|pre|pro> <plan|apply|destroy|output> [opciones de terraform]
#   ./scripts/tf.sh dev plan
#   ./scripts/tf.sh dev apply
#   ./scripts/tf.sh dev output -raw api_url
#
# Correo de alarmas (opcional): export TF_VAR_alert_email=tu@correo
set -euo pipefail

ENTORNO="${1:?Uso: $0 <dev|pre|pro> <plan|apply|destroy|output> [opciones]}"
ACCION="${2:?Uso: $0 <dev|pre|pro> <plan|apply|destroy|output> [opciones]}"
shift 2

case "$ENTORNO" in dev|pre|pro) ;; *) echo "Entorno no válido: $ENTORNO"; exit 1 ;; esac

CUENTA=$(aws sts get-caller-identity --query Account --output text)
BUCKET="${TF_STATE_BUCKET:-matriculas-tfstate-$CUENTA}"

cd "$(dirname "$0")/../infra"

echo ">> Entorno: $ENTORNO · cuenta: $CUENTA · estado: s3://$BUCKET"
terraform init -input=false -reconfigure \
  -backend-config="envs/$ENTORNO/backend.hcl" \
  -backend-config="bucket=$BUCKET" >/dev/null

case "$ACCION" in
  output) terraform output "$@" ;;
  plan|apply|destroy)
    [ "$ENTORNO" = "pro" ] && [ "$ACCION" != "plan" ] && echo "!! Ojo: esto es PRO."
    terraform "$ACCION" -var-file=envs/comun.tfvars -var-file="envs/$ENTORNO/terraform.tfvars" "$@" ;;
  *) echo "Acción no válida: $ACCION"; exit 1 ;;
esac
