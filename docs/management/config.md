# AWS Config

## O que é?
Serviço que **avalia e monitora** conformidade dos recursos AWS contra regras definidas.

## Características
- **Config Rules:** Regras gerenciadas e customizadas
- **Conformance Packs:** Pacotes de regras pré-definidos
- **Configuration History:** Histórico completo de alterações
- **Configuration Snapshot:** Estado atual de todos os recursos
- **Multi-account aggregation:** Visão centralizada (Aggregator)

## Casos de Uso
- Compliance automatizado (PCI, HIPAA, ISO)
- Monitoramento de regras de segurança
- Detecção de recursos não conformes
- Auditoria de configuração
- Governança de infraestrutura

## Exemplo Terraform

```hcl
resource "aws_config_configuration_recorder" "main" {
  name     = "config-recorder"
  role_arn = aws_iam_role.config.arn

  recording_group {
    all_supported                 = true
    include_global_resource_types = true
  }
}

resource "aws_config_delivery_channel" "main" {
  name           = "config-delivery"
  s3_bucket_name = aws_s3_bucket.config.id
  sns_topic_arn  = aws_sns_topic.config_alerts.arn

  snapshot_delivery_properties {
    delivery_frequency = "TwentyFour_Hours"
  }
}

resource "aws_config_config_rule" "s3_public" {
  name = "s3-bucket-public-read-prohibited"

  source {
    owner             = "AWS"
    source_identifier = "S3_BUCKET_PUBLIC_READ_PROHIBITED"
  }

  tags = {
    Name = "Rule-S3-Public"
  }
}

resource "aws_config_config_rule" "encrypted_volumes" {
  name = "ec2-volume-encryption-check"

  source {
    owner             = "AWS"
    source_identifier = "ENCRYPTED_VOLUMES"
  }
}
```
