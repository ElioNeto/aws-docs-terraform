# Amazon Redshift

## O que é?
**Data warehouse** fully managed, otimizado para análises em larga escala (petabytes). Arquitetura colunar massivamente paralela (MPP).

## Node Types

| Tipo | Uso | vCPU | RAM | Storage |
|---|---|---|---|---|
| **dc2.large** | Testes, workloads pequenos | 2 | 15 GB | 160 GB SSD |
| **dc2.8xlarge** | Workloads médios | 32 | 244 GB | 2.56 TB SSD |
| **ra3.xlplus** | Managed storage | 4 | 32 GB | 32 TB (S3) |
| **ra3.4xlarge** | Managed storage | 16 | 128 GB | 128 TB (S3) |
| **ra3.16xlarge** | Managed storage | 64 | 512 GB | 512 TB (S3) |

## Cluster Completo

```hcl
resource "aws_redshift_cluster" "dw" {
  cluster_identifier = "data-warehouse-prod"
  database_name      = "dw"
  master_username    = "admin"
  master_password    = var.redshift_password
  node_type          = "ra3.xlplus"
  cluster_type       = "multi-node"
  number_of_nodes    = 3

  # Network
  cluster_subnet_group_name = aws_redshift_subnet_group.main.name
  vpc_security_group_ids    = [aws_security_group.redshift.id]
  publicly_accessible       = false

  # Security
  encrypted    = true
  kms_key_id   = aws_kms_key.redshift.arn

  # Backup
  automated_snapshot_retention_period = 7
  snapshot_copy {
    destination_region = "us-west-2"
    retention_period   = 7
  }

  # Features
  enhanced_vpc_routing = true

  # Maintenance
  preferred_maintenance_window = "sun:04:00-sun:05:00"

  tags = { Name = "Redshift-Prod" }
}

resource "aws_redshift_subnet_group" "main" {
  name       = "redshift-subnet-group"
  subnet_ids = var.private_subnet_ids
}
```

## Redshift Spectrum (S3 External Tables)

```sql
-- Criar schema externo apontando para S3 via Glue Catalog
CREATE EXTERNAL SCHEMA spectrum
FROM DATA CATALOG DATABASE 'spectrum_db'
IAM_ROLE 'arn:aws:iam::123456789012:role/RedshiftSpectrum';

-- Query direta em dados no S3 (sem carregar)
SELECT year, month, SUM(revenue)
FROM spectrum.vendas
WHERE year = 2024
GROUP BY year, month;
```

## Concurrency Scaling

```hcl
resource "aws_redshift_cluster" "dw" {
  concurrency_scaling_policy {
    status = "ENABLED"
  }
}
```

> Escala automaticamente clusters adicionais quando a concorrência excede o limite. Paga apenas pelo tempo usado.

## Automated Snapshots

```hcl
resource "aws_redshift_snapshot_schedule" "backup" {
  identifier = "redshift-backup"
  definitions = ["rate(12 hours)"]
}

resource "aws_redshift_snapshot_schedule_association" "assoc" {
  cluster_identifier  = aws_redshift_cluster.dw.cluster_identifier
  schedule_identifier = aws_redshift_snapshot_schedule.backup.id
}
```

## Monitoramento

```hcl
resource "aws_cloudwatch_metric_alarm" "redshift_cpu" {
  alarm_name  = "redshift-cpu"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name = "CPUUtilization"
  namespace   = "AWS/Redshift"
  period      = 300
  statistic   = "Average"
  threshold   = 80
  dimensions = {
    ClusterIdentifier = aws_redshift_cluster.dw.cluster_identifier
  }
  alarm_actions = [aws_sns_topic.alerts.arn]
}
```

## Boas Práticas

- **ra3** é superior ao dc2 (managed storage separa compute de storage)
- **Distribution styles**: KEY para joins frequentes, EVEN para tabelas grandes, ALL para tabelas pequenas
- **Sort keys**: Compoud para colunas de filtro, Interleaved para múltiplas colunas
- **Vacuum** regular para recuperar espaço (recomendado semanal)
- **Analyze** após cargas grandes para estatísticas atualizadas
- **Compression encoding**: Redshift já otimiza automaticamente (mas pode ser manual)
- **WLM (Workload Management)** para priorizar queries analíticas vs ETL
- **Spectrum** para dados históricos no S3 (reduz storage no cluster)
