# ------------------------------------------------------------------
# Login de secretaría con Amazon Cognito.
#
# Cualquiera puede pedir matrícula y consultar la SUYA con su código.
# Ver el listado de todos los alumnos, o aceptar y rechazar, solo
# secretaría: hay que iniciar sesión con usuario y contraseña.
#
#   1. La web manda usuario y contraseña a Cognito.
#   2. Cognito devuelve un token firmado (JWT) que caduca en var.token_minutos
#      (dev: horas, para trabajar cómodo; pro: 10 minutos).
#   3. La web lo envía en la cabecera Authorization.
#   4. API Gateway comprueba la firma del token ANTES de llegar a las
#      Lambdas. Sin token válido: 401, y la petición no pasa.
# ------------------------------------------------------------------

# Grupo de usuarios de secretaría. Nadie puede registrarse solo:
# los usuarios los crea Terraform (abajo).
resource "aws_cognito_user_pool" "secretaria" {
  name                = "${local.name}-secretaria"
  deletion_protection = "INACTIVE" # el taller se destruye al acabar

  username_configuration {
    case_sensitive = false
  }

  admin_create_user_config {
    allow_admin_create_user_only = true
  }

  password_policy {
    minimum_length                   = 12
    require_lowercase                = true
    require_uppercase                = true
    require_numbers                  = true
    require_symbols                  = false
    temporary_password_validity_days = 7
  }
}

# La "aplicación" que puede pedir tokens: la web. Sin secreto, porque
# corre en el navegador y ahí no se puede guardar nada en secreto.
resource "aws_cognito_user_pool_client" "web" {
  name                          = "${local.name}-web"
  user_pool_id                  = aws_cognito_user_pool.secretaria.id
  generate_secret               = false
  explicit_auth_flows           = ["ALLOW_USER_PASSWORD_AUTH", "ALLOW_REFRESH_TOKEN_AUTH"]
  prevent_user_existence_errors = "ENABLED" # no dice si el usuario existe o no

  # Cuánto dura el token. API Gateway solo comprueba la firma y la caducidad:
  # un token robado sigue valiendo, aunque se cierre sesión, hasta que caduca.
  access_token_validity = var.token_minutos
  id_token_validity     = var.token_minutos
  token_validity_units {
    access_token = "minutes"
    id_token     = "minutes"
  }
}

# ---------- Usuarios de secretaría, ya creados ----------
# La contraseña la genera Terraform y se guarda cifrada en SSM. Nunca está en Git.
# Para verla:
#   aws ssm get-parameter --with-decryption --name /matriculas-<entorno>/secretaria/<usuario>
resource "random_password" "secretaria" {
  for_each    = toset(var.usuarios_secretaria)
  length      = 16
  special     = false
  min_upper   = 2
  min_lower   = 2
  min_numeric = 2
}

resource "aws_cognito_user" "secretaria" {
  for_each       = toset(var.usuarios_secretaria)
  user_pool_id   = aws_cognito_user_pool.secretaria.id
  username       = each.key
  password       = random_password.secretaria[each.key].result # contraseña definitiva: no pide cambiarla
  message_action = "SUPPRESS"                                  # no manda correo de bienvenida
}

resource "aws_ssm_parameter" "secretaria" {
  for_each = toset(var.usuarios_secretaria)
  name     = "/${local.name}/secretaria/${each.key}"
  type     = "SecureString"
  value    = random_password.secretaria[each.key].result
}

# ---------- API Gateway valida el token de Cognito ----------
resource "aws_apigatewayv2_authorizer" "secretaria" {
  api_id           = aws_apigatewayv2_api.this.id
  name             = "secretaria-cognito"
  authorizer_type  = "JWT"
  identity_sources = ["$request.header.Authorization"]

  jwt_configuration {
    issuer   = "https://${aws_cognito_user_pool.secretaria.endpoint}"
    audience = [aws_cognito_user_pool_client.web.id]
  }
}
