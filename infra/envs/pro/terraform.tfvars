environment = "pro"
aws_region  = "eu-west-1"

# Duración del token de secretaría (Cognito): 10 minutos: si alguien roba un token, le dura muy poco
token_minutos = 10

# El correo de las alarmas NO va aquí (el repo es público): se pasa con la
# variable ALERT_EMAIL de GitHub o, en local, con export TF_VAR_alert_email=...

# Límite de peticiones de la API (por defecto 50 por segundo, picos de 100).
# BONUS del taller: con 2 y 5, si se lanzan muchas matrículas a la vez la API
# empieza a responder 429 y salta la alarma de límite.
api_rate_limit  = 50
api_burst_limit = 100
