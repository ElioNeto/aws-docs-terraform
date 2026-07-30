# Amazon API Gateway

## O que é?
Serviço para **criar, publicar e gerenciar APIs** em escala. Atua como porta de entrada para aplicações serverless, microsserviços e sistemas legados.

## Tipos de API

| Tipo | Uso | Preço |
|---|---|---|
| **REST API** | APIs maduras, recursos avançados, WAF, caching, SDK | $3.50/milhão + |
| **HTTP API** | APIs simples, baixa latência, menor custo | $1.00/milhão |
| **WebSocket API** | Comunicação bidirecional em tempo real | $1.00/milhão msgs |

## HTTP API Completa

```hcl
resource "aws_apigatewayv2_api" "http" {
  name          = "api-pedidos"
  protocol_type = "HTTP"
  description   = "API de gerenciamento de pedidos"

  cors_configuration {
    allow_origins = ["https://app.minhaempresa.com", "https://admin.minhaempresa.com"]
    allow_methods = ["GET", "POST", "PUT", "DELETE", "PATCH"]
    allow_headers = ["Content-Type", "Authorization", "X-Request-ID"]
    expose_headers = ["X-Request-ID"]
    max_age       = 300
  }

  tags = { Name = "API-Pedidos" }
}

# Stage com logging
resource "aws_apigatewayv2_stage" "prod" {
  api_id      = aws_apigatewayv2_api.http.id
  name        = "prod"
  auto_deploy = true

  access_log_settings {
    destination_arn = aws_cloudwatch_log_group.api_gateway.arn
    format = jsonencode({
      requestId      = "$context.requestId"
      ip             = "$context.identity.sourceIp"
      requestTime    = "$context.requestTime"
      httpMethod     = "$context.httpMethod"
      routeKey       = "$context.routeKey"
      status         = "$context.status"
      responseLength = "$context.responseLength"
      error          = "$context.error.message"
      errorType      = "$context.error.responseType"
    })
  }
}

# CloudWatch Logs
resource "aws_cloudwatch_log_group" "api_gateway" {
  name              = "/aws/apigateway/${aws_apigatewayv2_api.http.name}"
  retention_in_days = 30
}

# Integração Lambda
resource "aws_apigatewayv2_integration" "lambda" {
  api_id               = aws_apigatewayv2_api.http.id
  integration_type     = "AWS_PROXY"
  integration_uri      = aws_lambda_function.api.invoke_arn
  payload_format_version = "2.0"

  timeout_milliseconds = 30000
}

# Rotas
resource "aws_apigatewayv2_route" "get_pedidos" {
  api_id    = aws_apigatewayv2_api.http.id
  route_key = "GET /pedidos"
  target    = "integrations/${aws_apigatewayv2_integration.lambda.id}"
}

resource "aws_apigatewayv2_route" "post_pedidos" {
  api_id    = aws_apigatewayv2_api.http.id
  route_key = "POST /pedidos"
  target    = "integrations/${aws_apigatewayv2_integration.lambda.id}"
}

resource "aws_apigatewayv2_route" "proxy" {
  api_id    = aws_apigatewayv2_api.http.id
  route_key = "ANY /{proxy+}"
  target    = "integrations/${aws_apigatewayv2_integration.lambda.id}"
}
```

## REST API (Recursos Avançados)

