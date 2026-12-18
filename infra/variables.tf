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

variable "ciclos" {
  description = "Ciclos formativos en los que se puede pedir matrícula."
  type        = list(string)
}

variable "alert_email" {
  description = "Correo que recibe las alarmas de este entorno. Vacío = sin correo."
  type        = string
  default     = ""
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
