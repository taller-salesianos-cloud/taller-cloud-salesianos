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

# ---------- Alarma: errores en la Lambda ----------
resource "aws_cloudwatch_metric_alarm" "lambda_errors" {
  alarm_name          = "${local.name}-errores"
  alarm_description   = "La API de la encuesta (${var.environment}) está fallando: revisa los logs de la Lambda."
  namespace           = "AWS/Lambda"
  metric_name         = "Errors"
  dimensions          = { FunctionName = aws_lambda_function.api.function_name }
  statistic           = "Sum"
  period              = 60 # se mira cada minuto
  evaluation_periods  = 1  # salta a la primera
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]
}

# ---------- Alarma: la Lambda está saturada (demasiadas peticiones a la vez) ----------
resource "aws_cloudwatch_metric_alarm" "lambda_throttles" {
  alarm_name          = "${local.name}-saturada"
  alarm_description   = "La encuesta (${var.environment}) está rechazando peticiones por saturación."
  namespace           = "AWS/Lambda"
  metric_name         = "Throttles"
  dimensions          = { FunctionName = aws_lambda_function.api.function_name }
  statistic           = "Sum"
  period              = 60
  evaluation_periods  = 1
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]
}

# ---------- Panel de CloudWatch que enseña Raúl ----------
locals {
  fn     = aws_lambda_function.api.function_name
  api_id = aws_apigatewayv2_api.this.id
}

resource "aws_cloudwatch_dashboard" "this" {
  dashboard_name = local.name

  dashboard_body = jsonencode({
    widgets = [
      {
        type   = "text", x = 0, y = 0, width = 24, height = 2
        properties = {
          markdown = "# Encuesta · ${upper(var.environment)}\nVotos, errores y tiempos de respuesta en directo."
        }
      },
      {
        type = "metric", x = 0, y = 2, width = 8, height = 6
        properties = {
          title   = "Peticiones a la API"
          region  = var.aws_region
          stat    = "Sum"
          period  = 60
          view    = "timeSeries"
          metrics = [["AWS/ApiGateway", "Count", "ApiId", local.api_id, "Stage", "$default"]]
        }
      },
      {
        type = "metric", x = 8, y = 2, width = 8, height = 6
        properties = {
          title  = "Errores"
          region = var.aws_region
          stat   = "Sum"
          period = 60
          view   = "timeSeries"
          metrics = [
            ["AWS/Lambda", "Errors", "FunctionName", local.fn, { label = "Errores Lambda" }],
            ["AWS/ApiGateway", "5xx", "ApiId", local.api_id, "Stage", "$default", { label = "Errores 5xx API" }],
          ]
        }
      },
      {
        type = "metric", x = 16, y = 2, width = 8, height = 6
        properties = {
          title   = "Tiempo de respuesta (ms)"
          region  = var.aws_region
          stat    = "p95"
          period  = 60
          view    = "timeSeries"
          metrics = [["AWS/Lambda", "Duration", "FunctionName", local.fn, { label = "p95" }]]
        }
      },
      {
        type = "metric", x = 0, y = 8, width = 12, height = 6
        properties = {
          title  = "Ejecuciones y saturación de la Lambda"
          region = var.aws_region
          stat   = "Sum"
          period = 60
          view   = "timeSeries"
          metrics = [
            ["AWS/Lambda", "Invocations", "FunctionName", local.fn, { label = "Ejecuciones" }],
            ["AWS/Lambda", "Throttles", "FunctionName", local.fn, { label = "Rechazadas por saturación" }],
          ]
        }
      },
      {
        type = "alarm", x = 12, y = 8, width = 12, height = 6
        properties = {
          title = "Estado de las alarmas"
          alarms = [
            aws_cloudwatch_metric_alarm.lambda_errors.arn,
            aws_cloudwatch_metric_alarm.lambda_throttles.arn,
          ]
        }
      },
    ]
  })
}
