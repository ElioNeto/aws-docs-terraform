# Amazon API Gateway

## O que é?
Serviço para **criar, publicar e gerenciar APIs** em escala. Atua como porta de entrada para aplicações serverless e microsserviços.

## Características
- **Tipos:** REST API, HTTP API, WebSocket API
- **Integrações:** Lambda, HTTP, Step Functions, SQS, SNS, DynamoDB
- **Cache de API:** Reduz latência com caching
- **Rate limiting:** Proteção contra abusos com throttling
- **WAF:** Integração nativa
- **SDK generation:** Gera SDKs para iOS, Android, JS

## Casos de Uso
- APIs REST para aplicações serverless
- Backends para aplicações mobile
- APIs WebSocket para chat, notificações
- Gateway unificado para microsserviços
- Proxy para serviços legados

## Exemplo Terraform

```hcl
resource "aws_api_gateway_rest_api" "api" {
  name        = "API-Pedidos"
  description = "API para gerenciamento de pedidos"
}

resource "aws_api_gateway_resource" "pedidos" {
  rest_api_id = aws_api_gateway_rest_api.api.id
  parent_id   = aws_api_gateway_rest_api.api.root_resource_id
  path_part   = "pedidos"
}

resource "aws_api_gateway_method" "post_pedido" {
  rest_api_id   = aws_api_gateway_rest_api.api.id
  resource_id   = aws_api_gateway_resource.pedidos.id
  http_method   = "POST"
  authorization = "NONE"
}

resource "aws_api_gateway_integration" "lambda" {
  rest_api_id = aws_api_gateway_rest_api.api.id
  resource_id = aws_api_gateway_resource.pedidos.id
  http_method = aws_api_gateway_method.post_pedido.http_method
  type        = "AWS_PROXY"
  uri         = aws_lambda_function.criar_pedido.invoke_arn
}

resource "aws_api_gateway_deployment" "prod" {
  rest_api_id = aws_api_gateway_rest_api.api.id
  stage_name  = "prod"
}
```
