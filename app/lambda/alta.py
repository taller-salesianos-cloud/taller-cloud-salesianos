"""Microservicio de ALTA de matrículas (escritura).

Rutas:
  POST  /matriculas        -> crea una matrícula en estado "pendiente"
                              cuerpo: {"nombre": "Ana López", "ciclo": "ASIR", "curso": 1}
  PATCH /matriculas/{id}   -> secretaría la acepta o la rechaza
                              (protegida por el authorizer en API Gateway)
                              cuerpo: {"estado": "aceptada"} o {"estado": "rechazada"}

Es un servicio independiente del de consulta: si este falla,
las matrículas se siguen pudiendo consultar.
"""

import base64
import json
import logging
import os
import uuid
from datetime import datetime, timezone
from decimal import Decimal

import boto3
from botocore.exceptions import ClientError

logger = logging.getLogger()
logger.setLevel(logging.INFO)

TABLE = boto3.resource("dynamodb").Table(os.environ["TABLE_NAME"])
CICLOS = json.loads(os.environ["CICLOS"])
ESTADOS_FINALES = {"aceptada", "rechazada"}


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


def _read_body(event):
    body = event.get("body") or "{}"
    if event.get("isBase64Encoded"):
        body = base64.b64decode(body).decode("utf-8")
    try:
        data = json.loads(body)
        return data if isinstance(data, dict) else {}
    except json.JSONDecodeError:
        return {}


def _crear(event):
    data = _read_body(event)
    nombre = str(data.get("nombre", "")).strip()
    ciclo = data.get("ciclo")
    curso = data.get("curso", 1)

    if not 2 <= len(nombre) <= 80:
        return _response(400, {"error": "El nombre tiene que tener entre 2 y 80 caracteres"})
    if ciclo not in CICLOS:
        return _response(400, {"error": "Ciclo no válido", "ciclos": CICLOS})
    if isinstance(curso, bool) or curso not in (1, 2):
        return _response(400, {"error": "El curso tiene que ser 1 o 2"})

    matricula = {
        "id": uuid.uuid4().hex[:8],
        "nombre": nombre,
        "ciclo": ciclo,
        "curso": curso,
        "estado": "pendiente",
        "creada": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        # Las matrículas de prueba del pipeline no salen en el listado
        "prueba": bool(data.get("prueba", False)),
    }

    try:
        TABLE.put_item(Item=matricula)
    except Exception:
        # Se registra el error completo en CloudWatch Logs y se relanza:
        # así cuenta como error de la Lambda y salta la alarma.
        logger.exception("No se pudo guardar la matrícula de '%s'", nombre)
        raise

    logger.info("Matrícula creada: %s (%s %s)", matricula["id"], ciclo, curso)
    return _response(201, matricula)


def _cambiar_estado(event):
    matricula_id = (event.get("pathParameters") or {}).get("id", "")
    estado = _read_body(event).get("estado")

    if estado not in ESTADOS_FINALES:
        return _response(400, {"error": "El estado tiene que ser 'aceptada' o 'rechazada'"})

    try:
        result = TABLE.update_item(
            Key={"id": matricula_id},
            UpdateExpression="SET estado = :e",
            ConditionExpression="attribute_exists(id)",
            ExpressionAttributeValues={":e": estado},
            ReturnValues="ALL_NEW",
        )
    except ClientError as err:
        if err.response["Error"]["Code"] == "ConditionalCheckFailedException":
            return _response(404, {"error": "Matrícula no encontrada"})
        logger.exception("No se pudo cambiar el estado de %s", matricula_id)
        raise

    logger.info("Matrícula %s -> %s", matricula_id, estado)
    return _response(200, result["Attributes"])


def lambda_handler(event, context):
    route = event.get("routeKey", "")
    if route == "POST /matriculas":
        return _crear(event)
    if route == "PATCH /matriculas/{id}":
        return _cambiar_estado(event)
    return _response(404, {"error": "Ruta no encontrada"})
