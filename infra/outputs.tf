output "web_url" {
  description = "Web de matrículas para alumnos."
  value       = "http://${aws_s3_bucket_website_configuration.web.website_endpoint}"
}

output "secretaria_url" {
  description = "La misma web en modo secretaría: aceptar o rechazar matrículas."
  value       = "http://${aws_s3_bucket_website_configuration.web.website_endpoint}/?secretaria=1"
}

output "api_url" {
  description = "URL de la API de matrículas."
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
