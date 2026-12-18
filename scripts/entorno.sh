# Prepara la terminal para usar Terraform A MANO con un entorno.
# Se usa con "source" (no se ejecuta), porque deja variables en TU terminal:
#
#   source scripts/entorno.sh pre
#   terraform plan  -var-file=envs/comun.tfvars -var-file=envs/pre/terraform.tfvars
#   terraform apply -var-file=envs/comun.tfvars -var-file=envs/pre/terraform.tfvars
#
# Qué hace:
#   1. Elige el perfil de AWS del entorno (jag-dev, jag-pre o jag-prod).
#   2. Comprueba que tienes sesión (si no: aws sso login --sso-session jag).
#   3. Hace "terraform init" con el MISMO estado que usa el pipeline.
#   4. Pone el correo de las alarmas de GitHub (ALERT_EMAIL), igual que el pipeline.
#   5. Deja puestas dos protecciones: Terraform se para si las credenciales son
#      de otra cuenta o si usas el tfvars de otro entorno.
# Funciona en zsh y en bash.

_entorno="${1:-}"
case "$_entorno" in
  dev) _perfil=jag-dev ;;
  pre) _perfil=jag-pre ;;
  pro) _perfil=jag-prod ;;
  *) echo "Uso: source scripts/entorno.sh <dev|pre|pro>"; return 1 2>/dev/null || exit 1 ;;
esac

_raiz="$(git rev-parse --show-toplevel 2>/dev/null)"
if [ -z "$_raiz" ] || [ ! -d "$_raiz/infra" ]; then
  echo "Ejecútalo desde dentro del repositorio taller-cloud-salesianos."; return 1 2>/dev/null || exit 1
fi

_cuenta="$(aws configure get sso_account_id --profile "$_perfil")"
if ! aws sts get-caller-identity --profile "$_perfil" >/dev/null 2>&1; then
  echo "No hay sesión en $_perfil. Ejecuta: aws sso login --sso-session jag"; return 1 2>/dev/null || exit 1
fi

export AWS_PROFILE="$_perfil"
export TF_VAR_aws_account_id="$_cuenta"
export TF_VAR_entorno_inicializado="$_entorno"
export TF_ENTORNO="$_entorno"

# El correo de las alarmas, el MISMO que usa el pipeline (variable ALERT_EMAIL de
# GitHub). Si aquí quedara vacío, un apply en local borraría la suscripción de SNS.
if [ -z "${TF_VAR_alert_email:-}" ]; then
  export TF_VAR_alert_email="$(gh variable get ALERT_EMAIL -R taller-salesianos-cloud/taller-cloud-salesianos 2>/dev/null)"
fi
if [ -z "$TF_VAR_alert_email" ]; then
  echo "Aviso: sin correo de alarmas (gh no responde). Un apply quitaría la suscripción de SNS."
fi

cd "$_raiz/infra" || return 1
echo ">> terraform init de $_entorno (perfil $_perfil, estado en s3://matriculas-tfstate-<cuenta>/$_entorno/...)"
if ! terraform init -reconfigure -input=false \
    -backend-config="envs/$_entorno/backend.hcl" \
    -backend-config="bucket=matriculas-tfstate-$_cuenta" >/dev/null; then
  echo "Falló el init."; return 1 2>/dev/null || exit 1
fi

echo
echo "Listo: estás en infra/ con el entorno $(echo "$_entorno" | tr a-z A-Z)."
echo "  terraform plan  -var-file=envs/comun.tfvars -var-file=envs/$_entorno/terraform.tfvars"
echo "  terraform apply -var-file=envs/comun.tfvars -var-file=envs/$_entorno/terraform.tfvars"
echo "  terraform output"
if [ "$_entorno" = "pro" ]; then
  echo
  echo "!! Esto es PRO. En local no hay aprobación: solo plan, el apply va por el pipeline."
fi
unset _entorno _perfil _raiz _cuenta
