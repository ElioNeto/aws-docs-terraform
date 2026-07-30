# Amazon Bedrock

## O que é?
Serviço **serverless** para acessar modelos de **IA Generativa** de provedores líderes via API.

## Características
- **Foundation Models:** Claude (Anthropic), Llama (Meta), Titan (AWS), Stable Diffusion, Mistral
- **Agents:** Criação de agentes de IA com ferramentas
- **Knowledge Bases:** RAG (Retrieval Augmented Generation) integrado
- **Guardrails:** Filtros de conteúdo e segurança
- **Customization:** Fine-tuning com dados próprios
- **Provisioned Throughput:** Capacidade dedicada

## Casos de Uso
- Chatbots e assistentes inteligentes
- Geração de conteúdo e copywriting
- Análise e resumo de documentos
- Extração de dados de PDFs
- Geração de código e SQL

## Exemplo Terraform

```hcl
resource "aws_bedrock_model_invocation_logging_configuration" "logging" {
  logging_config {
    text_data_delivery_enabled = true
    image_data_delivery_enabled = true
    embedding_data_delivery_enabled = true

    s3_config {
      bucket_name = aws_s3_bucket.bedrock_logs.id
      key_prefix  = "bedrock-logs"
    }
  }
}

resource "aws_bedrock_agent_knowledge_base" "docs" {
  name     = "base-conhecimento"
  role_arn = aws_iam_role.bedrock.arn

  knowledge_base_configuration {
    type = "VECTOR"

    vector_knowledge_base_configuration {
      embedding_model_arn = "arn:aws:bedrock:us-east-1::foundation-model/amazon.titan-embed-text-v1"
    }
  }

  storage_configuration {
    type = "RDS"
    rds_configuration {
      resource_arn = aws_rds_cluster.aurora.arn
      credentials_secret_arn = aws_secretsmanager_secret.rds_credentials.arn
      database_name = "bedrock_knowledge_base"
      field_mapping {
        primary_key_field     = "id"
        text_field           = "chunk"
        metadata_field       = "metadata"
      }
    }
  }
}
```
