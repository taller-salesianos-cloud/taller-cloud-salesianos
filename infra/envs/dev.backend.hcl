# Dónde guarda Terraform el estado de dev.
# El bucket y la región se pasan desde el pipeline (variables de GitHub).
key          = "matriculas/dev/terraform.tfstate"
encrypt      = true
use_lockfile = true
