# ------------------------------------------------------------------
# Terraform en local, contra el MISMO estado que usa el pipeline.
#
#   make dev | pre | pro         plan del entorno
#   make apply-dev               apply (en pro: make apply-pro CONFIRMAR=pro)
#   make output-dev              salidas (web_url, secretaria_url...)
#   make prueba-dev              prueba completa tras desplegar
#   make clave-dev               contraseña del usuario "secretaria"
#   make destroy-dev CONFIRMAR=dev
#   make login                   aws sso login (una vez al día)
#
# Cada entorno:
#   - usa SU cuenta de AWS (perfil jag-dev, jag-pre o jag-prod), aunque tengas
#     otro AWS_PROFILE exportado;
#   - tiene SU carpeta de Terraform (infra/.terraform-<entorno>): cambiar de
#     entorno no necesita "init -reconfigure" y no se pueden mezclar estados;
#   - comprueba que la cuenta y el tfvars son los suyos, y usa el mismo correo
#     de alarmas que el pipeline (variable ALERT_EMAIL de GitHub).
# ------------------------------------------------------------------

SHELL := /bin/bash
.DEFAULT_GOAL := ayuda
.PHONY: ayuda login dev pre pro

REPO := taller-salesianos-cloud/taller-cloud-salesianos

perfil_dev := jag-dev
perfil_pre := jag-pre
perfil_pro := jag-prod

# Opciones de Terraform con los tfvars del entorno $(1)
vars = -var-file=envs/comun.tfvars -var-file=envs/$(1)/terraform.tfvars

# Prepara la terminal para el entorno $(1) y hace el init de su estado.
# Va delante del comando de cada regla, en la misma línea de shell.
define preparar
$(if $(perfil_$(1)),,$(error Entorno no válido: "$(1)". Usa dev, pre o pro)) \
set -euo pipefail; \
export AWS_PROFILE=$(perfil_$(1)); \
if ! aws sts get-caller-identity >/dev/null 2>&1; then echo "Sin sesión en AWS: make login"; exit 1; fi; \
cuenta=$$(aws configure get sso_account_id --profile $(perfil_$(1))); \
export TF_DATA_DIR=.terraform-$(1); \
export TF_VAR_aws_account_id=$$cuenta; \
export TF_VAR_entorno_inicializado=$(1); \
export TF_VAR_alert_email="$${TF_VAR_alert_email:-$$(gh variable get ALERT_EMAIL -R $(REPO) 2>/dev/null || true)}"; \
echo ">> $(1) · perfil $(perfil_$(1))"; \
terraform -chdir=infra init -input=false -reconfigure \
  -backend-config=envs/$(1)/backend.hcl \
  -backend-config=bucket=matriculas-tfstate-$$cuenta >/dev/null;
endef

ayuda:
	@sed -n '2,10p' Makefile | sed 's/^# \{0,1\}//'

login:
	aws sso login --sso-session jag

# make dev / make pre / make pro = plan
dev pre pro: %: plan-%

plan-%:
	@$(call preparar,$*) terraform -chdir=infra plan $(call vars,$*)

apply-%:
	@if [ "$*" = "pro" ] && [ "$(CONFIRMAR)" != "pro" ]; then \
	  echo "PRO: en una empresa esto va SIEMPRE por el pipeline con aprobación."; \
	  echo "Si de verdad quieres hacerlo desde aquí: make apply-pro CONFIRMAR=pro"; exit 1; fi
	@$(call preparar,$*) terraform -chdir=infra apply $(call vars,$*)

destroy-%:
	@if [ "$(CONFIRMAR)" != "$*" ]; then \
	  echo "Esto BORRA todo $*. Para confirmarlo: make destroy-$* CONFIRMAR=$*"; exit 1; fi
	@$(call preparar,$*) terraform -chdir=infra destroy $(call vars,$*)

output-%:
	@$(call preparar,$*) terraform -chdir=infra output

prueba-%:
	@$(call preparar,$*) ./scripts/prueba-despliegue.sh \
	  "$$(terraform -chdir=infra output -raw api_url)" \
	  "$$(terraform -chdir=infra output -raw cognito_client_id)" $*

clave-%:
	@$(call preparar,$*) aws ssm get-parameter --with-decryption \
	  --name /matriculas-$*/secretaria/secretaria --query Parameter.Value --output text
