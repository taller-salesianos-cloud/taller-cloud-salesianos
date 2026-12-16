output "web_url" {
  description = "Web de la encuesta (la que se abre con el QR)."
  value       = "http://${aws_s3_bucket_website_configuration.web.website_endpoint}"
}

output "projector_url" {
  description = "Vista para proyectar: QR grande y resultados en directo."
  value       = "http://${aws_s3_bucket_website_configuration.web.website_endpoint}/?proyector=1"
}

output "api_url" {
  description = "URL de la API de la encuesta."
  value       = aws_apigatewayv2_api.this.api_endpoint
}

output "dashboard_url" {
  description = "Panel de CloudWatch del entorno."
  value       = "https://${var.aws_region}.console.aws.amazon.com/cloudwatch/home?region=${var.aws_region}#dashboards/dashboard/${aws_cloudwatch_dashboard.this.dashboard_name}"
}

output "table_name" {
  description = "Tabla de DynamoDB con los votos."
  value       = aws_dynamodb_table.votes.name
}
