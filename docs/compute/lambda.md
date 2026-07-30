# AWS Lambda

## O que é?
Serviço **serverless** que executa código em resposta a eventos sem provisionar servidores. Você paga apenas pelo tempo de execução.

## Características
- **Runtimes:** Node.js, Python, Java, Go, Ruby, .NET
- **Trigger:** S3, SQS, SNS, API Gateway, DynamoDB Streams, CloudWatch Events
- **Tempo máximo:** 15 minutos por execução
- **Memória:** 128 MB a 10.240 MB
- **Concorrência:** Escala automaticamente

## Casos de Uso
- APIs REST via API Gateway
- Processamento de uploads no S3
- Limpeza e transformação de dados
- Automação de tarefas de infraestrutura
- Backends serverless

## Exemplo Terraform

```hcl
resource "aws_lambda_function" "my_function" {
  filename      = "lambda.zip"
  function_name = "processa-pedidos"
  role          = aws_iam_role.lambda_role.arn
  handler       = "index.handler"
  runtime       = "nodejs18.x"
  timeout       = 30
  memory_size   = 256

  environment {
    variables = {
      DB_HOST = "localhost"
      DB_NAME = "pedidos"
    }
  }
}

resource "aws_iam_role" "lambda_role" {
  name = "lambda-execution-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "lambda.amazonaws.com"
        }
      }
    ]
  })
}
```

## Exemplo com S3 Trigger

```hcl
resource "aws_s3_bucket" "uploads" {
  bucket = "meu-bucket-uploads"
}

resource "aws_lambda_function" "processa_arquivo" {
  filename      = "processa.zip"
  function_name = "processa-arquivo"
  role          = aws_iam_role.lambda_role.arn
  handler       = "processa.handler"
  runtime       = "python3.9"

  environment {
    variables = {
      DESTINO_BUCKET = aws_s3_bucket.processados.id
    }
  }
}

resource "aws_s3_bucket_notification" "bucket_notification" {
  bucket = aws_s3_bucket.uploads.id

  lambda_function {
    lambda_function_arn = aws_lambda_function.processa_arquivo.arn
    events              = ["s3:ObjectCreated:*"]
  }
}
```
