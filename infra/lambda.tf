# ------------------------------------------------------------------
# Dos microservicios independientes, cada uno con su Lambda, su rol
# y sus permisos. Si uno se rompe, el otro sigue funcionando.
# ------------------------------------------------------------------
locals {
  services = {
    # Escribe: crea matrículas y cambia su estado
    alta = {
      file = "alta.py"
      # INCIDENTE DEL TALLER: en la Pull Request de "limpieza de permisos"
      # se quita "dynamodb:PutItem". Ya no se pueden crear matrículas,
      # pero el servicio de consulta sigue funcionando.
      dynamodb_actions = [
        #"dynamodb:PutItem",
        "dynamodb:UpdateItem",
      ]
    }
    # Solo lee: listado y detalle de matrículas
    consulta = {
      file = "consulta.py"
      dynamodb_actions = [
        "dynamodb:GetItem",
        "dynamodb:Scan",
      ]
    }
  }
}

# Empaqueta el código de cada microservicio en su propio .zip
data "archive_file" "service" {
  for_each    = local.services
  type        = "zip"
  source_file = "${path.module}/../app/lambda/${each.value.file}"
  output_path = "${path.module}/build/${each.key}-${var.environment}.zip"
}

resource "aws_iam_role" "service" {
  for_each = local.services
  name     = "${local.name}-${each.key}"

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
resource "aws_iam_role_policy_attachment" "logs" {
  for_each   = local.services
  role       = aws_iam_role.service[each.key].name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

# Mínimo privilegio: cada servicio, solo lo que necesita y solo sobre esta tabla
resource "aws_iam_role_policy" "dynamodb" {
  for_each = local.services
  name     = "${local.name}-${each.key}-dynamodb"
  role     = aws_iam_role.service[each.key].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = each.value.dynamodb_actions
      Resource = aws_dynamodb_table.matriculas.arn
    }]
  })
}

resource "aws_cloudwatch_log_group" "service" {
  for_each          = local.services
  name              = "/aws/lambda/${local.name}-${each.key}"
  retention_in_days = 7
}

resource "aws_lambda_function" "service" {
  for_each         = local.services
  function_name    = "${local.name}-${each.key}"
  role             = aws_iam_role.service[each.key].arn
  runtime          = "python3.13"
  handler          = "${trimsuffix(each.value.file, ".py")}.lambda_handler"
  filename         = data.archive_file.service[each.key].output_path
  source_code_hash = data.archive_file.service[each.key].output_base64sha256
  timeout          = 5
  memory_size      = 128

  environment {
    variables = {
      TABLE_NAME  = aws_dynamodb_table.matriculas.name
      CICLOS      = jsonencode(var.ciclos)
      ENVIRONMENT = var.environment
    }
  }

  depends_on = [
    aws_cloudwatch_log_group.service,
    aws_iam_role_policy_attachment.logs,
  ]
}
