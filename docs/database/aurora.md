# Amazon Aurora

## O que é?

Aurora é um banco relacional compatível com MySQL e PostgreSQL, mas com arquitetura própria que oferece performance 5x superior ao MySQL e 3x ao PostgreSQL padrão, storage auto-scaling até 128 TB, e failover em < 30 segundos.

## Arquitetura Interna

Diferente do RDS padrão (que usa EBS para storage), Aurora tem seu próprio motor de storage distribuído:

```
Aurora Cluster
├── Writer Instance (RW) → aceita leitura e escrita
│   ├── 1 writer (pode ter apenas 1)
├── Reader Instances (RO) → apenas leitura (até 15)
│   ├── Reader 1
│   ├── Reader 2
│   └── ...
└── Storage Layer (distribuído, 6 cópias em 3 AZs)
    ├── 4 cópias para leitura (eventualmente consistente)
    ├── 2 cópias para escrita (síncrono)
    └── Auto-healing: se um disco falha, dados são restaurados automaticamente
```

**6 cópias dos dados em 3 AZs.** Você perde no máximo 1 cópia sem impacto. Se perder 2, ainda lê mas não escreve.

## Aurora vs RDS

| Característica | RDS PostgreSQL | Aurora PostgreSQL |
|---|---|---|
| **Escrita** | 1 instância | 1 instância |
| **Leitura** | 5 read replicas (ASYNC) | **15 read replicas** |
| **Storage máximo** | 16 TB | **128 TB** |
| **Failover** | 30-120s | **< 30s** |
| **Latência de escrita** | ~5ms | ~1-2ms (storage distribuído) |
| **Custo** | $0.554/hora (r6g.large) | $0.665/hora (r6g.large) - ~20% mais caro |
| **Performance** | Baseline | 3x mais rápido que PostgreSQL padrão |

## Configuração

### Provisioned (com instâncias definidas)

```hcl
resource "aws_rds_cluster" "aurora" {
  cluster_identifier      = "aurora-prod"
  engine                  = "aurora-postgresql"
  engine_version          = "16.3"
  database_name           = "appdb"
  master_username         = "appadmin"
  master_password         = var.db_password

  vpc_security_group_ids  = [aws_security_group.aurora.id]
  db_subnet_group_name    = aws_db_subnet_group.main.name

  backup_retention_period      = 35
  preferred_backup_window      = "03:00-04:00"
  preferred_maintenance_window = "Mon:04:00-Mon:05:00"
  storage_encrypted            = true
  kms_key_id                   = aws_kms_key.aurora.arn
  deletion_protection          = true

  # Exportar logs para CloudWatch
  enabled_cloudwatch_logs_exports = ["postgresql", "audit"]

  tags = { Name = "Aurora-Cluster-Prod" }
}

# Writer (1 obrigatório)
resource "aws_rds_cluster_instance" "writer" {
  identifier         = "aurora-writer"
  cluster_identifier = aws_rds_cluster.aurora.id
  instance_class     = "db.r6g.large"
  engine             = aws_rds_cluster.aurora.engine
  engine_version     = aws_rds_cluster.aurora.engine_version
  publicly_accessible = false
}

# Readers (até 15)
resource "aws_rds_cluster_instance" "reader" {
  count              = 2
  identifier         = "aurora-reader-${count.index + 1}"
  cluster_identifier = aws_rds_cluster.aurora.id
  instance_class     = "db.r6g.large"
  engine             = aws_rds_cluster.aurora.engine
  engine_version     = aws_rds_cluster.aurora.engine_version
  publicly_accessible = false
}
```

### Serverless v2 (escala automática)

```hcl
resource "aws_rds_cluster" "aurora_sls" {
  cluster_identifier = "aurora-serverless"
  engine             = "aurora-postgresql"
  engine_version     = "16.3"

  # Serverless v2 scaling
  serverlessv2_scaling_configuration {
    min_capacity = 0.5   # mínimo: 0.5 ACU
    max_capacity = 64    # máximo: 64 ACU
  }

  database_name     = "appdb"
  master_username   = "appadmin"
  master_password   = var.db_password

  vpc_security_group_ids = [aws_security_group.aurora.id]
  db_subnet_group_name   = aws_db_subnet_group.main.name
  backup_retention_period = 35
  storage_encrypted       = true
  deletion_protection     = true
}

resource "aws_rds_cluster_instance" "writer_sls" {
  identifier         = "aurora-writer-sls"
  cluster_identifier = aws_rds_cluster.aurora_sls.id
  instance_class     = "db.serverless"
  engine             = aws_rds_cluster.aurora_sls.engine
}

resource "aws_rds_cluster_instance" "reader_sls" {
  count              = 1
  identifier         = "aurora-reader-sls"
  cluster_identifier = aws_rds_cluster.aurora_sls.id
  instance_class     = "db.serverless"
  engine             = aws_rds_cluster.aurora_sls.engine
}
```

