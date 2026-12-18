#!/usr/bin/env bash
# Prueba automática tras cada despliegue:
#   1. Consulta:   GET  /ciclos               tiene que responder 200
#   2. Alta:       POST /matriculas           con una matrícula de prueba -> 201
#   3. Consulta:   GET  /matriculas/{id}      la matrícula recién creada -> 200
#   4. Seguridad:  GET  /matriculas sin iniciar sesión tiene que responder 401
#   5. Login:      secretaría inicia sesión en Cognito y GET /matriculas -> 200
#                  (solo si se pasan el client_id de Cognito y el entorno)
# Si algo falla, el job falla y el pipeline NO pasa al siguiente entorno.
# Uso: ./scripts/prueba-despliegue.sh <api_url> [cognito_client_id entorno]
set -euo pipefail

API_URL="${1:?Uso: $0 <api_url> [cognito_client_id entorno]}"
CLIENT_ID="${2:-}"
ENTORNO="${3:-}"
INTENTOS=4

echo "Esperando 15 s a que se apliquen los cambios de permisos..."
sleep 15

probar() {
  local nombre="$1" esperado="$2"; shift 2
  for i in $(seq 1 "$INTENTOS"); do
    CODIGO=$(curl -s -o /tmp/respuesta.json -w "%{http_code}" "$@" || echo "000")
    if [ "$CODIGO" = "$esperado" ]; then
      echo "OK: servicio de $nombre responde $CODIGO (intento $i)."
      return 0
    fi
    echo "Intento $i/$INTENTOS: servicio de $nombre ha respondido $CODIGO"
    sleep 5
  done
  echo "ERROR: el servicio de $nombre no funciona. Se para el despliegue."
  cat /tmp/respuesta.json 2>/dev/null || true
  return 1
}

probar "consulta" 200 "$API_URL/ciclos"
probar "alta" 201 -X POST "$API_URL/matriculas" \
  -H "content-type: application/json" \
  -d '{"nombre":"Prueba del pipeline","ciclo":"ASIR","curso":1,"prueba":true}'
ID=$(python3 -c 'import json; print(json.load(open("/tmp/respuesta.json"))["id"])')
probar "consulta de una matrícula" 200 "$API_URL/matriculas/$ID"
probar "control de acceso de secretaría" 401 "$API_URL/matriculas"

if [ -n "$CLIENT_ID" ] && [ -n "$ENTORNO" ]; then
  PASSWORD=$(aws ssm get-parameter --with-decryption --name "/matriculas-$ENTORNO/secretaria/secretaria" \
    --query Parameter.Value --output text)
  TOKEN=$(aws cognito-idp initiate-auth --client-id "$CLIENT_ID" --auth-flow USER_PASSWORD_AUTH \
    --auth-parameters "USERNAME=secretaria,PASSWORD=$PASSWORD" \
    --query AuthenticationResult.AccessToken --output text)
  probar "login de secretaría (Cognito)" 200 -H "authorization: Bearer $TOKEN" "$API_URL/matriculas"
fi
