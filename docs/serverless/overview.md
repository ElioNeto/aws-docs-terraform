# Arquitetura Serverless na AWS

## O que é Serverless?
Modelo de execução onde a AWS gerencia toda a infraestrutura. Você escreve código e configura serviços, sem se preocupar com servidores.

## Stack Serverless Completa

| Camada | Serviço | Função |
|--------|---------|--------|
| Compute | AWS Lambda | Execução de código |
| API | API Gateway | Porta de entrada HTTP |
| Storage | S3 | Arquivos e assets |
| Database | DynamoDB | Banco NoSQL |
| Auth | Cognito | Autenticação |
| Orchestration | Step Functions | Workflows |
| Messaging | SQS/SNS | Filas e notificações |
| Analytics | Athena/Kinesis | Análise de dados |

## Exemplo: Aplicação Serverless Completa

```hcl
# API REST serverless com Lambda + DynamoDB + API Gateway + Cognito

resource "aws_dynamodb_table" "users" {
  name         = "users"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "user_id"

  attribute {
    name = "user_id"
    type = "S"
  }
}

resource "aws_lambda_function" "api" {
  filename      = "api.zip"
  function_name = "users-api"
  role          = aws_iam_role.lambda.arn
  handler       = "index.handler"
  runtime       = "nodejs18.x"

  environment {
    variables = {
      TABLE_NAME = aws_dynamodb_table.users.name
    }
  }
}

resource "aws_apigatewayv2_api" "http" {
  name          = "users-http-api"
  protocol_type = "HTTP"
}

resource "aws_apigatewayv2_integration" "lambda" {
  api_id               = aws_apigatewayv2_api.http.id
  integration_type     = "AWS_PROXY"
  integration_uri      = aws_lambda_function.api.invoke_arn
  payload_format_version = "2.0"
}

resource "aws_apigatewayv2_route" "get_users" {
  api_id    = aws_apigatewayv2_api.http.id
  route_key = "GET /users"
  target    = "integrations/${aws_apigatewayv2_integration.lambda.id}"
}

resource "aws_apigatewayv2_stage" "prod" {
  api_id      = aws_apigatewayv2_api.http.id
  name        = "prod"
  auto_deploy = true
}

resource "aws_lambda_permission" "apigw" {
  statement_id  = "AllowAPIGatewayInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.api.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.http.execution_arn}/*/*"
}

resource "aws_cognito_user_pool" "pool" {
  name = "users-pool"
}

resource "aws_cognito_user_pool_client" "client" {
  name         = "web-client"
  user_pool_id = aws_cognito_user_pool.pool.id
}

resource "aws_apigatewayv2_authorizer" "jwt" {
  api_id           = aws_apigatewayv2_api.http.id
  authorizer_type  = "JWT"
  name             = "cognito-auth"
  identity_sources = ["$request.header.Authorization"]

  jwt_configuration {
    audience = [aws_cognito_user_pool_client.client.id]
    issuer   = "https://cognito-idp.us-east-1.amazonaws.com/${aws_cognito_user_pool.pool.id}"
  }
}
```
