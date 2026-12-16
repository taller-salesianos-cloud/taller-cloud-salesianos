locals {
  # Permisos que tiene la Lambda sobre la tabla de votos.
  #   - UpdateItem: sumar un voto
  #   - Scan:       leer los resultados
  #
  # INCIDENTE DEL TALLER: en la Pull Request de "limpieza de permisos"
  # se quita "dynamodb:UpdateItem" de esta lista. Los resultados se siguen
  # viendo, pero votar falla con AccessDeniedException.
  dynamodb_actions = [
    "dynamodb:UpdateItem",
    "dynamodb:Scan",
  ]
}

# Empaqueta el código de app/lambda en un .zip
data "archive_file" "lambda" {
  type        = "zip"
  source_dir  = "${path.module}/../app/lambda"
  output_path = "${path.module}/build/lambda-${var.environment}.zip"
}

resource "aws_iam_role" "lambda" {
  name = "${local.name}-lambda"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

# Permiso básico para escribir logs en CloudWatch
resource "aws_iam_role_policy_attachment" "lambda_logs" {
  role       = aws_iam_role.lambda.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

# Permisos mínimos sobre la tabla: solo lo que hace falta, solo en esta tabla
resource "aws_iam_role_policy" "lambda_dynamodb" {
  name = "${local.name}-dynamodb"
  role = aws_iam_role.lambda.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = local.dynamodb_actions
      Resource = aws_dynamodb_table.votes.arn
    }]
  })
}

resource "aws_cloudwatch_log_group" "lambda" {
  name              = "/aws/lambda/${local.name}"
  retention_in_days = 7
}

resource "aws_lambda_function" "api" {
  function_name    = local.name
  role             = aws_iam_role.lambda.arn
  runtime          = "python3.13"
  handler          = "handler.lambda_handler"
  filename         = data.archive_file.lambda.output_path
  source_code_hash = data.archive_file.lambda.output_base64sha256
  timeout          = 5
  memory_size      = 128

  reserved_concurrent_executions = var.lambda_reserved_concurrency

  environment {
    variables = {
      TABLE_NAME  = aws_dynamodb_table.votes.name
      QUESTION    = var.question
      OPTIONS     = jsonencode(var.options)
      ENVIRONMENT = var.environment
    }
  }

  depends_on = [
    aws_cloudwatch_log_group.lambda,
    aws_iam_role_policy_attachment.lambda_logs,
  ]
}
