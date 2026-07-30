# Amazon SQS (Simple Queue Service)

## O que é?
Serviço de **filas de mensagens** totalmente gerenciado. Desacopla microsserviços e sistemas distribuídos.

## Tipos de Fila

| Característica | **Standard** | **FIFO** |
|---|---|---|
| **Throughput** | Ilimitado | 3.000 msg/s (com batching) |
| **Ordenação** | Best-effort | Estrita (FIFO) |
| **Entrega** | At-least-once | Exactly-once |
| **Deduplicação** | Não | Sim (ID único) |
| **Sufixo** | - | `.fifo` |
| **Uso típico** | Workers, buffer, integração | Transações, pedidos, filas |

## Configuração Completa

```hcl
# Worker Queue (Standard)
resource "aws_sqs_queue" "worker" {
  name                        = "fila-pedidos"
  delay_seconds              = 0
  max_message_size           = 262144   # 256 KB
  message_retention_seconds  = 345600   # 4 dias
  receive_wait_time_seconds  = 20       # Long polling
  visibility_timeout_seconds = 300      # 5 min

  # Dead Letter Queue
  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.worker_dlq.arn
    maxReceiveCount     = 3
  })

  # Criptografia
  sqs_managed_sse_enabled = true

  tags = { Name = "fila-pedidos" }
}

# DLQ
resource "aws_sqs_queue" "worker_dlq" {
  name                       = "fila-pedidos-dlq"
  message_retention_seconds  = 1209600  # 14 dias

  tags = { Name = "fila-pedidos-dlq" }
}

# Fila FIFO (ordenada)
resource "aws_sqs_queue" "pedidos_fifo" {
  name                        = "pedidos.fifo"
  fifo_queue                 = true
  content_based_deduplication = true
  visibility_timeout_seconds  = 300
}
```

## Padrões de Integração

### SQS + Lambda

```hcl
resource "aws_lambda_event_source_mapping" "sqs_trigger" {
  event_source_arn = aws_sqs_queue.worker.arn
  function_name    = aws_lambda_function.worker.arn
  batch_size       = 10
  maximum_batching_window_in_seconds = 30
  maximum_retry_attempts = 3
}
```

### SQS + SNS (Fan-Out)

```hcl
resource "aws_sns_topic" "eventos" {
  name = "topic-eventos"
}

resource "aws_sns_topic_subscription" "fila1" {
  topic_arn = aws_sns_topic.eventos.arn
  protocol  = "sqs"
  endpoint  = aws_sqs_queue.fila_a.arn
}

resource "aws_sns_topic_subscription" "fila2" {
  topic_arn = aws_sns_topic.eventos.arn
  protocol  = "sqs"
  endpoint  = aws_sqs_queue.fila_b.arn
}
```

### SQS + ECS (Workers em Contêiner)

```hcl
resource "aws_ecs_task_definition" "worker" {
  container_definitions = jsonencode([
    {
      name      = "worker"
      image     = "worker:latest"
      environment = [
        { name = "QUEUE_URL", value = aws_sqs_queue.worker.id }
      ]
    }
  ])
}
```

### SQS + S3 Notification

```hcl
resource "aws_s3_bucket_notification" "upload" {
  bucket = aws_s3_bucket.uploads.id
  queue {
    queue_arn = aws_sqs_queue.processamento.arn
    events    = ["s3:ObjectCreated:*"]
  }
}
```

## Monitoramento

```hcl
resource "aws_cloudwatch_metric_alarm" "queue_depth" {
  alarm_name          = "sqs-fila-profunda"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "ApproximateNumberOfMessagesVisible"
  namespace           = "AWS/SQS"
  period              = 60
  statistic           = "Sum"
  threshold           = 1000

  dimensions = {
    QueueName = aws_sqs_queue.worker.name
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
}

resource "aws_cloudwatch_metric_alarm" "dlq_non_empty" {
  alarm_name          = "sqs-dlq-mensagens"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "ApproximateNumberOfMessagesVisible"
  namespace           = "AWS/SQS"
  period              = 300
  statistic           = "Sum"
  threshold           = 0

  dimensions = {
    QueueName = aws_sqs_queue.worker_dlq.name
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
}
```

## Custos

| Operação | Preço |
|---|---|
| **Standard** | $0.40 por 1M de requests |
| **FIFO** | $0.50 por 1M de requests |
| **Transferência (mesma região)** | Grátis |
| **Transferência (cross-region)** | $0.01/GB |
| **Retenção de dados** | Grátis até 14 dias |

## Boas Práticas

- **Long Polling** (`receive_wait_time_seconds = 20`) reduz custo e latência
- **Dead Letter Queue** configurada em produção (evita perda de mensagens)
- **Visibility Timeout** ajustado para 6x o tempo de processamento
- **Mensagens pequenas** (< 256 KB cada)
- **Batch processing** (10 mensagens por vez) reduz chamadas à API
- **Alarm na DLQ** para detectar falhas de processamento
- **FIFO** apenas quando ordenação estrita for necessária (custo maior)
- **SSE** habilitado para dados sensíveis
