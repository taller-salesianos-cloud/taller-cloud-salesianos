"""Lambda authorizer de secretaría.

API Gateway la llama ANTES de dejar pasar una petición a las rutas
de secretaría (listado completo, aceptar y rechazar). Comprueba la
cabecera Authorization contra la clave guardada en SSM Parameter Store.

Responde {"isAuthorized": true|false}. Si es false, API Gateway
devuelve 403 y la petición nunca llega a los microservicios.
"""

import hmac
import logging
import os

import boto3

logger = logging.getLogger()
logger.setLevel(logging.INFO)

SSM = boto3.client("ssm")
PARAM_NAME = os.environ["PARAM_NAME"]
_clave = None  # se lee una vez y se reutiliza mientras la Lambda siga "caliente"


def _clave_secretaria():
    global _clave
    if _clave is None:
        _clave = SSM.get_parameter(Name=PARAM_NAME, WithDecryption=True)["Parameter"]["Value"]
    return _clave


def lambda_handler(event, context):
    recibida = (event.get("headers") or {}).get("authorization", "")
    if recibida.lower().startswith("bearer "):
        recibida = recibida[7:]

    # compare_digest compara en tiempo constante: no da pistas a quien prueba claves
    autorizado = bool(recibida) and hmac.compare_digest(recibida, _clave_secretaria())

    ruta = event.get("routeKey", "?")
    ip = event.get("requestContext", {}).get("http", {}).get("sourceIp", "?")
    if autorizado:
        logger.info("Acceso de secretaría permitido: %s", ruta)
    else:
        logger.warning("Acceso DENEGADO a %s desde %s", ruta, ip)

    return {"isAuthorized": autorizado}
