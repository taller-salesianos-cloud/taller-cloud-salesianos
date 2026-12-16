"""API de la encuesta.

Rutas:
  GET  /results  -> pregunta, entorno y votos de cada opción
  POST /vote     -> suma un voto. Cuerpo: {"opcion": "Cloud"}
"""

import base64
import json
import logging
import os

import boto3

logger = logging.getLogger()
logger.setLevel(logging.INFO)

TABLE = boto3.resource("dynamodb").Table(os.environ["TABLE_NAME"])
QUESTION = os.environ["QUESTION"]
OPTIONS = json.loads(os.environ["OPTIONS"])
ENVIRONMENT = os.environ.get("ENVIRONMENT", "dev")

# Opción especial que usa la prueba automática del pipeline tras cada despliegue.
# Se guarda en la tabla, pero no sale en los resultados.
SMOKE_OPTION = "__prueba__"


def _response(status, body):
    return {
        "statusCode": status,
        "headers": {"content-type": "application/json; charset=utf-8"},
        "body": json.dumps(body, ensure_ascii=False),
    }


def _results():
    counts = {option: 0 for option in OPTIONS}
    params = {"ProjectionExpression": "opcion, votos"}
    while True:
        page = TABLE.scan(**params)
        for item in page.get("Items", []):
            if item.get("opcion") in counts:
                counts[item["opcion"]] = int(item.get("votos", 0))
        if "LastEvaluatedKey" not in page:
            break
        params["ExclusiveStartKey"] = page["LastEvaluatedKey"]

    return {
        "pregunta": QUESTION,
        "entorno": ENVIRONMENT,
        "resultados": [{"opcion": o, "votos": counts[o]} for o in OPTIONS],
        "total": sum(counts.values()),
    }


def _read_body(event):
    body = event.get("body") or "{}"
    if event.get("isBase64Encoded"):
        body = base64.b64decode(body).decode("utf-8")
    try:
        return json.loads(body)
    except json.JSONDecodeError:
        return {}


def lambda_handler(event, context):
    route = event.get("routeKey", "")

    if route == "GET /results":
        return _response(200, _results())

    if route == "POST /vote":
        option = _read_body(event).get("opcion")
        if option not in OPTIONS and option != SMOKE_OPTION:
            return _response(400, {"error": "Opción no válida"})

        try:
            TABLE.update_item(
                Key={"opcion": option},
                UpdateExpression="ADD votos :uno",
                ExpressionAttributeValues={":uno": 1},
            )
        except Exception:
            # Se registra el error completo en CloudWatch Logs y se relanza:
            # así cuenta como error de la Lambda y salta la alarma.
            logger.exception("No se pudo guardar el voto para '%s'", option)
            raise

        logger.info("Voto registrado: %s", option)
        return _response(200, _results())

    return _response(404, {"error": "Ruta no encontrada"})
