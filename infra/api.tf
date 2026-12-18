# API HTTP: la puerta de entrada. Cada ruta va a su microservicio.
resource "aws_apigatewayv2_api" "this" {
  name          = local.name
  protocol_type = "HTTP"

  # La web está en otro dominio (S3), así que hay que permitir CORS
  cors_configuration {
    allow_origins = ["*"]
    allow_methods = ["GET", "POST", "PATCH", "OPTIONS"]
    allow_headers = ["content-type"]
  }
}

resource "aws_apigatewayv2_integration" "service" {
  for_each               = local.services
  api_id                 = aws_apigatewayv2_api.this.id
  integration_type       = "AWS_PROXY"
  integration_uri        = aws_lambda_function.service[each.key].invoke_arn
  payload_format_version = "2.0"
}

locals {
  routes = {
    "POST /matriculas"       = "alta"
    "PATCH /matriculas/{id}" = "alta"
    "GET /matriculas"        = "consulta"
    "GET /matriculas/{id}"   = "consulta"
  }
}

resource "aws_apigatewayv2_route" "this" {
  for_each  = local.routes
  api_id    = aws_apigatewayv2_api.this.id
  route_key = each.key
  target    = "integrations/${aws_apigatewayv2_integration.service[each.value].id}"
}

resource "aws_apigatewayv2_stage" "default" {
  api_id      = aws_apigatewayv2_api.this.id
  name        = "$default"
  auto_deploy = true

  # Límite de peticiones (decisión de la reunión de arquitectura: que nadie la tumbe).
  # Si se supera, la API responde 429 "Too Many Requests" sin llegar a las Lambdas.
  default_route_settings {
    throttling_rate_limit  = var.api_rate_limit
    throttling_burst_limit = var.api_burst_limit
  }
}

# Permite que API Gateway invoque cada Lambda
resource "aws_lambda_permission" "api" {
  for_each      = local.services
  statement_id  = "AllowApiGateway"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.service[each.key].function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.this.execution_arn}/*/*"
}
