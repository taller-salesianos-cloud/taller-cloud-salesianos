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
# Correo de alarmas: se lee de la variable ALERT_EMAIL de GitHub (como el pipeline)
set -euo pipefail

ENTORNO="${1:?Uso: $0 <dev|pre|pro> <plan|apply|destroy|output> [opciones]}"
ACCION="${2:?Uso: $0 <dev|pre|pro> <plan|apply|destroy|output> [opciones]}"
shift 2

case "$ENTORNO" in dev|pre|pro) ;; *) echo "Entorno no válido: $ENTORNO"; exit 1 ;; esac

# Cada entorno en su cuenta. Se ignora el AWS_PROFILE exportado a propósito:
# así es imposible desplegar un entorno en la cuenta de otro.
case "$ENTORNO" in dev) PERFIL=jag-dev ;; pre) PERFIL=jag-pre ;; pro) PERFIL=jag-prod ;; esac
export AWS_PROFILE="$PERFIL"
CUENTA=$(aws configure get sso_account_id --profile "$PERFIL")
export TF_VAR_aws_account_id="$CUENTA"       # Terraform comprueba que las credenciales son de esta cuenta
export TF_VAR_entorno_inicializado="$ENTORNO" # y que el tfvars es del entorno inicializado
# Mismo correo de alarmas que el pipeline: si quedara vacío, un apply borraría la suscripción
export TF_VAR_alert_email="${TF_VAR_alert_email:-$(gh variable get ALERT_EMAIL -R taller-salesianos-cloud/taller-cloud-salesianos 2>/dev/null)}"
BUCKET="matriculas-tfstate-$CUENTA"

cd "$(dirname "$0")/../infra"

echo ">> Entorno: $ENTORNO · perfil: $PERFIL · cuenta: $CUENTA"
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
