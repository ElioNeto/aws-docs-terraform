# AWS Elemental MediaConvert

## O que é?
Serviço de **transcodificação de vídeo** baseado em arquivos, produção ready.

## Características
- **Formatos:** HLS, DASH, MP4, MXF, ProRes, etc
- **Resolutions:** SD, HD, 4K, 8K
- **ABR:** Adaptive Bitrate Streaming
- **DRM:** AES-128, Widevine, PlayReady, FairPlay
- **Captions:** Closed caption, subtitles
- **Scheduling:** Job queues com prioridade

## Casos de Uso
- Transcodificação de vídeos para streaming
- Processamento de conteúdo VOD (Video on Demand)
- Criação de thumbnails automáticas
- Adaptação de formato para múltiplos dispositivos

## Exemplo Terraform

```hcl
resource "aws_media_convert_queue" "main" {
  name  = "queue-video-prod"
  tags = { Name = "MediaConvert-Queue" }
}
```
