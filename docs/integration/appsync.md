# AWS AppSync

## O que é?
Serviço gerenciado de **GraphQL** que permite criar APIs flexíveis conectando a múltiplas fontes de dados.

## Características
- **GraphQL:** Query, Mutation, Subscription
- **Data sources:** DynamoDB, Lambda, RDS, HTTP, Elasticsearch
- **Real-time:** Subscriptions via WebSocket
- **Offline:** Suporte offline com sincronização automática
- **Security:** API Key, IAM, Cognito, OIDC
- **Caching:** Cache de respostas para reduzir latência

## Casos de Uso
- APIs GraphQL para mobile e web
- Aplicações com necessidade de dados em tempo real
- Backends para apps offline-first
- Agregação de múltiplas fontes de dados

## Exemplo Terraform

```hcl
resource "aws_appsync_graphql_api" "api" {
  name                = "api-graphql"
  authentication_type = "AMAZON_COGNITO_USER_POOLS"
  user_pool_config {
    user_pool_id = aws_cognito_user_pool.pool.id
  }

  schema = <<EOF
type Pedido {
  id: ID!
  cliente: String!
  total: Float!
  status: String!
}

type Query {
  getPedido(id: ID!): Pedido
  listPedidos: [Pedido]
}

type Mutation {
  criarPedido(cliente: String!, total: Float!): Pedido
}

type Subscription {
  onPedidoCriado: Pedido
    @aws_subscribe(mutations: ["criarPedido"])
}

schema {
  query: Query
  mutation: Mutation
  subscription: Subscription
}
EOF
}

resource "aws_appsync_datasource" "dynamodb" {
  api_id           = aws_appsync_graphql_api.api.id
  name             = "PedidosDB"
  type             = "AMAZON_DYNAMODB"
  service_role_arn = aws_iam_role.appsync.arn

  dynamodb_config {
    table_name = aws_dynamodb_table.pedidos.name
  }
}
```
