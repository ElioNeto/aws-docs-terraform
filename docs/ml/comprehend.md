# Amazon Comprehend

## O que é?
Serviço de **Processamento de Linguagem Natural (NLP)** que extrai insights de texto.

## Características
- **Sentiment analysis:** Positivo, Negativo, Neutro, Misto
- **Entity recognition:** Pessoas, lugares, organizações, datas
- **Key phrases:** Frases-chave do texto
- **Language detection:** Detecta idioma automaticamente
- **Topic modeling:** Identifica tópicos em documentos
- **Custom classification:** Classificação customizada

## Casos de Uso
- Análise de sentimento em redes sociais e reviews
- Extração de entidades de documentos
- Classificação automática de tickets de suporte
- Análise de feedback de clientes
- Mineração de contratos e documentos legais

## Exemplo Terraform

```hcl
resource "aws_comprehend_entity_recognizer" "custom" {
  name = "reconhecedor-medico"
  data_access_role_arn = aws_iam_role.comprehend.arn
  language_code = "pt"

  input_data_config {
    entity_types {
      type = "MEDICAMENTO"
    }
    documents {
      s3_uri = "s3://meu-bucket-treino/documentos/"
    }
    entity_list {
      s3_uri = "s3://meu-bucket-treino/entidades/"
    }
  }
}
```
