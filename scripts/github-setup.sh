#!/usr/bin/env bash
# Configura GitHub para el taller. Se ejecuta UNA vez, después de:
#   1. Crear la organización en https://github.com/account/organizations/new (plan Free).
#   2. Aplicar el bootstrap en las tres cuentas (./scripts/bootstrap.sh dev|pre|pro).
#   3. Hacer commit de todo en main.
#
# Qué hace:
#   - Crea el repositorio público en la organización y sube main.
#   - Secrets AWS_ACCOUNT_DEV/PRE/PRO (cuenta de cada entorno, sacada de los perfiles
#     jag-dev/jag-pre/jag-prod) y variables AWS_REGION y ALERT_EMAIL (si se pasa).
#   - Entornos dev, pre y pro: solo se despliegan desde main; pro con aprobación obligatoria.
#   - Protege main: solo con Pull Request y con los tres planes en verde.
#
# Uso: ALERT_EMAIL=tu@correo ./scripts/github-setup.sh
set -euo pipefail

ORG="${ORG:-taller-salesianos-cloud}"
REPO="${REPO:-taller-cloud-salesianos}"
R="$ORG/$REPO"
APROBADOR="${APROBADOR:-$(gh api user --jq .login)}"

cd "$(dirname "$0")/.."

echo ">> 1. Repositorio $R"
if ! gh repo view "$R" >/dev/null 2>&1; then
  gh repo create "$R" --public --description "Taller Cloud · Salesianos Salamanca-Pizarrales: matrículas serverless en AWS con Terraform"
fi
git remote get-url origin >/dev/null 2>&1 || git remote add origin "https://github.com/$R.git"
git push -u origin main

echo ">> 2. Variables de Actions (una cuenta de AWS por entorno)"
# Como secrets: GitHub los oculta en todos los logs (el repo es público)
cuenta() { aws configure get sso_account_id --profile "$1" | tr -d '\n'; }
cuenta jag-dev  | gh secret set AWS_ACCOUNT_DEV -R "$R"
cuenta jag-pre  | gh secret set AWS_ACCOUNT_PRE -R "$R"
cuenta jag-prod | gh secret set AWS_ACCOUNT_PRO -R "$R"
gh variable set AWS_REGION -R "$R" -b "eu-west-1"
# El correo: como secret para el pipeline (oculto en los logs públicos) y como
# variable para que el Makefile y entorno.sh lo lean en local (un secret no se puede leer)
if [ -n "${ALERT_EMAIL:-}" ]; then
  printf '%s' "$ALERT_EMAIL" | gh secret set ALERT_EMAIL -R "$R"
  gh variable set ALERT_EMAIL -R "$R" -b "$ALERT_EMAIL"
fi

echo ">> 3. Entornos (pro con aprobación de $APROBADOR)"
ID_APROBADOR=$(gh api "users/$APROBADOR" --jq .id)
for e in dev pre pro; do
  if [ "$e" = "pro" ]; then
    CUERPO="{\"reviewers\":[{\"type\":\"User\",\"id\":$ID_APROBADOR}],\"prevent_self_review\":false,"
  else
    CUERPO="{"
  fi
  CUERPO="$CUERPO\"deployment_branch_policy\":{\"protected_branches\":false,\"custom_branch_policies\":true}}"
  gh api -X PUT "repos/$R/environments/$e" --input - <<<"$CUERPO" >/dev/null
  # Solo se despliega desde main
  if ! gh api "repos/$R/environments/$e/deployment-branch-policies" --jq '.branch_policies[].name' | grep -qx main; then
    gh api -X POST "repos/$R/environments/$e/deployment-branch-policies" -f name=main -f type=branch >/dev/null
  fi
  echo "   $e listo"
done

echo ">> 4. Protección de main"
if gh api "repos/$R/rulesets" --jq '.[].name' | grep -qx "main protegida"; then
  echo "   ya existía"
else
  gh api -X POST "repos/$R/rulesets" --input - >/dev/null <<'JSON'
{
  "name": "main protegida",
  "target": "branch",
  "enforcement": "active",
  "conditions": { "ref_name": { "include": ["~DEFAULT_BRANCH"], "exclude": [] } },
  "rules": [
    { "type": "deletion" },
    { "type": "non_fast_forward" },
    { "type": "pull_request", "parameters": {
        "required_approving_review_count": 0,
        "dismiss_stale_reviews_on_push": false,
        "require_code_owner_review": false,
        "require_last_push_approval": false,
        "required_review_thread_resolution": false } },
    { "type": "required_status_checks", "parameters": {
        "strict_required_status_checks_policy": false,
        "required_status_checks": [
          { "context": "plan dev / plan" },
          { "context": "plan pre / plan" },
          { "context": "plan pro / plan" } ] } }
  ]
}
JSON
  echo "   main solo se cambia con Pull Request y con los planes en verde"
fi

echo
echo "Listo: https://github.com/$R/actions"
