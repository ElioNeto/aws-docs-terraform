# Amazon CloudWatch

## O que é?
Serviço de **monitoramento e observabilidade** da AWS. Métricas, logs, alarmes e dashboards.

## Características
- **Metrics:** Coleta de métricas de serviços AWS e customizadas
- **Logs:** Centralização de logs com agente CloudWatch
- **Alarms:** Alarmes baseados em métricas com ações automáticas
- **Dashboards:** Painéis customizados
- **Logs Insights:** Consultas SQL-like em logs
- **Synthetics:** Monitoramento de URLs (Canary)
- **ServiceLens:** Mapa de serviços e tracing

## Casos de Uso
- Monitoramento de infraestrutura
- Alarmes de performance e disponibilidade
- Centralização de logs de aplicação
- Dashboards operacionais
- Monitoramento de APIs (uptime, latência)

## Exemplo Terraform

```hcl
resource "aws_cloudwatch_metric_alarm" "high_cpu" {
  alarm_name          = "CPU-Alta"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "CPUUtilization"
  namespace           = "AWS/EC2"
  period              = 300
  statistic           = "Average"
  threshold           = 80
  alarm_description   = "CPU acima de 80% por 10 minutos"
  alarm_actions       = [aws_sns_topic.alerts.arn]

  dimensions = {
    InstanceId = "i-0123456789abcdef0"
  }
}

resource "aws_cloudwatch_log_group" "app" {
  name              = "/ecs/app-producao"
  retention_in_days = 30

  tags = {
    Name = "Logs-App-Prod"
  }
}

resource "aws_cloudwatch_log_metric_filter" "errors" {
  name           = "ErrorCount"
  pattern        = "ERROR"
  log_group_name = aws_cloudwatch_log_group.app.name

  metric_transformation {
    name      = "ErrorCount"
    namespace = "AppMetrics"
    value     = "1"
  }
}

resource "aws_cloudwatch_dashboard" "main" {
  dashboard_name = "Dashboard-Producao"
  dashboard_body = jsonencode({
    widgets = [
      {
        type = "metric"
        properties = {
          metrics = [["AWS/EC2", "CPUUtilization", { stat = "Average" }]]
          period = 300
          stat   = "Average"
          region = "us-east-1"
          title  = "CPU Média"
        }
      }
    ]
  })
}
```