**ACU (Aurora Capacity Unit):** 1 ACU = ~2 GB RAM + CPU equivalente. 0.5 ACU é o mínimo.

| Carga | ACUs | Custo/hora (aproximado) |
|---|---|---|
| Ocioso | 0.5 | $0.07/hora |
| Leve | 2 | $0.28/hora |
| Médio | 8 | $1.12/hora |
| Pesado | 32 | $4.48/hora |
| Pico | 64 | $8.96/hora |

## Aurora Auto Scaling (Readers)

```hcl
resource "aws_appautoscaling_target" "aurora_read" {
  max_capacity       = 15
  min_capacity       = 1
  resource_id        = "cluster:${aws_rds_cluster.aurora.cluster_identifier}"
  scalable_dimension = "rds:cluster:ReadReplicaCount"
  service_namespace  = "rds"
}

resource "aws_appautoscaling_policy" "aurora_read_cpu" {
  name               = "aurora-read-scaling"
  resource_id        = aws_appautoscaling_target.aurora_read.resource_id
  scalable_dimension = aws_appautoscaling_target.aurora_read.scalable_dimension
  service_namespace  = aws_appautoscaling_target.aurora_read.service_namespace
  policy_type        = "TargetTrackingScaling"

  target_tracking_scaling_policy_configuration {
    predefined_metric_specification {
      predefined_metric_type = "RDSReaderAverageCPUUtilization"
    }
    target_value = 70
  }
}
```

## Aurora Global Database

```hcl
# Cluster primário em us-east-1
resource "aws_rds_cluster" "primary" {
  provider                  = aws.us-east-1
  cluster_identifier        = "aurora-global-primary"
  engine                    = "aurora-postgresql"
  engine_version            = "16.3"
  database_name             = "appdb"
  master_username           = "appadmin"
  master_password           = var.db_password

  # Referência para o global database
  global_cluster_identifier = aws_rds_global_cluster.global.id
}

# Cluster secundário em us-west-2 (DR)
resource "aws_rds_cluster" "secondary" {
  provider                  = aws.us-west-2
  cluster_identifier        = "aurora-global-secondary"
  engine                    = "aurora-postgresql"
  engine_version            = "16.3"

  # Referência para o global database
  global_cluster_identifier = aws_rds_global_cluster.global.id
  source_region             = "us-east-1"
}

resource "aws_rds_global_cluster" "global" {
  global_cluster_identifier = "aurora-global"
  engine                    = "aurora-postgresql"
  engine_version            = "16.3"
}
```

**Replicação:** < 1 segundo de lag entre regiões. Em DR, promova o secundário para primário com `aws rds failover-global-cluster`.

## Aurora Backtrack

```hcl
resource "aws_rds_cluster" "aurora" {
  backtrack_window = 86400  # 24 horas
}
```

Volta no tempo sem restaurar snapshot. Útil para:

```sql
-- Recuperar tabela acidentalmente dropada
CALL aurora.aurora_backtrack(cluster_arn, timestamp);

-- Ou via console: Actions > Backtrack cluster
```

## Aurora Parallel Query

Acelera queries analíticas em até 100x usando os nós de storage para processamento paralelo:

```sql
-- habilitado por padrão em Aurora MySQL
-- em Aurora PostgreSQL, usa pg_hint_plan
SELECT /*+ PARALLEL(workers) */ cliente_id, COUNT(*)
FROM pedidos
GROUP BY cliente_id;
```

## Performance Insights

```hcl
resource "aws_rds_cluster_instance" "writer" {
  performance_insights_enabled  = true
  performance_insights_kms_key_id = aws_kms_key.aurora.arn
  performance_insights_retention_period = 7  # 7 dias grátis, 2 anos pago
}
```

## Custos

| Configuração | Custo/mês |
|---|---|
| 1 writer (r6g.large) + 2 readers (r6g.large) - Provisioned | ~$840/mês |
| Serverless v2 (média 4 ACU) | ~$280/mês |
| Global Database (2 regiões) | ~$1.680/mês |
| Backup (35 dias) | Incluso |
| Performance Insights (7 dias) | Grátis |

## Boas Práticas

1. **Serverless v2** para cargas variáveis (paga só pelo que usa)
2. **Provisioned** para cargas previsíveis e estáveis
3. **Global Database** para DR com RPO < 1s
4. **Auto Scaling de readers** para picos de leitura
5. **Backtrack** habilitado para erros humanos (24h)
6. **Performance Insights** habilitado
7. **Multi-AZ automático** (Aurora já replica em 3 AZs no storage)
8. **Deletion protection** sempre ativado
9. **CloudWatch Logs** para postgresql slow queries
