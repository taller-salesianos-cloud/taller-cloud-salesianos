environment = "dev"
aws_region  = "eu-west-1"

# Duración del token de secretaría (Cognito): 12 horas: en dev se trabaja cómodo, no hay datos reales
token_minutos = 720

# El correo de las alarmas NO va aquí (el repo es público): se pasa con la
# variable ALERT_EMAIL de GitHub o, en local, con export TF_VAR_alert_email=...
