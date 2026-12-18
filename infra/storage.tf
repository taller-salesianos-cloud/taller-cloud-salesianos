# Tabla de matrículas: una fila por matrícula, identificada por su id.
resource "aws_dynamodb_table" "matriculas" {
  name         = local.name
  billing_mode = "PAY_PER_REQUEST" # se paga por uso: sin peticiones, no cuesta nada
  hash_key     = "id"

  attribute {
    name = "id"
    type = "S"
  }

  point_in_time_recovery {
    enabled = var.environment == "pro" # en pro se pueden recuperar datos de cualquier momento
  }
}
