# Amazon Kinesis

## O que é?
Plataforma para **streaming de dados** em tempo real. Coleta, processa e analisa dados em movimento.

## Componentes
- **Kinesis Data Streams:** Ingestão de dados em tempo real (shards)
- **Kinesis Data Firehose:** Carrega streaming para S3, Redshift, OpenSearch
- **Kinesis Data Analytics:** Processa streaming com SQL ou Apache Flink
- **Kinesis Video Streams:** Streaming de vídeo para machine learning

## Casos de Uso
- Ingestão e análise de logs em tempo real
- Processamento de eventos de clickstream
- Métricas de aplicações em tempo real
- Alimentação de dashboards em tempo real
- Streaming de vídeo para ML (Rekognition)

## Exemplo Terraform

```hcl
resource "aws_kinesis_stream" "stream" {
  name             = "stream-eventos-site"
  shard_count      = 3
  retention_period = 24

  stream_mode_details {
    stream_mode = "PROVISIONED"
  }

  tags = {
    Name = "Kinesis-Eventos"
  }
}

resource "aws_kinesis_firehose_delivery_stream" "s3" {
  name        = "firehose-eventos-s3"
  destination = "extended_s3"

  extended_s3_configuration {
    bucket_arn         = aws_s3_bucket.eventos.arn
    role_arn           = aws_iam_role.firehose.arn
    buffer_size        = 5
    buffer_interval    = 60
    compression_format = "GZIP"
    prefix             = "eventos/dt=!{timestamp:yyyy-MM-dd}/"
    error_output_prefix = "erros/!{firehose:error-output-type}/"

    cloudwatch_logging_options {
      enabled = true
    }
  }

  kinesis_source_configuration {
    kinesis_stream_arn = aws_kinesis_stream.stream.arn
    role_arn           = aws_iam_role.firehose.arn
  }
}
```
