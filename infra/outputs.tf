output "web_url" {
  description = "Web de matrículas para alumnos."
  value       = "https://${aws_cloudfront_distribution.web.domain_name}"
}

output "secretaria_url" {
  description = "La misma web en modo secretaría: aceptar o rechazar matrículas."
  value       = "https://${aws_cloudfront_distribution.web.domain_name}/?secretaria=1"
}

output "api_url" {
  description = "URL de la API de matrículas, a través de CloudFront (la que usa la web)."
  value       = "https://${aws_cloudfront_distribution.web.domain_name}/api"
}

output "api_gateway_url" {
  description = "URL directa de API Gateway (sin pasar por CloudFront)."
  value       = aws_apigatewayv2_api.this.api_endpoint
}

output "dashboard_url" {
  description = "Panel de CloudWatch del entorno."
  value       = "https://${var.aws_region}.console.aws.amazon.com/cloudwatch/home?region=${var.aws_region}#dashboards/dashboard/${aws_cloudwatch_dashboard.this.dashboard_name}"
}

output "table_name" {
  description = "Tabla de DynamoDB con las matrículas."
  value       = aws_dynamodb_table.matriculas.name
}

output "cognito_client_id" {
  description = "Cliente de Cognito que usa la web para iniciar sesión."
  value       = aws_cognito_user_pool_client.web.id
}

output "usuarios_secretaria" {
  description = "Usuarios de secretaría y dónde está la contraseña de cada uno (cifrada en SSM). Para verla: aws ssm get-parameter --with-decryption --name <ruta> --query Parameter.Value --output text"
  value       = { for u, p in aws_ssm_parameter.secretaria : u => p.name }
}
