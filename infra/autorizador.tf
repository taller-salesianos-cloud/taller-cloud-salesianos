# ------------------------------------------------------------------
# Control de acceso de secretaría (Lambda authorizer).
#
# Cualquiera puede pedir matrícula y consultar la SUYA con su código.
# Ver el listado de todos los alumnos, o aceptar y rechazar, solo
# secretaría: API Gateway pregunta a esta Lambda antes de dejar pasar.
#
# En una empresa se usaría un JWT authorizer con Cognito o con el
# sistema de usuarios del centro. Aquí lo hacemos con una Lambda para
# ver cómo funciona por dentro.
# ------------------------------------------------------------------

# La clave de secretaría la genera Terraform y se guarda cifrada en SSM.
# Nunca está en Git. Para verla:
#   aws ssm get-parameter --with-decryption --name /matriculas-<entorno>/clave-secretaria
resource "random_password" "secretaria" {
  length  = 20
  special = false
}

resource "aws_ssm_parameter" "clave_secretaria" {
  name  = "/${local.name}/clave-secretaria"
  type  = "SecureString"
  value = random_password.secretaria.result
}

data "archive_file" "autorizador" {
  type        = "zip"
  source_file = "${path.module}/../app/lambda/autorizador.py"
  output_path = "${path.module}/build/autorizador-${var.environment}.zip"
}

resource "aws_iam_role" "autorizador" {
  name = "${local.name}-autorizador"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "autorizador_logs" {
  role       = aws_iam_role.autorizador.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

# Mínimo privilegio: solo puede leer SU clave. No toca la tabla de matrículas.
resource "aws_iam_role_policy" "autorizador_ssm" {
  name = "${local.name}-autorizador-ssm"
  role = aws_iam_role.autorizador.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "ssm:GetParameter"
      Resource = aws_ssm_parameter.clave_secretaria.arn
    }]
  })
}

resource "aws_cloudwatch_log_group" "autorizador" {
  name              = "/aws/lambda/${local.name}-autorizador"
  retention_in_days = 7
}

resource "aws_lambda_function" "autorizador" {
  function_name    = "${local.name}-autorizador"
  role             = aws_iam_role.autorizador.arn
  runtime          = "python3.13"
  handler          = "autorizador.lambda_handler"
  filename         = data.archive_file.autorizador.output_path
  source_code_hash = data.archive_file.autorizador.output_base64sha256
  timeout          = 5
  memory_size      = 128

  environment {
    variables = {
      PARAM_NAME = aws_ssm_parameter.clave_secretaria.name
    }
  }

  depends_on = [
    aws_cloudwatch_log_group.autorizador,
    aws_iam_role_policy_attachment.autorizador_logs,
  ]
}

resource "aws_apigatewayv2_authorizer" "secretaria" {
  api_id                            = aws_apigatewayv2_api.this.id
  name                              = "secretaria"
  authorizer_type                   = "REQUEST"
  authorizer_uri                    = aws_lambda_function.autorizador.invoke_arn
  authorizer_payload_format_version = "2.0"
  enable_simple_responses           = true
  # Sin la cabecera Authorization, API Gateway responde 401 sin llamar a la Lambda
  identity_sources                 = ["$request.header.Authorization"]
  authorizer_result_ttl_in_seconds = 0 # se comprueba en cada petición
}

resource "aws_lambda_permission" "autorizador" {
  statement_id  = "AllowApiGatewayAuthorizer"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.autorizador.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.this.execution_arn}/authorizers/${aws_apigatewayv2_authorizer.secretaria.id}"
}
