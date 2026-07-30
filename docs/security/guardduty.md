# Amazon GuardDuty

## O que é?

GuardDuty é um serviço de detecção de ameaças que monitora continuamente sua conta AWS usando Machine Learning, análise de comportamento e threat intelligence. Ele detecta atividades maliciosas que você não perceberia em meio a milhares de eventos normais.

## Como funciona

```mermaid
graph LR
    CT["CloudTrail Logs"] --> GD["GuardDuty Detector"]
    VPC["VPC Flow Logs"] --> GD
    DNS["DNS Logs"] --> GD
    EKS["EKS Audit Logs"] --> GD
    RDS["RDS Login Events"] --> GD
    S3["S3 Data Events"] --> GD
    GD --> Finding["GuardDuty Finding"]
    Finding --> EB["EventBridge Rule"]
    EB --> SNS["SNS Alerts"]
    EB --> Lambda["Lambda Response"]
    Finding --> S3_export["S3 (Retention)"]
```

## Fontes de Dados

| Fonte | O que detecta |
|---|---|
| **CloudTrail Management** | Acessos suspeitos, uso de credenciais comprometidas |
| **CloudTrail S3** | Acessos anômalos a dados (exfiltração) |
| **VPC Flow Logs** | Comunicação com IPs maliciosos, port scanning |
| **DNS Logs** | Domínios maliciosos, botnets, exfiltração via DNS tunneling |
| **EKS Audit Logs** | Atividades suspeitas no cluster Kubernetes |
| **RDS Login** | Brute force, login suspeito |
| **Lambda** | Funções invocadas de fontes inesperadas |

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

  finding_publishing_frequency = "FIFTEEN_MINUTES"

  tags = { Name = "GuardDuty-Main" }
}

# Export findings para S3 (retenção e análise)
resource "aws_guardduty_publishing_destination" "s3" {
  detector_id     = aws_guardduty_detector.main.id
  destination_arn = aws_s3_bucket.guardduty.arn
  kms_key_arn     = aws_kms_key.guardduty.arn
}

resource "aws_s3_bucket" "guardduty" {
  bucket = "guardduty-findings-${data.aws_caller_identity.current.account_id}"
}
```

### Multi-Conta (Organization)

```hcl
resource "aws_guardduty_detector" "master" {
  provider = aws.master
  enable   = true
}

resource "aws_guardduty_organization_admin_account" "admin" {
  admin_account_id = data.aws_caller_identity.master.account_id
}

resource "aws_guardduty_organization_configuration" "org" {
  auto_enable = true
  detector_id = aws_guardduty_detector.master.id

  datasources {
    s3_logs { auto_enable = true }
    kubernetes { audit_logs { auto_enable = true } }
    malware_protection {
      scan_ec2_instance_with_findings {
        ebs_volumes { auto_enable = true }
      }
    }
  }
}
```

### Notificações (EventBridge + SNS)

```hcl
# Filtrar apenas findings críticos
resource "aws_cloudwatch_event_rule" "guardduty_critical" {
  name        = "guardduty-critical-findings"
  description = "Alert on critical GuardDuty findings"

  event_pattern = jsonencode({
    source      = ["aws.guardduty"]
    detail_type = ["GuardDuty Finding"]
    detail = {
      severity = [7, 8, 9, 10]
    }
  })
}

resource "aws_cloudwatch_event_target" "sns" {
  rule = aws_cloudwatch_event_rule.guardduty_critical.name
  arn  = aws_sns_topic.security.arn
}

resource "aws_sns_topic" "security" {
  name = "security-alerts"
}

# Responder automaticamente a certos findings
resource "aws_cloudwatch_event_target" "lambda" {
  rule = aws_cloudwatch_event_rule.guardduty_critical.name
  arn  = aws_lambda_function.respond.arn
}
```

## Tipos de Finding

| Severidade | Nível | Exemplos |
|---|---|---|
| 0.1 - 0.9 | **Low** | Recon:PortProbeUnprotectedPort |
| 1 - 3.9 | **Medium** | Recon:EC2/PortProbeEMR, Behavior:IAM/UserAnomalous |
| 4 - 6.9 | **High** | UnauthorizedAccess:EC2/SSHBruteForce, CryptoCurrency:EC2/BitcoinToolB!DNS |
| 7 - 8.9 | **Critical** | UnauthorizedAccess:IAM/User, PrivilegeEscalation:IAM/User |
| 10 | **Critical** | Execution:EC2/SuspiciousBinary, Malware:EC2/BitcoinMining |

**Na prática:** Médio-alto (4+) merece investigação. Crítico (7+) requer ação imediata.

## Análise de Findings no S3 (Athena)

```sql
CREATE EXTERNAL TABLE guardduty_findings (
  accountId STRING,
  region STRING,
  severity DOUBLE,
  type STRING,
  description STRING,
  service STRUCT<
    action:STRUCT<actionType:STRING>,
    resourceRole:STRING
  >,
  resource STRUCT<
    resourceType:STRING,
    instanceDetails:STRING,
    bucketDetails:STRING
  >
)
ROW FORMAT SERDE 'org.openx.data.jsonserde.JsonSerDe'
LOCATION 's3://guardduty-findings-123456789012/';

SELECT
  type,
  severity,
  count(*) as total
FROM guardduty_findings
WHERE severity > 5
GROUP BY type, severity
ORDER BY total DESC;
```

## Preços

| Fonte | Custo |
|---|---|
| **CloudTrail** (primeiros 10k eventos/dia) | Grátis |
| **CloudTrail** (adicional) | $4.00/GB de logs |
| **VPC Flow Logs** | $0.40/GB de logs |
| **DNS Logs** | $4.00/GB de logs |
| **EKS Audit Logs** | $2.00/GB |
| **Malware Protection** | $1.00/GB de EBS scaneado |

**Média para conta típica:** $10-50/mês.

## Boas Práticas

1. **Habilitar em TODAS as contas** da Organization
2. **Exportar findings para S3** (retenção + análise Athena)
3. **EventBridge + SNS/Slack** para alertas em tempo real
4. **Suppression rules** para falsos positivos conhecidos
5. **Auto-responder Lambda** para bloquear SG de instância comprometida
6. **Malware Protection** ativado para EC2
7. **Revisão semanal** dos findings (nem tudo é ataque real)
8. **Integração com Security Hub** para visão centralizada
