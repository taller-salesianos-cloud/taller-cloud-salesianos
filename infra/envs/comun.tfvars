# Lo que comparten los tres entornos.
# Un cambio aquí viaja por el pipeline: primero dev, luego pre y, con aprobación, pro.

# TALLER-9: añadir un ciclo nuevo a la oferta (por ejemplo, "Ciberseguridad")
# Usuarios de secretaría (Cognito). La contraseña de cada uno la genera
# Terraform y se guarda cifrada en SSM: /matriculas-<entorno>/secretaria/<usuario>
usuarios_secretaria = ["secretaria", "direccion"]

ciclos = [
  "ASIR",
  "DAM",
  "Marketing y Publicidad",
  "Electricidad y Electrónica",
  "Administración y Finanzas",
  "Mecatrónica Industrial",
  "Prueba"
]
