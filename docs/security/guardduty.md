# Amazon GuardDuty

## O que é?
Serviço de **detecção de ameaças** que monitora continuamente por atividades maliciosas.

## Características
- **Fontes de dados:** CloudTrail, VPC Flow Logs, DNS logs, EKS audit logs
- **Machine Learning:** Detecta padrões anômalos
- **Threat Intelligence:** Listas de IPs e domínios maliciosos
- **Findings:** Resultados detalhados com severidade
- **Integração:** Lambda, EventBridge, Security Hub, SIEM

## Casos de Uso
- Monitoramento de segurança 24/7
- Detecção de comprometimento de credenciais
- Identificação de atividade maliciosa na VPC
- Compliance e auditoria de segurança

## Exemplo Terraform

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
  }
}

resource "aws_guardduty_publishing_destination" "s3" {
  detector_id     = aws_guardduty_detector.main.id
  destination_arn = aws_s3_bucket.guardduty_logs.arn
  kms_key_arn     = aws_kms_key.guardduty.arn
}
```
