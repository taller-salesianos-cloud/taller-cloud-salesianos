terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.4"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }

  # Un solo bucket S3 para el estado; cada entorno en su prefijo (dev/, pre/, pro/).
  # La ruta está en envs/<entorno>/backend.hcl y el bucket se pasa en "terraform init".
  backend "s3" {}
}

provider "aws" {
  region = var.aws_region

  # Cada entorno vive en su cuenta: con credenciales de otra cuenta, Terraform
  # para antes de tocar nada (el pipeline, el Makefile y entorno.sh siempre lo pasan)
  allowed_account_ids = var.aws_account_id == "" ? null : [var.aws_account_id]

  # Etiquetas que llevan todos los recursos: así se sabe de un vistazo
  # a qué proyecto y entorno pertenece cada cosa en la consola de AWS.
  default_tags {
    tags = {
      Proyecto      = "matriculas-salesianos"
      Entorno       = var.environment
      GestionadoPor = "terraform"
    }
  }
}

data "aws_caller_identity" "current" {}

locals {
  # Prefijo de todos los nombres: matriculas-dev, matriculas-pre, matriculas-pro
  name = "matriculas-${var.environment}"
}
