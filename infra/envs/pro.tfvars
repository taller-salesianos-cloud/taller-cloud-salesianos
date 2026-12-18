environment = "pro"
aws_region  = "eu-south-2"

# Correo que recibe las alarmas de pro (el de soporte: Raúl)
alert_email = ""

# Límite de peticiones de la API (por defecto 50 por segundo, picos de 100).
# BONUS del taller: con 2 y 5, si se lanzan muchas matrículas a la vez la API
# empieza a responder 429 y salta la alarma de límite.
api_rate_limit  = 50
api_burst_limit = 100
