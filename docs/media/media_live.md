# AWS Elemental MediaLive

## O que é?
Serviço para **transmissão de vídeo ao vivo** (live streaming) em escala global.

## Características
- **Inputs:** RTMP, RTP, HLS, MPEG-TS
- **Outputs:** HLS, DASH, RTMP, UDP
- **Resolutions:** SD a 4K
- **Statmux:** Multiplexação estatística
- **CloudWatch:** Monitoramento de health

## Casos de Uso
- Streaming ao vivo de eventos
- Canais de TV pela internet
- Transmissão de webinars e conferências
- Streaming de esportes ao vivo

## Exemplo Terraform

```hcl
resource "aws_media_live_channel" "live" {
  name            = "channel-live-eventos"
  input_specification {
    codec  = "AVC"
    resolution = "HD"
    maximum_bitrate = "MAX_20_MBPS"
  }
  channel_class = "STANDARD"
  role_arn      = aws_iam_role.medialive.arn

  destinations {
    settings {
      url = "s3://meu-bucket-live/output/"
    }
  }

  encoder_settings {
    audio_descriptions {
      audio_selector_name = "default"
      name                = "audio_1"
    }

    video_descriptions {
      name = "video_1"
    }
  }

  input_attachments {
    input_attachment_name = "input-source"
    input_id             = aws_media_live_input.source.id
  }
}
```
