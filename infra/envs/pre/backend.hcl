# Estado de pre. Un solo bucket para todo; cada entorno en su prefijo:
#   s3://matriculas-tfstate-<cuenta>/pre/matriculas/terraform.tfstate
# El bucket lleva el ID de la cuenta y no se sube a Git: se pasa en el init.
key          = "pre/matriculas/terraform.tfstate"
region       = "eu-west-1"
encrypt      = true
use_lockfile = true
