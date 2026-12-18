# Dónde guarda Terraform el estado de pre.
# El bucket y la región se pasan desde el pipeline (variables de GitHub).
key          = "matriculas/pre/terraform.tfstate"
encrypt      = true
use_lockfile = true
