# Amazon Rekognition

## O que é?
Serviço de **visão computacional** que analisa imagens e vídeos usando ML pré-treinado.

## Características
- **Object detection:** Identifica objetos, cenas e conceitos
- **Facial analysis:** Detecção de faces, emoções, idade, gênero
- **Text detection:** Extração de texto de imagens (OCR)
- **Content moderation:** Detecção de conteúdo impróprio
- **Celebrity recognition:** Reconhecimento de celebridades
- **Custom Labels:** Crie modelos customizados

## Casos de Uso
- Moderação de conteúdo em redes sociais
- Busca visual em catálogos de produtos
- Verificação de identidade (face comparison)
- Análise de vídeo ao vivo (segurança)
- Extração de texto de documentos

## Exemplo Terraform

```hcl
resource "aws_lambda_function" "analyze_image" {
  filename      = "analyze.zip"
  function_name = "analyze-image"
  role          = aws_iam_role.rekognition.arn
  handler       = "index.handler"
  runtime       = "python3.9"
}
```
