# Amazon Polly

## O que é?
Serviço que **converte texto em fala** (Text-to-Speech) com vozes realistas.

## Características
- **Vozes:** 60+ vozes em 30+ idiomas
- **SSML:** Controle de pronúncia, tom e velocidade
- **Neural TTS:** Vozes ainda mais naturais
- **Speech Marks:** Metadados de timing para sincronização
- **Lexicon:** Dicionários customizados de pronúncia
- **Streaming:** Áudio em tempo real

## Casos de Uso
- Assistentes de voz e chatbots
- Audiolivros e narração automática
- Acessibilidade para deficientes visuais
- E-learning e treinamento
- IVR (Interactive Voice Response)

## Exemplo Terraform

```hcl
resource "aws_lambda_function" "text_to_speech" {
  filename      = "tts.zip"
  function_name = "text-to-speech"
  role          = aws_iam_role.polly.arn
  handler       = "index.handler"
  runtime       = "python3.9"

  environment {
    variables = {
      OUTPUT_BUCKET = aws_s3_bucket.audio.id
    }
  }
}
```