```hcl
resource "aws_api_gateway_rest_api" "rest" {
  name        = "API-REST"
  description = "API REST com recursos avançados"
  endpoint_configuration {
    types = ["REGIONAL"]
  }
}

# Modelo de validação
resource "aws_api_gateway_model" "pedido" {
  rest_api_id  = aws_api_gateway_rest_api.rest.id
  name         = "Pedido"
  content_type = "application/json"
  schema = jsonencode({
    type = "object"
    required = ["cliente", "total"]
    properties = {
      cliente = { type = "string", minLength = 3 }
      total   = { type = "number", minimum = 0 }
    }
  })
}

# Request Validator
resource "aws_api_gateway_request_validator" "validate" {
  rest_api_id = aws_api_gateway_rest_api.rest.id
  name        = "Validate Body"
  validate_request_body    = true
  validate_request_parameters = true
}

# API Key + Usage Plan
resource "aws_api_gateway_api_key" "external" {
  name = "chave-parceiro"
}

resource "aws_api_gateway_usage_plan" "plano" {
  name = "plano-basico"

  api_stages {
    api_id = aws_api_gateway_rest_api.rest.id
    stage  = "prod"
  }

  quota_settings {
    limit  = 10000
    period = "MONTH"
  }

  throttle_settings {
    burst_limit = 100
    rate_limit  = 50
  }
}

resource "aws_api_gateway_usage_plan_key" "key" {
  key_id        = aws_api_gateway_api_key.external.id
  key_type      = "API_KEY"
  usage_plan_id = aws_api_gateway_usage_plan.plano.id
}

# Cache de API (dados estáticos)
resource "aws_api_gateway_stage" "prod" {
  rest_api_id   = aws_api_gateway_rest_api.rest.id
  stage_name    = "prod"
  cache_cluster_enabled = true
  cache_cluster_size    = "0.5"
}
```

## WebSocket API (Tempo Real)

```hcl
resource "aws_apigatewayv2_api" "websocket" {
  name          = "chat-realtime"
  protocol_type = "WEBSOCKET"
  route_selection_expression = "$request.body.action"
}

resource "aws_apigatewayv2_integration" "connect" {
  api_id           = aws_apigatewayv2_api.websocket.id
  integration_type = "AWS_PROXY"
  integration_uri  = aws_lambda_function.connect.arn
}

resource "aws_apigatewayv2_route" "connect" {
  api_id    = aws_apigatewayv2_api.websocket.id
  route_key = "$connect"
  target    = "integrations/${aws_apigatewayv2_integration.connect.id}"
}
```

## Segurança

```hcl
# JWT Authorizer (Cognito)
resource "aws_apigatewayv2_authorizer" "jwt" {
  api_id           = aws_apigatewayv2_api.http.id
  authorizer_type  = "JWT"
  name             = "cognito-authorizer"
  identity_sources = ["$request.header.Authorization"]

  jwt_configuration {
    audience = [aws_cognito_user_pool_client.app.id]
    issuer   = "https://cognito-idp.us-east-1.amazonaws.com/${aws_cognito_user_pool.pool.id}"
  }
}

# Lambda Authorizer
resource "aws_apigatewayv2_authorizer" "lambda" {
  api_id           = aws_apigatewayv2_api.http.id
  authorizer_type  = "REQUEST"
  name             = "lambda-authorizer"
  authorizer_uri   = aws_lambda_function.authorizer.invoke_arn
  authorizer_credentials_arn = aws_iam_role.authorizer.arn
  identity_source  = ["$request.header.Authorization"]
}
```

## Custom Domain

```hcl
resource "aws_apigatewayv2_domain_name" "api" {
  domain_name = "api.minhaempresa.com"

  domain_name_configuration {
    certificate_arn = aws_acm_certificate.api.arn
    endpoint_type   = "REGIONAL"
    security_policy = "TLS_1_2"
  }
}

resource "aws_apigatewayv2_api_mapping" "api" {
  api_id      = aws_apigatewayv2_api.http.id
  domain_name = aws_apigatewayv2_domain_name.api.id
  stage       = aws_apigatewayv2_stage.prod.id
}
```

## Boas Práticas

- **Prefira HTTP API** sobre REST API a menos que precise de recursos avançados (50% mais barato, menor latência)
- **CORS**: configure apenas os origins necessários (não use `*`)
- **Request validation**: valide payload na borda antes de chegar ao Lambda
- **Usage plans**: limite taxa de chamadas por cliente (rate limit + quota)
- **WAF integrado**: proteja contra SQL injection e XSS
- **Logging**: ative access logs com formato JSON para análise
- **API Keys**: para parceiros externos (com usage plan)
- **JWT Authorizer**: prefira sobre Lambda Authorizer (menor custo, mais rápido)
- **Cache de API** para respostas que mudam com pouca frequência
