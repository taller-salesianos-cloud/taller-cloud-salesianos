# Bucket S3 con la web de matrículas, publicada como web estática.
# El nombre lleva el ID de la cuenta porque los nombres de bucket son únicos en todo AWS.
resource "aws_s3_bucket" "web" {
  bucket        = "${local.name}-web-${data.aws_caller_identity.current.account_id}"
  force_destroy = true
}

# Esta web es pública a propósito para el taller (riesgo aceptado y documentado).
# En un proyecto real se pondría CloudFront delante y el bucket sería privado.
resource "aws_s3_bucket_public_access_block" "web" {
  bucket                  = aws_s3_bucket.web.id
  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = false
  restrict_public_buckets = false
}

resource "aws_s3_bucket_policy" "web" {
  bucket = aws_s3_bucket.web.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "LecturaPublica"
      Effect    = "Allow"
      Principal = "*"
      Action    = "s3:GetObject"
      Resource  = "${aws_s3_bucket.web.arn}/*"
    }]
  })

  depends_on = [aws_s3_bucket_public_access_block.web]
}

resource "aws_s3_bucket_website_configuration" "web" {
  bucket = aws_s3_bucket.web.id

  index_document {
    suffix = "index.html"
  }
}

resource "aws_s3_object" "index" {
  bucket        = aws_s3_bucket.web.id
  key           = "index.html"
  source        = "${path.module}/../app/web/index.html"
  etag          = filemd5("${path.module}/../app/web/index.html")
  content_type  = "text/html; charset=utf-8"
  cache_control = "no-cache"
}

resource "aws_s3_object" "logo" {
  bucket        = aws_s3_bucket.web.id
  key           = "logo.png"
  source        = "${path.module}/../app/web/logo.png"
  etag          = filemd5("${path.module}/../app/web/logo.png")
  content_type  = "image/png"
  cache_control = "max-age=86400"
}

# Configuración que lee la web: a qué API llamar y en qué entorno está
resource "aws_s3_object" "config" {
  bucket = aws_s3_bucket.web.id
  key    = "config.js"
  content = "window.MATRICULAS = ${jsonencode({
    apiUrl      = aws_apigatewayv2_api.this.api_endpoint
    environment = var.environment
    cognito = {
      region   = var.aws_region
      clientId = aws_cognito_user_pool_client.web.id
    }
  })};"
  content_type  = "application/javascript; charset=utf-8"
  cache_control = "no-cache"
}
