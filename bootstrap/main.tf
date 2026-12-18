# ------------------------------------------------------------------
# BOOTSTRAP: se aplica UNA vez EN CADA CUENTA, desde tu portátil:
#   ./scripts/bootstrap.sh dev   (cuenta jag-dev)
#   ./scripts/bootstrap.sh pre   (cuenta jag-pre)
#   ./scripts/bootstrap.sh pro   (cuenta jag-prod)
#
# Cada entorno vive en su propia cuenta de AWS. En cada una crea:
#   1. El bucket S3 donde Terraform guarda el estado de ESE entorno.
#   2. La conexión OIDC entre GitHub y AWS (sin claves guardadas).
#   3. Dos roles para GitHub Actions:
#      - github-matriculas-plan:  solo LECTURA. Para los planes (también en PRs).
#      - github-matriculas-apply: despliega. SOLO lo puede usar el job del
#        environment de GitHub de este entorno (en pro, el que se aprueba).
#
# El estado de este bootstrap es local, un workspace por cuenta
# (terraform.tfstate.d/<entorno>/). No se sube a Git.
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

  # Si las credenciales son de otra cuenta, Terraform se niega a seguir
  allowed_account_ids = [var.aws_account_id]

  default_tags {
    tags = {
      Proyecto      = "matriculas-salesianos"
      Entorno       = var.entorno
      GestionadoPor = "terraform"
    }
  }
}

variable "entorno" {
  description = "Entorno de esta cuenta: dev, pre o pro."
  type        = string

  validation {
    condition     = contains(["dev", "pre", "pro"], var.entorno)
    error_message = "El entorno tiene que ser dev, pre o pro."
  }
}

variable "aws_account_id" {
  description = "Cuenta de AWS de este entorno. Terraform comprueba que las credenciales son de esta cuenta."
  type        = string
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
  description = "Repositorio de GitHub con formato organización/repo."
  type        = string
  default     = "taller-salesianos-cloud/taller-cloud-salesianos"
}

locals {
  account_id = var.aws_account_id

  # Formato clásico (org/repo) y formato con IDs inmutables (org@id/repo@id).
  # Con los IDs, si alguien borra el repo y crea otro con el mismo nombre, no hereda el acceso.
  prefijos_github = ["repo:${var.github_repo}", var.github_sub_inmutable]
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

# ---------- 3a. Rol de PLAN: solo lectura ----------
# Lo puede usar cualquier workflow del repo (también las Pull Requests):
# como solo lee, una rama no puede cambiar nada en AWS.
resource "aws_iam_role" "plan" {
  name = "github-matriculas-plan"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = aws_iam_openid_connect_provider.github.arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = { "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com" }
        StringLike   = { "token.actions.githubusercontent.com:sub" = [for p in local.prefijos_github : "${p}:*"] }
      }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "plan_lectura" {
  role       = aws_iam_role.plan.name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

# Lecturas que Terraform necesita y que ReadOnlyAccess no incluye
resource "aws_iam_role_policy" "plan_extra" {
  name = "lecturas-terraform"
  role = aws_iam_role.plan.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["cognito-idp:AdminGetUser", "cognito-idp:AdminListGroupsForUser"]
      Resource = "*"
    }]
  })
}

# ---------- 3b. Rol de APPLY: despliega ----------
# SOLO el job que corre en el environment de GitHub de ESTE entorno puede usarlo.
# En pro, ese job no arranca hasta que alguien lo aprueba: sin aprobación,
# no hay credenciales para tocar producción.
resource "aws_iam_role" "apply" {
  name = "github-matriculas-apply"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = aws_iam_openid_connect_provider.github.arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = { "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com" }
        StringLike   = { "token.actions.githubusercontent.com:sub" = [for p in local.prefijos_github : "${p}:environment:${var.entorno}"] }
      }
    }]
  })
}

# Permisos del despliegue: solo los servicios que usa la aplicación de matrículas.
# Los roles que puede tocar son los matriculas-* (los de las Lambdas). Los de
# GitHub se llaman github-matriculas-* a propósito: así no puede darse más
# permisos a sí mismo. En una empresa se afinaría todavía más, recurso a recurso.
resource "aws_iam_role_policy" "apply" {
  name = "matriculas-despliegue"
  role = aws_iam_role.apply.id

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

output "cuenta" {
  value = local.account_id
}

output "tf_state_bucket" {
  value = aws_s3_bucket.tfstate.bucket
}

output "rol_plan" {
  value = aws_iam_role.plan.arn
}

output "rol_apply" {
  value = aws_iam_role.apply.arn
}
