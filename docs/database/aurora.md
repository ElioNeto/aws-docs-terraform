# Amazon Aurora

## O que é?
Banco de dados relacional compatível com MySQL e PostgreSQL com **performance 5x superior** ao MySQL padrão e **3x ao PostgreSQL**. Storage auto-scaling até 128 TB.

## Aurora vs RDS Standard

| Característica | RDS MySQL | Aurora MySQL |
|---|---|---|
| **Performance** | Baseline | 5x mais rápido |
| **Storage máximo** | 16 TB | **128 TB** |
| **Storage scaling** | Manual / autoscaling | **Automático** |
| **Failover** | 30-120s | **< 30s** |
| **Read replicas** | 5 | **15** |
| **Backup** | Snapshots periódicos | **Contínuo** (PITR) |
| **Custo** | Menor por hora | ~20% mais caro |

## Aurora Serverless v2

```hcl
resource "aws_rds_cluster" "aurora" {
  cluster_identifier = "aurora-serverless"
  engine             = "aurora-postgresql"
  engine_version     = "16.3"
  engine_mode        = "provisioned"  # Serverless usa provisioned mode

  database_name = "appdb"
  master_username = "appadmin"
  master_password = var.db_password

  # Serverless v2 scaling
  serverlessv2_scaling_configuration {
    min_capacity = 0.5   # 0.5 ACU (mínimo)
    max_capacity = 64    # 64 ACU (máximo)
  }

  vpc_security_group_ids = [aws_security_group.aurora.id]
  db_subnet_group_name   = aws_db_subnet_group.main.name

  backup_retention_period = 35
  storage_encrypted       = true
  deletion_protection     = true

  enabled_cloudwatch_logs_exports = ["postgresql", "audit"]
}

# Instância writer
resource "aws_rds_cluster_instance" "writer" {
  identifier         = "aurora-writer"
  cluster_identifier = aws_rds_cluster.aurora.id
  instance_class     = "db.serverless"
  engine             = aws_rds_cluster.aurora.engine
}

# Instâncias reader (até 15)
resource "aws_rds_cluster_instance" "reader" {
  count              = 2
  identifier         = "aurora-reader-${count.index}"
  cluster_identifier = aws_rds_cluster.aurora.id
  instance_class     = "db.serverless"
  engine             = aws_rds_cluster.aurora.engine
}
```

## Aurora Global Database

```hcl
resource "aws_rds_cluster" "primary" {
  provider = aws.us-east-1
  cluster_identifier = "aurora-global-primary"
  engine             = "aurora-postgresql"
  // ...configuração padrão
}

resource "aws_rds_cluster" "secondary" {
  provider = aws.us-west-2
  cluster_identifier = "aurora-global-secondary"
  engine             = "aurora-postgresql"

  global_cluster_identifier = aws_rds_cluster.primary.global_cluster_identifier
  source_region             = "us-east-1"
  // ...configuração padrão
}
```

## Aurora Auto Scaling (Read Replicas)

```hcl
resource "aws_appautoscaling_target" "aurora" {
  max_capacity       = 15
  min_capacity       = 1
  resource_id        = "cluster:${aws_rds_cluster.aurora.cluster_identifier}"
  scalable_dimension = "rds:cluster:ReadReplicaCount"
  service_namespace  = "rds"
}

resource "aws_appautoscaling_policy" "aurora_read" {
  name               = "aurora-read-scaling"
  resource_id        = aws_appautoscaling_target.aurora.resource_id
  scalable_dimension = aws_appautoscaling_target.aurora.scalable_dimension
  service_namespace  = aws_appautoscaling_target.aurora.service_namespace
  policy_type        = "TargetTrackingScaling"

  target_tracking_scaling_policy_configuration {
    predefined_metric_specification {
      predefined_metric_type = "RDSReaderAverageCPUUtilization"
    }
    target_value = 75
  }
}
```

## Aurora Backtrack

```hcl
resource "aws_rds_cluster" "aurora" {
  backtrack_window = 86400  # 24 horas de backtrack
}
```

> Permite "voltar no tempo" sem restaurar snapshot. Ideal para recovery de erros humanos (DROP TABLE).

## Boas Práticas

- **Serverless v2** para cargas variáveis (paga apenas pelo que usa)
- **Global Database** para DR multi-região (RPO < 1s, RTO < 1min)
- **Read replicas** automáticas com auto scaling
- **Backtrack** para proteção contra erros humanos (DROP TABLE)
- **Performance Insights** habilitado para identificar queries lentas
- **Aurora Auto Pause** para ambientes dev (pausa após inatividade)
- **Aurora Parallel Query** para analytics diretamente no banco
