# Hardening de Segurança

Checklist de segurança Well-Architected para as propostas.

## 1. IAM Least Privilege

### Matrix por Workload

| Workload | Permissões Essenciais | Restrições |
|---|---|---|
| **EC2 / ECS Tasks** | S3 (bucket específico), SQS (fila específica), SSM GetParameter, CloudWatch Logs | Sem permissão de IAM, sem Delete*, sem modificação de SG |
| **Lambda Workers** | S3 read/write (prefixo), SQS ReceiveMessage/DeleteMessage, DynamoDB GetItem/PutItem | Sem acesso a KMS Admin, sem Lambda* (outras funções) |
| **API Gateway + Lambda** | DynamoDB Query/GetItem, SQS SendMessage, SecretsManager GetValue | Sem Delete*, sem S3* (exceto bucket específico) |
| **Frontend (React)** | Apenas S3 GetObject (bucket estático) ou ALB target group register | Sem acesso a banco, filas ou secrets |
| **Batch** | S3 read/write, DynamoDB consulta, CloudWatch Logs | Sem acesso a VPC, sem IAM |

### Exemplo de Política Restrita (Worker)

```hcl
resource "aws_iam_policy" "worker_restricted" {
  name = "worker-restricted"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = ["sqs:ReceiveMessage", "sqs:DeleteMessage", "sqs:GetQueueAttributes"]
        Resource = ["arn:aws:sqs:us-east-1:123456789012:fila-pedidos"]
      },
      {
        Effect = "Allow"
        Action = ["s3:GetObject", "s3:PutObject"]
        Resource = ["arn:aws:s3:::bucket-dados/prefixo-workers/*"]
      },
      {
        Effect = "Allow"
        Action = ["ssm:GetParameter"]
        Resource = ["arn:aws:ssm:us-east-1:123456789012:parameter/app/*"]
      }
    ]
  })
}
```

## 2. Gerenciamento de Segredos

### Secrets Manager (preferencial)

```hcl
resource "aws_secretsmanager_secret" "db" {
  name = "producao/db/credentials"
  rotation_rules { automatically_after_days = 30 }
}

resource "aws_secretsmanager_secret_version" "db" {
  secret_id = aws_secretsmanager_secret.db.id
  secret_string = jsonencode({
    username = "admin"
    password = random_password.db.result
    host     = aws_db_instance.postgres.endpoint
  })
}
```

### SSM Parameter Store (SecureString — apenas para config não crítica)

```hcl
resource "aws_ssm_parameter" "app_config" {
  name  = "/app/producao/config"
  type  = "SecureString"
  value = jsonencode({ log_level = "INFO" })
}
```

**Regra:** Secrets Manager para credenciais rotacionáveis. SSM apenas para configs imutáveis.

## 3. Criptografia

### Em Repouso

| Serviço | Padrão | Recomendado |
|---|---|---|
| S3 | AES-256 (SSE-S3) | SSE-KMS com chave rotacionada |
| RDS / Aurora | AES-256 | KMS customer managed key |
| EBS | gp3 criptografado | KMS com chave dedicada |
| SQS | SSE-SQS | SSE-KMS |
| DynamoDB | AES-256 | KMS + TTL automático |

### Em Trânsito

```hcl
resource "aws_lb_listener" "https" {
  protocol    = "HTTPS"
  ssl_policy  = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn = aws_acm_certificate.site.arn
}
```

> TLS 1.2 mínimo, TLS 1.3 preferencial. Desabilitar TLS 1.0 e 1.1.

## 4. VPC Endpoints (PrivateLink)

Evita que tráfego para serviços AWS passe pela internet.

```hcl
resource "aws_vpc_endpoint" "s3" {
  vpc_id       = aws_vpc.main.id
  service_name = "com.amazonaws.us-east-1.s3"
}

resource "aws_vpc_endpoint" "dynamodb" {
  vpc_id       = aws_vpc.main.id
  service_name = "com.amazonaws.us-east-1.dynamodb"
}

resource "aws_vpc_endpoint" "ecr_api" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.us-east-1.ecr.api"
  vpc_endpoint_type = "Interface"
  subnet_ids        = aws_subnet.private[*].id
  security_group_ids = [aws_security_group.vpc_endpoint.id]
}

resource "aws_vpc_endpoint" "ecr_dkr" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.us-east-1.ecr.dkr"
  vpc_endpoint_type = "Interface"
  subnet_ids        = aws_subnet.private[*].id
  security_group_ids = [aws_security_group.vpc_endpoint.id]
}

resource "aws_vpc_endpoint" "logs" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.us-east-1.logs"
  vpc_endpoint_type = "Interface"
  subnet_ids        = aws_subnet.private[*].id
  security_group_ids = [aws_security_group.vpc_endpoint.id]
}
```

## 5. WAF + Shield

```hcl
resource "aws_wafv2_web_acl" "waf" {
  name  = "waf-producao"
  scope = "REGIONAL"
  default_action { allow {} }

  rule {
    name     = "AWS-AWSManagedRulesCommonRuleSet"
    priority = 0
    override_action { none {} }
    statement {
      managed_rule_group_statement {
        name        = "AWSManagedRulesCommonRuleSet"
        vendor_name = "AWS"
      }
    }
    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "AWSManagedRules"
      sampled_requests_enabled   = true
    }
  }

  rule {
    name     = "RateLimit"
    priority = 1
    action { block {} }
    statement {
      rate_based_statement {
        limit              = 2000
        aggregate_key_type = "IP"
      }
    }
    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "RateLimit"
      sampled_requests_enabled   = true
    }
  }
}

resource "aws_shield_protection" "alb" {
  name         = "alb-shield"
  resource_arn = aws_lb.main.arn
}
```

## 6. Backup e Disaster Recovery

| Serviço | Estratégia | Retention |
|---|---|---|
| RDS | Snapshots automáticos diários | 30-35 dias |
| Aurora | Backup contínuo (PITR) | 35 dias |
| S3 | Versionamento + CRR | Indefinido |
| DynamoDB | On-demand + PITR | 35 dias |
| EFS | Backup automático via policy | 30 dias |

## 7. Monitoramento de Segurança

```hcl
resource "aws_guardduty_detector" "main" {
  enable = true
}

resource "aws_cloudtrail" "main" {
  name                          = "audit-trail"
  s3_bucket_name                = aws_s3_bucket.cloudtrail.id
  include_global_service_events = true
  is_multi_region_trail         = true
  enable_log_file_validation    = true
}
```

## 8. CheckList Well-Architected (Security Pillar)

- [ ] IAM least privilege implementado
- [ ] Secrets Manager para credenciais
- [ ] Criptografia em repouso (KMS)
- [ ] Criptografia em trânsito (TLS 1.2+)
- [ ] VPC endpoints para serviços AWS
- [ ] WAF configurado (ALB / CloudFront)
- [ ] Shield Advanced habilitado
- [ ] CloudTrail multi-região ativo
- [ ] GuardDuty habilitado
- [ ] Snapshots automáticos de banco
- [ ] S3 Block Public Access ativo
- [ ] Security Groups restritos por CIDR/SG
- [ ] IAM Access Analyzer ativo
