# ------------------------------------------------------------------
# Un solo punto de entrada: CloudFront.
#
#   https://xxxx.cloudfront.net/        --> bucket S3 privado (la web, con OAC)
#   https://xxxx.cloudfront.net/api/... --> API Gateway (sin caché)
#
# Web y API en el mismo dominio: el navegador no necesita CORS.
#
# - HTTPS: nadie en la WiFi puede leer ni cambiar la página por el camino
#   (por ejemplo, meterle un script que robe el token de secretaría).
# - El bucket no es público: solo CloudFront puede leerlo.
# - CloudFront añade cabeceras de seguridad (HSTS, anti-iframe...).
# ------------------------------------------------------------------

# El nombre lleva el ID de la cuenta porque los nombres de bucket son únicos en todo AWS.
resource "aws_s3_bucket" "web" {
  bucket        = "${local.name}-web-${data.aws_caller_identity.current.account_id}"
  force_destroy = true
}

# Todo bloqueado: desde Internet no se puede leer el bucket directamente
resource "aws_s3_bucket_public_access_block" "web" {
  bucket                  = aws_s3_bucket.web.id
  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = true
  restrict_public_buckets = true
}

# OAC: CloudFront firma sus peticiones a S3 para demostrar quién es
resource "aws_cloudfront_origin_access_control" "web" {
  name                              = "${local.name}-web"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

# Políticas gestionadas por AWS (no hay que mantenerlas)
data "aws_cloudfront_cache_policy" "optimizada" {
  name = "Managed-CachingOptimized" # respeta el Cache-Control de cada fichero
}

data "aws_cloudfront_response_headers_policy" "seguridad" {
  name = "Managed-SecurityHeadersPolicy" # HSTS, X-Frame-Options, nosniff...
}

data "aws_cloudfront_origin_request_policy" "todo_menos_host" {
  name = "Managed-AllViewerExceptHostHeader" # API Gateway necesita SU Host, no el de CloudFront
}

# ---------- Ruta /api/* hacia API Gateway ----------

# La API no se cachea nunca (TTL 0), pero la cabecera Authorization tiene que
# ir en la "clave de caché": es la forma de que CloudFront se la pase a la API.
resource "aws_cloudfront_cache_policy" "api" {
  name        = "${local.name}-api-sin-cache"
  comment     = "API: sin caché y con la cabecera Authorization (token de Cognito)"
  min_ttl     = 0
  default_ttl = 0
  max_ttl     = 1

  parameters_in_cache_key_and_forwarded_to_origin {
    enable_accept_encoding_gzip   = false
    enable_accept_encoding_brotli = false
    headers_config {
      header_behavior = "whitelist"
      headers {
        items = ["Authorization"]
      }
    }
    query_strings_config {
      query_string_behavior = "all"
    }
    cookies_config {
      cookie_behavior = "none"
    }
  }
}

# API Gateway espera /ciclos, no /api/ciclos: esta función quita el prefijo
resource "aws_cloudfront_function" "quitar_api" {
  name    = "${local.name}-quitar-api"
  runtime = "cloudfront-js-2.0"
  comment = "Quita /api del principio de la ruta antes de llamar a API Gateway"
  publish = true
  code    = <<-JS
    function handler(event) {
      var request = event.request;
      request.uri = request.uri.replace(/^\/api/, "") || "/";
      return request;
    }
  JS
}

resource "aws_cloudfront_distribution" "web" {
  comment             = "Web de matrículas (${var.environment})"
  enabled             = true
  is_ipv6_enabled     = true
  http_version        = "http2and3"
  default_root_object = "index.html"
  price_class         = "PriceClass_100" # solo Europa y Norteamérica: lo más barato

  origin {
    origin_id                = "s3-web"
    domain_name              = aws_s3_bucket.web.bucket_regional_domain_name
    origin_access_control_id = aws_cloudfront_origin_access_control.web.id
  }

  origin {
    origin_id   = "api"
    domain_name = replace(aws_apigatewayv2_api.this.api_endpoint, "https://", "")

    custom_origin_config {
      http_port              = 80
      https_port             = 443
      origin_protocol_policy = "https-only"
      origin_ssl_protocols   = ["TLSv1.2"]
    }
  }

  # /api/* -> API Gateway. Va antes que el comportamiento por defecto (la web).
  ordered_cache_behavior {
    path_pattern             = "/api/*"
    target_origin_id         = "api"
    viewer_protocol_policy   = "https-only"
    allowed_methods          = ["GET", "HEAD", "OPTIONS", "PUT", "POST", "PATCH", "DELETE"]
    cached_methods           = ["GET", "HEAD"]
    compress                 = true
    cache_policy_id          = aws_cloudfront_cache_policy.api.id
    origin_request_policy_id = data.aws_cloudfront_origin_request_policy.todo_menos_host.id

    function_association {
      event_type   = "viewer-request"
      function_arn = aws_cloudfront_function.quitar_api.arn
    }
  }

  default_cache_behavior {
    target_origin_id           = "s3-web"
    viewer_protocol_policy     = "redirect-to-https" # http:// se redirige a https://
    allowed_methods            = ["GET", "HEAD"]
    cached_methods             = ["GET", "HEAD"]
    compress                   = true
    cache_policy_id            = data.aws_cloudfront_cache_policy.optimizada.id
    response_headers_policy_id = data.aws_cloudfront_response_headers_policy.seguridad.id
  }

  # Por defecto CloudFront guarda 10 s las respuestas de error. Para la API no:
  # un fallo arreglado tiene que verse al momento.
  dynamic "custom_error_response" {
    for_each = [400, 403, 404, 405, 500, 501, 502, 503, 504]
    content {
      error_code            = custom_error_response.value
      error_caching_min_ttl = 0
    }
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  # Certificado de *.cloudfront.net. Con un dominio propio se pondría uno de ACM.
  viewer_certificate {
    cloudfront_default_certificate = true
  }
}

# Solo ESTA distribución de CloudFront puede leer el bucket
resource "aws_s3_bucket_policy" "web" {
  bucket = aws_s3_bucket.web.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "SoloCloudFront"
      Effect    = "Allow"
      Principal = { Service = "cloudfront.amazonaws.com" }
      Action    = "s3:GetObject"
      Resource  = "${aws_s3_bucket.web.arn}/*"
      Condition = { StringEquals = { "AWS:SourceArn" = aws_cloudfront_distribution.web.arn } }
    }]
  })

  depends_on = [aws_s3_bucket_public_access_block.web]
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

# index.html y config.js van con no-cache: CloudFront los revalida en cada visita y
# un despliegue se ve al momento. El logo sí se cachea un día.

# Configuración que lee la web: a qué API llamar y en qué entorno está
resource "aws_s3_object" "config" {
  bucket = aws_s3_bucket.web.id
  key    = "config.js"
  content = "window.MATRICULAS = ${jsonencode({
    apiUrl      = "/api" # mismo dominio que la web: CloudFront la manda a API Gateway
    environment = var.environment
    cognito = {
      region   = var.aws_region
      clientId = aws_cognito_user_pool_client.web.id
    }
  })};"
  content_type  = "application/javascript; charset=utf-8"
  cache_control = "no-cache"
}
