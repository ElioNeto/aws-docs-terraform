# Amazon SQS (Simple Queue Service)

## O que é?
Serviço de **filas de mensagens** totalmente gerenciado. Desacopla microsserviços e sistemas distribuídos.

## Características
- **Standard:** Alta throughput, best-effort ordering, at-least-once delivery
- **FIFO:** Ordem estrita, exactly-once processing
- **Dead Letter Queue:** Mensagens não processadas vão para DLQ
- **Delay queues:** Atraso na entrega de mensagens
- **Long polling:** Reduz custos com polling eficiente
- **Encryption:** SSE com KMS

## Casos de Uso
- Desacoplamento de microsserviços
- Processamento assíncrono de tarefas
- Buffer para picos de tráfego
- Integração entre sistemas
- Filas de pedidos e pagamentos

## Exemplo Terraform

```hcl
resource "aws_sqs_queue" "pedidos" {
  name                        = "fila-pedidos"
  delay_seconds              = 0
  max_message_size           = 262144
  message_retention_seconds  = 345600
  receive_wait_time_seconds  = 10
  visibility_timeout_seconds = 60

  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.pedidos_dlq.arn
    maxReceiveCount     = 3
  })

  tags = {
    Name = "Fila-Pedidos"
  }
}

resource "aws_sqs_queue" "pedidos_dlq" {
  name = "fila-pedidos-dlq"
}

resource "aws_sqs_queue_policy" "pedidos_policy" {
  queue_url = aws_sqs_queue.pedidos.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Service = "s3.amazonaws.com"
        }
        Action   = "sqs:SendMessage"
        Resource = aws_sqs_queue.pedidos.arn
      }
    ]
  })
}
```
