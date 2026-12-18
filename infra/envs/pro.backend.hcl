# Dónde guarda Terraform el estado de pro.
# El bucket y la región se pasan desde el pipeline (variables de GitHub).
key          = "matriculas/pro/terraform.tfstate"
encrypt      = true
use_lockfile = true
