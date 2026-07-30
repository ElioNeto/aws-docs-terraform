# Amazon SNS (Simple Notification Service)

## O que é?
Serviço de **notificações pub/sub** totalmente gerenciado. Envia mensagens para múltiplos endpoints.

## Características
- **Topics:** Canais de comunicação pub/sub
- **Subscriptions:** Email, SMS, Lambda, SQS, HTTP/HTTPS, Mobile Push
- **Filtering:** Filtro por atributos de mensagem
- **Fan-out:** Uma mensagem para múltiplos destinos
- **Message ordering:** FIFO topics
- **DLQ:** Para mensagens não entregues

## Casos de Uso
- Alertas e notificações operacionais
- Fan-out para múltiplos sistemas
- Notificações push mobile
- Alertas de faturamento e segurança
- Integração com CloudWatch Alarms

## Exemplo Terraform

```hcl
resource "aws_sns_topic" "alerts" {
  name = "topic-alertas-producao"

  delivery_policy = jsonencode({
    http = {
      defaultHealthyRetryPolicy = {
        minDelayTarget = 20
        maxDelayTarget = 20
        numRetries     = 3
        numMaxDelayRetries = 0
        numNoDelayRetries  = 0
        numMinDelayRetries = 0
        backoffFunction = "linear"
      }
    }
  })

  tags = {
    Name = "Topic-Alertas"
  }
}

resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = "alerts@minhaempresa.com"
}

resource "aws_sns_topic_subscription" "lambda" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "lambda"
  endpoint  = aws_lambda_function.processa_alerta.arn
}

resource "aws_sns_topic_subscription" "sqs" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "sqs"
  endpoint  = aws_sqs_queue.alerts.arn
}
```
