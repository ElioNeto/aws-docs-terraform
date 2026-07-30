# Amazon DynamoDB

## O que é?
Banco de dados **NoSQL** de chave-valor e documento, com latência de milissegundos em qualquer escala. Totalmente gerenciado e serverless.

## Características
- **Performance:** Latência consistente de milissegundos (single-digit ms)
- **Auto Scaling:** Ajusta capacidade automaticamente
- **DAX:** Cache in-memory para latência microssegundos
- **Streams:** Mudanças em tempo real para processamento
- **Backup:** On-demand e Point-in-Time Recovery (PITR)
- **Global Tables:** Replicação multi-região ativo-ativo

## Casos de Uso
- Aplicações serverless
- Catálogos de produtos
- Sessões de usuário
- Jogos online (leaderboards, estado do jogo)
- IoT (ingestão de dados em tempo real)
- Microservices

## Exemplo Terraform

```hcl
resource "aws_dynamodb_table" "pedidos" {
  name           = "pedidos"
  billing_mode   = "PAY_PER_REQUEST"
  hash_key       = "pedido_id"
  range_key      = "data_criacao"

  attribute {
    name = "pedido_id"
    type = "S"
  }

  attribute {
    name = "data_criacao"
    type = "S"
  }

  attribute {
    name = "cliente_id"
    type = "S"
  }

  attribute {
    name = "status"
    type = "S"
  }

  global_secondary_index {
    name            = "ClienteIndex"
    hash_key        = "cliente_id"
    range_key       = "data_criacao"
    projection_type = "ALL"
  }

  local_secondary_index {
    name            = "StatusIndex"
    range_key       = "status"
    projection_type = "INCLUDE"
    non_key_attributes = ["total", "itens"]
  }

  ttl {
    attribute_name = "expira_em"
    enabled        = true
  }

  point_in_time_recovery {
    enabled = true
  }

  server_side_encryption {
    enabled     = true
    kms_key_arn = aws_kms_key.dynamodb.arn
  }

  tags = {
    Name = "Tabela-Pedidos"
  }
}

resource "aws_dynamodb_table" "sessoes" {
  name         = "sessoes-usuario"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "session_id"

  attribute {
    name = "session_id"
    type = "S"
  }

  ttl {
    attribute_name = "expires_at"
    enabled        = true
  }
}
```
