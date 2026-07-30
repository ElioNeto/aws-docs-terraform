# Amazon DynamoDB

## O que é?
Banco de dados **NoSQL** de chave-valor e documento, com latência de milissegundos em qualquer escala. Totalmente gerenciado, serverless e replicaçao multi-região.

## Modelo de Dados

| Conceito | Descrição | Exemplo |
|---|---|---|
| **Tabela** | Coleção de itens | `pedidos` |
| **Item** | Conjunto de atributos | `{pedido_id, cliente, total}` |
| **Chave de partição (PK)** | Distribui dados entre partições | `pedido_id` |
| **Chave de ordenação (SK)** | Ordena itens dentro da partição | `data_criacao` |
| **GSI** | Index alternativo (PK + SK diferentes) | `cliente_id` + `data` |
| **LSI** | Index alternativo (mesma PK, SK diferente) | `pedido_id` + `status` |

## Configuração Avançada

```hcl
resource "aws_dynamodb_table" "pedidos" {
  name         = "pedidos"
  billing_mode = "PAY_PER_REQUEST"

  hash_key  = "pk"
  range_key = "sk"

  attribute {
    name = "pk"
    type = "S"
  }

  attribute {
    name = "sk"
    type = "S"
  }

  attribute {
    name = "gsi_pk"
    type = "S"
  }

  attribute {
    name = "gsi_sk"
    type = "S"
  }

  # Global Secondary Index (múltiplos padrões de acesso)
  global_secondary_index {
    name            = "ClienteIndex"
    hash_key        = "gsi_pk"
    range_key       = "gsi_sk"
    projection_type = "ALL"
  }

  # Write Sharding para evitar hot keys
  # partition: {cliente_id}#{shard_id}

  # TTL para expiração automática (sessões, cache)
  ttl {
    attribute_name = "expires_at"
    enabled        = true
  }

  # Point-in-Time Recovery
  point_in_time_recovery {
    enabled = true
  }

  # Criptografia
  server_side_encryption {
    enabled     = true
    kms_key_arn = aws_kms_key.dynamodb.arn
  }

  tags = {
    Name        = "DynamoDB-Pedidos"
    Environment = "prod"
  }
}
```

## Padrões de Acesso (Single-Table Design)

```python
import boto3
from boto3.dynamodb.conditions import Key

dynamo = boto3.resource("dynamodb")
table = dynamo.Table("pedidos")

# Buscar pedido por ID (Query pela PK)
response = table.query(
    KeyConditionExpression=Key("pk").eq("pedido#123")
)

# Buscar pedidos de um cliente (Query pelo GSI)
response = table.query(
    IndexName="ClienteIndex",
    KeyConditionExpression=Key("gsi_pk").eq("cliente#456")
)

# Buscar pedidos em uma data específica
response = table.query(
    KeyConditionExpression=Key("pk").eq("pedido#123") &
        Key("sk").between("2024-01-01", "2024-01-31")
)
```

## DynamoDB Streams (CDC)

```hcl
resource "aws_dynamodb_table" "pedidos" {
  stream_enabled   = true
  stream_view_type = "NEW_AND_OLD_IMAGES"
}

# Processar mudanças com Lambda
resource "aws_lambda_event_source_mapping" "stream" {
  event_source_arn  = aws_dynamodb_table.pedidos.stream_arn
  function_name     = aws_lambda_function.processar.arn
  starting_position = "LATEST"
  batch_size        = 100
}
```

## DAX (In-Memory Cache)

```hcl
resource "aws_dax_cluster" "cache" {
  cluster_name       = "dax-pedidos"
  node_type          = "dax.r5.large"
  replication_factor = 3
  subnet_group_name  = aws_dax_subnet_group.main.name

  tags = { Name = "DAX-Cache" }
}
```

## Global Tables (Multi-Região)

```hcl
resource "aws_dynamodb_table" "global" {
  provider     = aws.us-east-1
  name         = "sessoes-globais"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "session_id"

  attribute {
    name = "session_id"
    type = "S"
  }
}

resource "aws_dynamodb_global_table" "global" {
  provider = aws.us-east-1
  table_name = aws_dynamodb_table.global.id

  replica {
    region_name = "us-west-2"
  }

  replica {
    region_name = "eu-west-1"
  }
}
```

## Capacity Planning

| Modo | Quando usar | Custo |
|---|---|---|
| **PAY_PER_REQUEST** | Tráfego imprevisível, picos variáveis | Paga por operação |
| **PROVISIONED** | Tráfego previsível, savings plans | Paga por capacidade reservada |
| **Auto Scaling** | Meio termo: ajusta provisionado | Custo base + escalabilidade |

```hcl
resource "aws_dynamodb_table" "provisioned" {
  billing_mode = "PROVISIONED"
  read_capacity  = 100
  write_capacity = 50
}
```

## Monitoramento

```hcl
# CloudWatch Metrics intrínsecas
resource "aws_cloudwatch_metric_alarm" "throttled" {
  alarm_name          = "dynamodb-throttled-requests"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "ThrottledRequests"
  namespace           = "AWS/DynamoDB"
  period              = 300
  statistic           = "Sum"
  threshold           = 10

  dimensions = {
    TableName = aws_dynamodb_table.pedidos.name
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
}
```

## Boas Práticas

- **Single-Table Design**: Uma tabela com GSIs vs múltiplas tabelas
- **Write Sharding**: Adicione sufixo aleatório à PK para distribuir carga
- **Hot Key Detection**: Monitore `ThrottledRequests` por partição
- **TTL automático**: Expire dados temporários sem custo de WCU
- **PITR ativado**: Restauração pontual sem custo até o restore
- **Streams + Lambda**: Event-driven para mudanças em tempo real
- **DAX**: Cache para workloads de leitura intensa (reduz latência para µs)
- **Global Tables**: Dados disponíveis em múltiplas regiões para DR
