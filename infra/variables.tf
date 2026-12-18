variable "environment" {
  description = "Entorno que se despliega: dev, pre o pro."
  type        = string

  validation {
    condition     = contains(["dev", "pre", "pro"], var.environment)
    error_message = "El entorno tiene que ser dev, pre o pro."
  }

  # Evita mezclar entornos: "terraform init" de dev y luego un plan con el
  # tfvars de pre intentaría convertir dev en pre.
  validation {
    condition     = var.entorno_inicializado == "" || var.environment == var.entorno_inicializado
    error_message = "Terraform está inicializado para \"${var.entorno_inicializado}\" pero estás usando el tfvars de \"${var.environment}\". Usa el -var-file del mismo entorno o cambia con: source scripts/entorno.sh ${var.environment}"
  }
}

variable "entorno_inicializado" {
  description = "Entorno con el que se hizo terraform init (lo ponen el Makefile, scripts/entorno.sh y el pipeline). Vacío = sin comprobar."
  type        = string
  default     = ""
}

variable "aws_account_id" {
  description = "Cuenta de AWS de este entorno. Si las credenciales son de otra, Terraform se niega a seguir. Vacío = sin comprobar."
  type        = string
  default     = ""
}

variable "aws_region" {
  description = "Región de AWS. Por defecto, Irlanda."
  type        = string
  default     = "eu-west-1"
}

variable "ciclos" {
  description = "Ciclos formativos en los que se puede pedir matrícula."
  type        = list(string)
}

variable "usuarios_secretaria" {
  description = "Usuarios de secretaría que se crean en Cognito, con su contraseña en SSM."
  type        = list(string)
  default     = ["secretaria"]
}

variable "token_minutos" {
  description = "Minutos que dura el token de secretaría. Si alguien lo roba, solo le sirve hasta que caduque."
  type        = number
  default     = 60

  validation {
    condition     = var.token_minutos >= 5 && var.token_minutos <= 1440
    error_message = "Cognito acepta entre 5 minutos y 24 horas (1440)."
  }
}

variable "alert_email" {
  description = "Correo que recibe las alarmas de este entorno. Vacío = sin correo."
  type        = string
  default     = ""
  sensitive   = true # dato personal: no sale en los planes ni en los logs
}

variable "api_rate_limit" {
  description = "Peticiones por segundo que acepta la API de forma sostenida."
  type        = number
  default     = 50
}

variable "api_burst_limit" {
  description = "Pico de peticiones que acepta la API de golpe."
  type        = number
  default     = 100
}
