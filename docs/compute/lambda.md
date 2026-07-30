# AWS Lambda

## O que é?
Serviço **serverless** que executa código em resposta a eventos sem provisionar servidores. Você paga apenas pelo tempo de execução e número de requisições.

## Limites Importantes

| Recurso | Limite |
|---|---|
| **Tempo máximo** | 15 minutos |
| **Memória** | 128 MB a 10.240 MB |
| **Tamanho do deployment** | 250 MB (via console) / 50 MB (.zip) |
| **Tamanho do layer** | 250 MB total (descompactado) |
| **Concorrência padrão** | 1.000 execuções simultâneas por região |
| **Tempo de execução** | 900 segundos (15 min) |
| **Variáveis de ambiente** | 4 KB no total |

## Runtimes Suportados

| Runtime | Versões |
|---|---|
| **Python** | 3.9, 3.10, 3.11, 3.12, 3.13 |
| **Node.js** | 18.x, 20.x, 22.x |
| **Java** | 11, 17, 21 |
| **Go** | 1.x |
| **Ruby** | 3.2, 3.3 |
| **.NET** | 6, 8 |
| **Custom** | Qualquer runtime via container image (até 10GB) |

## Padrões de Arquitetura

### 1. Trigger via SQS (Worker)

```hcl
resource "aws_lambda_function" "worker" {
  filename         = "worker.zip"
  function_name    = "processa-pedidos"
  role             = aws_iam_role.lambda.arn
  handler          = "worker.handler"
  runtime          = "python3.12"
  timeout          = 300
  memory_size      = 1024

  environment {
    variables = {
      TABLE_NAME = aws_dynamodb_table.pedidos.name
      BUCKET     = aws_s3_bucket.dados.id
      LOG_LEVEL  = "INFO"
    }
  }
}

resource "aws_lambda_event_source_mapping" "sqs" {
  event_source_arn = aws_sqs_queue.pedidos.arn
  function_name    = aws_lambda_function.worker.arn
  batch_size       = 10
  maximum_batching_window_in_seconds = 30
}

resource "aws_iam_role" "lambda" {
  name = "lambda-worker-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
    }]
  })
}
```

### 2. API REST com API Gateway

```hcl
resource "aws_apigatewayv2_api" "http" {
  name          = "api-pedidos"
  protocol_type = "HTTP"
}

resource "aws_apigatewayv2_integration" "lambda" {
  api_id               = aws_apigatewayv2_api.http.id
  integration_type     = "AWS_PROXY"
  integration_uri      = aws_lambda_function.api.invoke_arn
  payload_format_version = "2.0"
}

resource "aws_apigatewayv2_route" "post" {
  api_id    = aws_apigatewayv2_api.http.id
  route_key = "POST /pedidos"
  target    = "integrations/${aws_apigatewayv2_integration.lambda.id}"
}

resource "aws_lambda_permission" "apigw" {
  statement_id  = "AllowAPIGateway"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.api.function_name
  principal     = "apigateway.amazonaws.com"
}
```

### 3. Processamento de Arquivo no S3

```hcl
resource "aws_s3_bucket_notification" "upload" {
  bucket = aws_s3_bucket.uploads.id

  lambda_function {
    lambda_function_arn = aws_lambda_function.processa.arn
    events              = ["s3:ObjectCreated:*"]
    filter_prefix       = "entrada/"
    filter_suffix       = ".csv"
  }
}
```

### 4. Scheduler com EventBridge

```hcl
resource "aws_cloudwatch_event_rule" "diario" {
  name                = "processamento-diario"
  description         = "Executa relatório diário"
  schedule_expression = "cron(0 8 * * ? *)"
}

resource "aws_cloudwatch_event_target" "lambda" {
  rule = aws_cloudwatch_event_rule.diario.name
  arn  = aws_lambda_function.relatorio.arn
}
```

## VPC e Networking

```hcl
resource "aws_lambda_function" "vpc_lambda" {
  vpc_config {
    subnet_ids         = var.private_subnet_ids
    security_group_ids = [aws_security_group.lambda.id]
  }
}
```

> **Nota:** Lambda em VPC tem cold start mais lento (+5s) devido à criação de ENI. Use **Provisioned Concurrency** se precisar de latência consistente.

## Performance: Provisioned Concurrency e SnapStart

```hcl
resource "aws_lambda_function" "api" {
  reserved_concurrent_executions = 20

  snap_start {
    apply_on = "PublishedVersions"
  }
}

resource "aws_lambda_provisioned_concurrency_config" "prod" {
  function_name                     = aws_lambda_function.api.function_name
  qualifier                         = aws_lambda_function.api.version
  provisioned_concurrent_executions = 5
}
```

## Lambda Layers (Dependências Compartilhadas)

```hcl
resource "aws_lambda_layer_version" "requests" {
  filename         = "requests-layer.zip"
  layer_name       = "python-requests"
  compatible_runtimes = ["python3.12", "python3.11"]

  source_code_hash = filebase64sha256("requests-layer.zip")
}

resource "aws_lambda_function" "app" {
  layers = [aws_lambda_layer_version.requests.arn]
}
```

## Monitoramento

```hcl
resource "aws_cloudwatch_log_group" "lambda" {
  name              = "/aws/lambda/${aws_lambda_function.worker.function_name}"
  retention_in_days = 30
}

resource "aws_cloudwatch_metric_alarm" "errors" {
  alarm_name          = "lambda-errors"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "Errors"
  namespace           = "AWS/Lambda"
  period              = 300
  statistic           = "Sum"
  threshold           = 5
  dimensions = {
    FunctionName = aws_lambda_function.worker.function_name
  }
}
```

## Boas Práticas

- **Mantenha as funções pequenas** — uma responsabilidade por função
- **Use layers** para dependências compartilhadas entre funções
- **Configure DLQ** para mensagens que falharam após todas as tentativas
- **Use variáveis de ambiente** para config (não hardcode)
- **Evite VPC** se não precisar acessar RDS/ElastiCache (cold start)
- **Provisioned Concurrency** para workloads sensíveis a latência
- **SnapStart** para Java/Python/Go (reduz cold start em até 90%)
- **Timeout adequado**: configure para o mínimo necessário (nunca o máximo)
