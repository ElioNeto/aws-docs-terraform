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

## Best Practices

- **Princípio do Menor Privilégio:** Use políticas de acesso baseadas em IAM para restringir quem pode publicar e assinar tópicos.
- **Filtragem de Mensagens:** Utilize *Subscription Filter Policies* para enviar apenas as mensagens relevantes para cada assinante, reduzindo custos e processamento desnecessário.
- **DLQ em Produção:** Sempre configure uma *Dead Letter Queue* (SQS) para capturar mensagens que não puderam ser entregues após as tentativas de retry.
- **Monitoramento:** Use métricas do CloudWatch (`NumberOfMessagesPublished`, `NumberOfNotificationsFailed`) para criar alarmes de saúde.

## Troubleshooting

- **Mensagens não entregues:**
  - Verifique se a política de acesso (Access Policy) do tópico permite que o serviço emissor publique.
  - Verifique os logs de entrega (Delivery Status Logs) para identificar erros de endpoint.
- **Timeout em assinantes HTTP/Lambda:**
  - Verifique se o endpoint está respondendo dentro do tempo limite.
  - Aumente o *Delivery Retry Policy* se necessário.
- **Erros de permissão:**
  - Se estiver usando SQS como assinante, certifique-se de que a *Access Policy* da fila SQS permite que o SNS escreva nela.

