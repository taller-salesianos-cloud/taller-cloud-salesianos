# Tabla donde se guardan los votos: una fila por opción con su contador.
resource "aws_dynamodb_table" "votes" {
  name         = "${local.name}-votos"
  billing_mode = "PAY_PER_REQUEST" # se paga por uso: si nadie vota, no cuesta nada
  hash_key     = "opcion"

  attribute {
    name = "opcion"
    type = "S"
  }
}
