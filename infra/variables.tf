variable "environment" {
  description = "Entorno que se despliega: dev, pre o pro."
  type        = string

  validation {
    condition     = contains(["dev", "pre", "pro"], var.environment)
    error_message = "El entorno tiene que ser dev, pre o pro."
  }
}

variable "aws_region" {
  description = "Región de AWS. Por defecto, la de España (Aragón)."
  type        = string
  default     = "eu-south-2"
}

variable "question" {
  description = "Pregunta de la encuesta."
  type        = string
}

variable "options" {
  description = "Respuestas posibles de la encuesta."
  type        = list(string)
}

variable "alert_email" {
  description = "Correo que recibe las alarmas de este entorno. Vacío = sin correo."
  type        = string
  default     = ""
}

variable "lambda_reserved_concurrency" {
  description = "Cuántas Lambdas pueden ejecutarse a la vez. -1 = sin límite propio."
  type        = number
  default     = -1
}
