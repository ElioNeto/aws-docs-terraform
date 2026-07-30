# Disaster Recovery & Backup

Runbook de DR para cenários de falha.

## RTO / RPO por Serviço

| Serviço | RTO (Recovery Time) | RPO (Recovery Point) | Estratégia |
|---|---|---|---|
| RDS / Aurora | ~5 min (Multi-AZ) | ~1 min (backup contínuo) | Multi-AZ + snapshots |
| EC2 | ~10 min | ~1 dia (AMI diária) | AMI + Auto Scaling |
| ECS / EKS | ~2 min | Instantâneo | Imagem em ECR + desired count |
| Lambda | Segundos (com Provisioned) | Instantâneo | Código versionado |
| S3 | Minutos | Varia (Cross-Region) | Versionamento + CRR |
| DynamoDB | ~5 min | ~1 min (PITR) | PITR + global tables |
| SQS | Minutos | Instantâneo | Redrive DLQ |
| ALB | Minutos | Instantâneo | Deletion protection |

## Backup por Proposta

### Proposta 1: Fargate

```hcl
# Snapshots automáticos do RDS
# Retention 30 dias (já configurado)

# S3 Cross-Region Replication
resource "aws_s3_bucket_replication" "data" {
  bucket = aws_s3_bucket.data.id
  role   = aws_iam_role.replication.arn

  rule {
    status = "Enabled"
    destination {
      bucket        = "arn:aws:s3:::backup-dr-us-west-2"
      storage_class = "STANDARD_IA"
    }
  }
}

# DynamoDB PITR
resource "aws_dynamodb_table" "state" {
  point_in_time_recovery {
    enabled = true
  }
}
```

### Proposta 2: EKS

- Velero para backup de volumes e recursos K8s
- etcd snapshots automáticos (gerenciado pela AWS)
- Imagens de contêiner em ECR (cross-region replication)

```bash
# Backup com Velero
velero install \
  --provider aws \
  --bucket velero-backups \
  --backup-location-config region=us-east-1 \
  --snapshot-location-config region=us-east-1

velero backup create diario --ttl 720h
```

### Proposta 3: Serverless

- Lambda: código versionado + aliases para rollback
- Aurora: PITR para qualquer ponto nos últimos 35 dias
- S3 + CloudFront: invalidate cache + versionamento

### Proposta 4: EC2

```hcl
# AMI automática com Lambda + EventBridge
resource "aws_cloudwatch_event_rule" "daily_ami" {
  name                = "daily-ami"
  schedule_expression = "cron(0 3 * * ? *)"
}
```

## Runbook de DR

### Cenário 1: Falha de AZ

**Sintomas:** RDS em Multi-AZ faz failover, instâncias EC2 em uma AZ ficam indisponíveis.

**Ação:**
1. RDS faz failover automaticamente (~1-2 min)
2. Auto Scaling cria novas instâncias em AZs saudáveis
3. ALB redireciona tráfego automaticamente
4. **Recuperação total em ~5 minutos**

### Cenário 2: Região inteira indisponível

**Sintomas:** Console AWS inacessível, todos os serviços em `us-east-1` fora do ar.

**Ação:**

```bash
# 1. Alterar DNS para região secundária
# Atualizar Route 53 para apontar para o ALB em us-west-2

# 2. Promover Aurora Global Database para primário
aws rds failover-global-cluster \
  --global-cluster-identifier aurora-global \
  --target-db-cluster-identifier arn:aws:rds:us-west-2:...:cluster/aurora-dr

# 3. Aumentar desired count no ECS/EKS
aws ecs update-service \
  --cluster cluster-dr \
  --service app-service \
  --desired-count 3

# 4. Validar
curl -f https://dr.minhaempresa.com.br/health
```

**RTO total estimado:** 15-30 minutos

## Plano de Teste de DR

| Teste | Frequência | Descrição |
|---|---|---|
| Failover RDS | Trimestral | Forçar failover Multi-AZ |
| Restore de snapshot | Trimestral | Restaurar RDS de snapshot |
| Recriação de ECS | Semestral | Destruir e recriar service |
| Teste de DR total | Anual | Executar runbook completo |
