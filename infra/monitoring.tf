# ---------- Avisos: SNS manda un correo cuando salta una alarma ----------
resource "aws_sns_topic" "alerts" {
  name = "${local.name}-alertas"
}

# AWS manda un correo de confirmación: hay que pulsar el enlace para recibir avisos
resource "aws_sns_topic_subscription" "email" {
  count     = var.alert_email == "" ? 0 : 1
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

# ---------- Alarma por microservicio: errores en su Lambda ----------
resource "aws_cloudwatch_metric_alarm" "errors" {
  for_each            = local.services
  alarm_name          = "${local.name}-${each.key}-errores"
  alarm_description   = "El microservicio de ${each.key} (${var.environment}) está fallando: revisa sus logs en CloudWatch."
  namespace           = "AWS/Lambda"
  metric_name         = "Errors"
  dimensions          = { FunctionName = aws_lambda_function.service[each.key].function_name }
  statistic           = "Sum"
  period              = 60 # se mira cada minuto
  evaluation_periods  = 1  # salta a la primera
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]
}

# ---------- Alarma: el authorizer falla (secretaría no podría entrar) ----------
resource "aws_cloudwatch_metric_alarm" "autorizador" {
  alarm_name          = "${local.name}-autorizador-errores"
  alarm_description   = "El authorizer de secretaría (${var.environment}) está fallando: revisa sus logs en CloudWatch."
  namespace           = "AWS/Lambda"
  metric_name         = "Errors"
  dimensions          = { FunctionName = aws_lambda_function.autorizador.function_name }
  statistic           = "Sum"
  period              = 60
  evaluation_periods  = 1
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]
}

# ---------- Alarma: la API rechaza peticiones (límite superado) ----------
resource "aws_cloudwatch_metric_alarm" "api_4xx" {
  alarm_name          = "${local.name}-limite-api"
  alarm_description   = "La API de matrículas (${var.environment}) devuelve muchos 4xx: límite de peticiones superado o muchos accesos denegados."
  namespace           = "AWS/ApiGateway"
  metric_name         = "4xx"
  dimensions          = { ApiId = aws_apigatewayv2_api.this.id, Stage = "$default" }
  statistic           = "Sum"
  period              = 60
  evaluation_periods  = 1
  threshold           = 10
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]
}

# ---------- Panel de CloudWatch ----------
locals {
  fn_alta     = aws_lambda_function.service["alta"].function_name
  fn_consulta = aws_lambda_function.service["consulta"].function_name
  api_id      = aws_apigatewayv2_api.this.id
}

resource "aws_cloudwatch_dashboard" "this" {
  dashboard_name = local.name

  dashboard_body = jsonencode({
    widgets = [
      {
        type = "text", x = 0, y = 0, width = 24, height = 2
        properties = {
          markdown = "# Matrículas · ${upper(var.environment)}\nDos microservicios: **alta** (escribe) y **consulta** (lee). Si uno falla, el otro sigue."
        }
      },
      {
        type = "metric", x = 0, y = 2, width = 8, height = 6
        properties = {
          title  = "Peticiones por microservicio"
          region = var.aws_region
          stat   = "Sum"
          period = 60
          view   = "timeSeries"
          metrics = [
            ["AWS/Lambda", "Invocations", "FunctionName", local.fn_alta, { label = "Alta" }],
            ["AWS/Lambda", "Invocations", "FunctionName", local.fn_consulta, { label = "Consulta" }],
          ]
        }
      },
      {
        type = "metric", x = 8, y = 2, width = 8, height = 6
        properties = {
          title  = "Errores por microservicio"
          region = var.aws_region
          stat   = "Sum"
          period = 60
          view   = "timeSeries"
          metrics = [
            ["AWS/Lambda", "Errors", "FunctionName", local.fn_alta, { label = "Errores alta" }],
            ["AWS/Lambda", "Errors", "FunctionName", local.fn_consulta, { label = "Errores consulta" }],
            ["AWS/ApiGateway", "4xx", "ApiId", local.api_id, "Stage", "$default", { label = "Rechazadas 4xx (límite o sin permiso)" }],
          ]
        }
      },
      {
        type = "metric", x = 16, y = 2, width = 8, height = 6
        properties = {
          title  = "Tiempo de respuesta p95 (ms)"
          region = var.aws_region
          stat   = "p95"
          period = 60
          view   = "timeSeries"
          metrics = [
            ["AWS/Lambda", "Duration", "FunctionName", local.fn_alta, { label = "Alta" }],
            ["AWS/Lambda", "Duration", "FunctionName", local.fn_consulta, { label = "Consulta" }],
          ]
        }
      },
      {
        type = "alarm", x = 0, y = 8, width = 24, height = 4
        properties = {
          title = "Estado de las alarmas"
          alarms = concat(
            [for a in aws_cloudwatch_metric_alarm.errors : a.arn],
            [aws_cloudwatch_metric_alarm.autorizador.arn, aws_cloudwatch_metric_alarm.api_4xx.arn],
          )
        }
      },
    ]
  })
}
