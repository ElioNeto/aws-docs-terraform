# AWS CloudTrail

## O que é?
Serviço que **audita todas as ações** realizadas na conta AWS. Registro completo de API calls.

## Características
- **Management Events:** Criação/alteração de recursos
- **Data Events:** Ações dentro de serviços (S3 GetObject, Lambda Invoke)
- **Insights:** Detecta atividades incomuns
- **Multi-region:** Logs de todas as regiões
- **Organization Trail:** Logs de múltiplas contas
- **Log file validation:** Verificação de integridade

## Casos de Uso
- Auditoria de segurança e compliance
- Investigação de incidentes
- Análise de alterações na infraestrutura
- Monitoramento de atividades suspeitas
- Conformidade com regulamentações (PCI, HIPAA, SOX)

## Exemplo Terraform

```hcl
resource "aws_cloudtrail" "main" {
  name                          = "audit-trail-global"
  s3_bucket_name                = aws_s3_bucket.cloudtrail.id
  include_global_service_events = true
  is_multi_region_trail         = true
  enable_log_file_validation    = true
  kms_key_id                    = aws_kms_key.cloudtrail.arn
  cloud_watch_logs_group_arn    = aws_cloudwatch_log_group.cloudtrail.arn
  cloud_watch_logs_role_arn     = aws_iam_role.cloudtrail.arn

  event_selector {
    read_write_type           = "All"
    include_management_events = true

    data_resource {
      type   = "AWS::S3::Object"
      values = ["arn:aws:s3:::meu-bucket-dados/"]
    }
  }

  tags = {
    Name = "CloudTrail-Auditoria"
  }
}

resource "aws_s3_bucket" "cloudtrail" {
  bucket = "logs-cloudtrail-minhaempresa"
}

resource "aws_s3_bucket_lifecycle_configuration" "cloudtrail" {
  bucket = aws_s3_bucket.cloudtrail.id

  rule {
    id     = "expirar-pos-7-anos"
    status = "Enabled"
    expiration {
      days = 2555
    }
  }
}
```
