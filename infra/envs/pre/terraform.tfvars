environment = "pre"
aws_region  = "eu-west-1"

# Duración del token de secretaría (Cognito): 1 hora, como un entorno de pruebas
token_minutos = 60

# El correo de las alarmas NO va aquí (el repo es público): se pasa con la
# variable ALERT_EMAIL de GitHub o, en local, con export TF_VAR_alert_email=...
