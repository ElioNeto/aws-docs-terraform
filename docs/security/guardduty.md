# Amazon GuardDuty

## O que é?
Serviço de **detecção de ameaças** que monitora continuamente sua conta AWS usando Machine Learning.

## Fontes de Dados

| Fonte | O que detecta |
|---|---|
| **CloudTrail** | Acessos suspeitos, uso de credenciais comprometidas |
| **VPC Flow Logs** | Comunicação com IPs maliciosos, port scanning |
| **DNS Logs** | Domínios maliciosos, botnets, exfiltração de dados |
| **EKS Audit Logs** | Atividades suspeitas em clusters Kubernetes |
| **S3 Logs** | Acessos anômalos a buckets |
| **RDS Login** | Tentativas de login suspeitas |
| **Lambda** | Funções Lambda invocadas de fontes inesperadas |

## Configuração

```hcl
resource "aws_guardduty_detector" "main" {
  enable = true

  datasources {
    s3_logs {
      enable = true
    }

    kubernetes {
      audit_logs {
        enable = true
      }
    }

    malware_protection {
      scan_ec2_instance_with_findings {
        ebs_volumes {
          enable = true
        }
      }
    }
  }

  # Finding frequency
  finding_publishing_frequency = "FIFTEEN_MINUTES"

  tags = { Name = "GuardDuty-Detector" }
}

# Export findings para S3
resource "aws_guardduty_publishing_destination" "s3" {
  detector_id     = aws_guardduty_detector.main.id
  destination_arn = aws_s3_bucket.guardduty.arn
  kms_key_arn     = aws_kms_key.guardduty.arn
}

# Bucket para findings
resource "aws_s3_bucket" "guardduty" {
  bucket = "guardduty-findings-${data.aws_caller_identity.current.account_id}"
}

resource "aws_s3_bucket_versioning" "guardduty" {
  bucket = aws_s3_bucket.guardduty.id
  versioning_configuration { status = "Enabled" }
}
```

## Integração com EventBridge

```hcl
# Reagir a findings específicos
resource "aws_cloudwatch_event_rule" "guardduty_alert" {
  name        = "guardduty-critical-findings"
  description = "Alert on critical GuardDuty findings"

  event_pattern = jsonencode({
    source      = ["aws.guardduty"]
    detail_type = ["GuardDuty Finding"]
    detail = {
      severity = [7, 8, 8.0, 9, 10]  # Medium to Critical
    }
  })
}

resource "aws_cloudwatch_event_target" "sns" {
  rule = aws_cloudwatch_event_rule.guardduty_alert.name
  arn  = aws_sns_topic.security.arn
}

resource "aws_sns_topic" "security" {
  name = "security-alerts"
}

resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.security.arn
  protocol  = "email"
  endpoint  = "security@minhaempresa.com"
}
```

## Tipos de Finding (Severidade)

| Severidade | Nível | Exemplo |
|---|---|---|
| 0.1 - 1 | Low | Testes de reconhecimento |
| 2 - 3.9 | Medium | Port scanning, enumeração |
| 4 - 6.9 | High | Credenciais comprometidas, exfiltração |
| 7 - 8.9 | Critical | Acesso não autorizado confirmado |
| 10 | Critical | Instance com malware ativo |

## Multi-Conta

```hcl
resource "aws_guardduty_detector" "master" {
  provider = aws.master_account
  enable   = true
}

resource "aws_guardduty_organization_configuration" "org" {
  provider  = aws.master_account
  auto_enable = true
  detector_id = aws_guardduty_detector.master.id
  datasources {
    s3_logs { auto_enable = true }
    kubernetes { audit_logs { auto_enable = true } }
  }
}
```

## Custos

| Serviço | Custo |
|---|---|
| **CloudTrail analysis** | $4.00/GB de logs |
| **VPC Flow Logs** | $0.40/GB de logs |
| **DNS Logs** | $4.00/GB de logs |
| **S3 protection** | $0.01/GB de dados monitorados |

Média para conta típica: $10-50/mês

## Boas Práticas

- **Habilitar em todas as contas** da Organization
- **Exportar findings para S3** para retenção e análise (Athena)
- **EventBridge + SNS** para alertas em tempo real
- **Integração com Security Hub** para visão centralizada
- **Revisar findings periodicamente** (nem todo finding é ataque real)
- **Suppression rules** para falsos positivos conhecidos
- **Malware Protection** em EC2 para detectar agents maliciosos
