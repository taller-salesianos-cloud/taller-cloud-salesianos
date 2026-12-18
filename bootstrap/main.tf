# ------------------------------------------------------------------
# BOOTSTRAP: se aplica UNA sola vez, desde tu portátil.
# Crea lo que el pipeline necesita para funcionar:
#   1. Un bucket S3 donde Terraform guarda el estado de dev, pre y pro.
#   2. La conexión OIDC entre GitHub y AWS (sin claves guardadas).
#   3. El rol de IAM que usa GitHub Actions para desplegar.
# ------------------------------------------------------------------

terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Proyecto      = "matriculas-salesianos"
      GestionadoPor = "terraform"
    }
  }
}

variable "aws_region" {
  description = "Región de AWS."
  type        = string
  default     = "eu-west-1"
}

variable "github_sub_inmutable" {
  description = <<-EOT
    Prefijo del "sub" del token de GitHub con IDs inmutables (organización@id/repo@id).
    Los repos nuevos de GitHub lo mandan así. Se ve con:
      gh api repos/<org>/<repo>/actions/oidc/customization/sub --jq .sub_claim_prefix
  EOT
  type        = string
  default     = "repo:taller-salesianos-cloud@370685556/taller-cloud-salesianos@1501937264"
}

variable "github_repo" {
  description = "Repositorio de GitHub con formato usuario/repo."
  type        = string
  default     = "taller-salesianos-cloud/taller-cloud-salesianos"
}

data "aws_caller_identity" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
}

# ---------- 1. Bucket del estado de Terraform ----------
resource "aws_s3_bucket" "tfstate" {
  bucket = "matriculas-tfstate-${local.account_id}"
}

resource "aws_s3_bucket_versioning" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id
  versioning_configuration {
    status = "Enabled" # si algo se rompe, se puede volver a un estado anterior
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "tfstate" {
  bucket                  = aws_s3_bucket.tfstate.id
  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = true
  restrict_public_buckets = true
}

# ---------- 2. OIDC: GitHub demuestra quién es sin contraseñas ----------
resource "aws_iam_openid_connect_provider" "github" {
  url             = "https://token.actions.githubusercontent.com"
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = ["6938fd4d98bab03faadb97b34396831e3780aea1", "1c58a3a8518e8759bf075b76b750d4f2df264fcd"]
}

# ---------- 3. Rol que asume GitHub Actions ----------
resource "aws_iam_role" "github" {
  name = "matriculas-github-actions"

  # Solo los workflows de ESTE repositorio pueden usar el rol
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = aws_iam_openid_connect_provider.github.arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = { "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com" }
        # Formato clásico (org/repo) y formato con IDs inmutables (org@id/repo@id).
        # Con los IDs, si alguien borra el repo y crea otro con el mismo nombre, no hereda el acceso.
        StringLike = { "token.actions.githubusercontent.com:sub" = [
          "repo:${var.github_repo}:*",
          "${var.github_sub_inmutable}:*",
        ] }
      }
    }]
  })
}

# Permisos del pipeline: solo los servicios que usa la aplicación de matrículas.
# En una empresa se afinarían todavía más, recurso a recurso.
resource "aws_iam_role_policy" "github" {
  name = "matriculas-despliegue"
  role = aws_iam_role.github.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ServiciosDeMatriculas"
        Effect = "Allow"
        Action = [
          "s3:*",
          "dynamodb:*",
          "lambda:*",
          "apigateway:*",
          "logs:*",
          "cloudwatch:*",
          "sns:*",
          "cognito-idp:*",
          "cloudfront:*",
        ]
        Resource = "*"
      },
      {
        Sid    = "SoloRolesDeMatriculas"
        Effect = "Allow"
        Action = [
          "iam:GetRole",
          "iam:CreateRole",
          "iam:DeleteRole",
          "iam:TagRole",
          "iam:UntagRole",
          "iam:UpdateAssumeRolePolicy",
          "iam:PassRole",
          "iam:GetRolePolicy",
          "iam:PutRolePolicy",
          "iam:DeleteRolePolicy",
          "iam:ListRolePolicies",
          "iam:ListAttachedRolePolicies",
          "iam:AttachRolePolicy",
          "iam:DetachRolePolicy",
          "iam:ListInstanceProfilesForRole",
        ]
        Resource = "arn:aws:iam::${local.account_id}:role/matriculas-*"
      },
      {
        Sid    = "SoloClavesDeMatriculas"
        Effect = "Allow"
        Action = [
          "ssm:PutParameter",
          "ssm:GetParameter",
          "ssm:GetParameters",
          "ssm:DeleteParameter",
          "ssm:AddTagsToResource",
          "ssm:RemoveTagsFromResource",
          "ssm:ListTagsForResource",
        ]
        Resource = "arn:aws:ssm:*:${local.account_id}:parameter/matriculas-*"
      },
      {
        Sid      = "ListarParametros"
        Effect   = "Allow"
        Action   = ["ssm:DescribeParameters"]
        Resource = "*"
      },
    ]
  })
}

output "aws_role_arn" {
  description = "Copia este valor en la variable AWS_ROLE_ARN de GitHub."
  value       = aws_iam_role.github.arn
}

output "tf_state_bucket" {
  description = "Copia este valor en la variable TF_STATE_BUCKET de GitHub."
  value       = aws_s3_bucket.tfstate.bucket
}

output "aws_region" {
  description = "Copia este valor en la variable AWS_REGION de GitHub."
  value       = var.aws_region
}
