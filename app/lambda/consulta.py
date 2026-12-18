"""Microservicio de CONSULTA de matrículas (solo lectura).

Rutas:
  GET /ciclos            -> ciclos en los que se puede pedir matrícula (público)
  GET /matriculas/{id}   -> una matrícula concreta: el alumno consulta la suya
                            con el código que recibió al pedirla (público)
  GET /matriculas        -> listado de todos y resumen por estado.
                            SOLO SECRETARÍA: API Gateway lo protege con el
                            authorizer antes de llegar aquí.

Solo tiene permiso para LEER la tabla: aunque alguien lo engañe,
no puede crear ni modificar matrículas.
"""

import json
import logging
import os
from decimal import Decimal

import boto3

logger = logging.getLogger()
logger.setLevel(logging.INFO)

TABLE = boto3.resource("dynamodb").Table(os.environ["TABLE_NAME"])
CICLOS = json.loads(os.environ["CICLOS"])
ENVIRONMENT = os.environ.get("ENVIRONMENT", "dev")


def _json_default(value):
    if isinstance(value, Decimal):
        return int(value) if value == value.to_integral_value() else float(value)
    raise TypeError(f"No se puede convertir {type(value)}")


def _response(status, body):
    return {
        "statusCode": status,
        "headers": {"content-type": "application/json; charset=utf-8"},
        "body": json.dumps(body, ensure_ascii=False, default=_json_default),
    }


def _listar():
    items, params = [], {}
    while True:
        page = TABLE.scan(**params)
        items.extend(i for i in page.get("Items", []) if not i.get("prueba"))
        if "LastEvaluatedKey" not in page:
            break
        params["ExclusiveStartKey"] = page["LastEvaluatedKey"]

    items.sort(key=lambda i: i.get("creada", ""), reverse=True)
    resumen = {"pendiente": 0, "aceptada": 0, "rechazada": 0}
    for item in items:
        resumen[item.get("estado", "pendiente")] = resumen.get(item.get("estado", "pendiente"), 0) + 1

    return _response(200, {
        "entorno": ENVIRONMENT,
        "ciclos": CICLOS,
        "resumen": resumen,
        "total": len(items),
        "matriculas": items,
    })


def _ver(matricula_id):
    item = TABLE.get_item(Key={"id": matricula_id}).get("Item")
    if not item:
        return _response(404, {"error": "Matrícula no encontrada"})
    return _response(200, item)


def lambda_handler(event, context):
    route = event.get("routeKey", "")
    if route == "GET /ciclos":
        return _response(200, {"entorno": ENVIRONMENT, "ciclos": CICLOS})
    if route == "GET /matriculas":
        return _listar()
    if route == "GET /matriculas/{id}":
        return _ver((event.get("pathParameters") or {}).get("id", ""))
    return _response(404, {"error": "Ruta no encontrada"})
