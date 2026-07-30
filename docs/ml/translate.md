# Amazon Translate

## O que é?
Serviço de **tradução automática** neural que produz traduções fluidas e naturais.

## Características
- **Idiomas:** 75+ idiomas suportados
- **Neural MT:** Tradução baseada em deep learning
- **Real-time:** Tradução em tempo real
- **Batch processing:** Tradução de documentos em lote
- **Custom terminology:** Glossários customizados
- **Active Custom Translation:** Aprende com correções manuais

## Casos de Uso
- Tradução de conteúdo de sites e apps
- Comunicação global (chat, email)
- Tradução de documentos e relatórios
- Localização de conteúdo
- Suporte multilíngue

## Exemplo Terraform

```hcl
resource "aws_lambda_function" "translate" {
  filename      = "translate.zip"
  function_name = "translate-document"
  role          = aws_iam_role.translate.arn
  handler       = "index.handler"
  runtime       = "python3.9"
}
```
