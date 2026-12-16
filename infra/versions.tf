terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.80"
    }
    archive = {
      source  = "hashicorp/archive"
      version = ">= 2.4"
    }
  }

  # El estado de cada entorno se guarda en S3, en una ruta distinta (key).
  # El bucket y la ruta se pasan al hacer "terraform init" (ver envs/*.backend.hcl).
  backend "s3" {}
}

provider "aws" {
  region = var.aws_region

  # Etiquetas que llevan todos los recursos: así se sabe de un vistazo
  # a qué proyecto y entorno pertenece cada cosa en la consola de AWS.
  default_tags {
    tags = {
      Proyecto      = "taller-cloud-salesianos"
      Entorno       = var.environment
      GestionadoPor = "terraform"
    }
  }
}

data "aws_caller_identity" "current" {}

locals {
  # Prefijo de todos los nombres: encuesta-dev, encuesta-pre, encuesta-pro
  name = "encuesta-${var.environment}"
}
