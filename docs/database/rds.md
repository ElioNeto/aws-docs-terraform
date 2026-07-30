# Amazon RDS (Relational Database Service)

## O que é?

RDS é um serviço de banco de dados relacional gerenciado. Você não instala, não faz patch, não faz backup manual, não configura replicação — o RDS faz tudo. Você só define a engine, o tamanho e as conexões.

## Motores Suportados (Comparação)

| Engine | Transações | Replicação | Licenciamento | Preço |
|---|---|---|---|---|
| **PostgreSQL** | ACID completo | Streaming, Logical | BSD (grátis) | $$ |
| **MySQL** | ACID (InnoDB) | Binlog, GTID | GPL (grátis) | $$ |
| **MariaDB** | ACID completo | Binlog | GPL (grátis) | $ |
| **Oracle** | ACID completo | Data Guard | Pago por núcleo | $$$$$ |
| **SQL Server** | ACID completo | Always On | Pago por núcleo | $$$$ |
| **Aurora** | ACID otimizado | 6-way, 15 replicas | Grátis (Aurora) | $$$ (mas mais rápido) |

## Deployment Options

### Single-AZ (dev/teste)

```hcl
resource "aws_db_instance" "dev" {
  multi_az = false
}
```

- **RTO:** Horas (restore manual de snapshot)
- **RPO:** 5 minutos (backup automático a cada 5 min)
- **Disponibilidade:** 99,5%
- **Custo:** Base (menor)

### Multi-AZ (produção)

```hcl
resource "aws_db_instance" "prod" {
  multi_az = true
}
```

- **RTO:** ~60s (failover automático)
- **RPO:** Quase zero (síncrono entre AZs)
- **Disponibilidade:** 99,95%
- **Custo:** 2x (primária + standby)

**Como funciona:** AWS mantém uma réplica síncrona em outra AZ. O sync é feito via rede dedicada entre AZs (latência < 2ms). Se a primária falhar, o DNS é atualizado automaticamente para apontar para a standby.

### Read Replicas (leitura)

```hcl
resource "aws_db_instance" "replica" {
  identifier = "app-read-replica"
  replicate_source_db = aws_db_instance.primary.identifier
  instance_class = "db.r6g.large"
  multi_az = false
  skip_final_snapshot = true
}
```

- Até 5 réplicas (MySQL) ou 15 (PostgreSQL)
- Replicação assíncrona (lag de ~100ms-1s)
- Cada réplica pode ter seu próprio Multi-AZ
- Réplicas podem ser promovidas a primárias

## Configuração Detalhada

```hcl
resource "aws_db_instance" "postgres" {
  identifier     = "app-producao"
  engine         = "postgres"
  engine_version = "16.3"
  instance_class = "db.r6g.large"

  # Database
  db_name  = "appdb"
  username = "appadmin"
  password = random_password.db.result
  port     = 5432

  # Storage
  allocated_storage     = 200
  max_allocated_storage = 500  # storage autoscaling
  storage_type          = "gp3"
  iops                  = 3000
  storage_encrypted     = true
  kms_key_id            = aws_kms_key.rds.arn

  # Network
  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.rds.id]
  publicly_accessible    = false

  # High Availability
  multi_az = true

  # Backup
  backup_retention_period = 30
  backup_window          = "03:00-04:00"
  maintenance_window     = "Mon:04:00-Mon:05:00"
  copy_tags_to_snapshot  = true

  # Performance
  performance_insights_enabled           = true
  performance_insights_retention_period  = 7
  enabled_cloudwatch_logs_exports        = ["postgresql", "upgrade"]

  # Updates
  auto_minor_version_upgrade = true
  allow_major_version_upgrade = false

  # Protection
  deletion_protection = true
  skip_final_snapshot = false
  final_snapshot_identifier = "rds-final-${formatdate("YYYY-MM-DD", timestamp())}"

  # Parameter group
  parameter_group_name = aws_db_parameter_group.postgres16.name

  # Options group (features específicas da engine)
  option_group_name = aws_db_option_group.postgres16.name

  tags = {
    Name        = "RDS-Producao"
    Environment = "prod"
  }
}

resource "random_password" "db" {
  length           = 24
  special          = false
  override_special = "_"
}

resource "aws_db_parameter_group" "postgres16" {
  family = "postgres16"

  parameter {
    name  = "max_connections"
    value = "200"
  }

  parameter {
    name  = "shared_buffers"
    value = "{DBInstanceClassMemory*3/4}"
    apply_method = "pending-reboot"
  }

  parameter {
    name  = "log_min_duration_statement"
    value = "1000"  # loga queries lentas (> 1s)
  }
}

resource "aws_db_subnet_group" "main" {
  name       = "rds-subnet-group"
  subnet_ids = var.private_subnet_ids
}
```

## Storage Autoscaling

```hcl
resource "aws_db_instance" "postgres" {
  allocated_storage     = 100
  max_allocated_storage = 1000
}
```

Se o storage atingir 90% de uso, o RDS aumenta automaticamente em incrementos de 10% (ou 5 GB, o que for maior) até o `max_allocated_storage`.

**Sem downtime** — o aumento acontece com a instância rodando.

## Performance Insights

Métrica de performance que mostra o que está consumindo o banco:

```sql
-- Identificar queries lentas via Performance Insights
-- No console: Performance Insights > Top SQL

-- Ou via CloudWatch Logs (se habilitado)
SELECT * FROM pg_stat_activity
WHERE state = 'active'
AND now() - query_start > interval '5 minutes';
```

## RDS Proxy (Connection Pooling)

```hcl
resource "aws_db_proxy" "proxy" {
  name                   = "rds-proxy-app"
  debug_logging          = false
  engine_family          = "POSTGRESQL"
  idle_client_timeout    = 1800
  require_tls            = true
  role_arn               = aws_iam_role.rds_proxy.arn
  vpc_subnet_ids         = var.private_subnet_ids
  vpc_security_group_ids = [aws_security_group.rds_proxy.id]

  auth {
    auth_scheme = "SECRETS"
    secret_arn  = aws_secretsmanager_secret.db.arn
    iam_auth    = "DISABLED"
  }
}
```

**Resolve:** o problema de "too many connections" quando Lambda/ECS abrem muitas conexões simultâneas. O proxy mantém um pool persistente de conexões e multiplexa as requisições.

## Monitoramento

```hcl
resource "aws_cloudwatch_metric_alarm" "rds_cpu" {
  alarm_name          = "rds-cpu-alto"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "CPUUtilization"
  namespace           = "AWS/RDS"
  period              = 300
  statistic           = "Average"
  threshold           = 80
  alarm_actions       = [aws_sns_topic.alerts.arn]
  dimensions = {
    DBInstanceIdentifier = aws_db_instance.postgres.identifier
  }
}

resource "aws_cloudwatch_metric_alarm" "rds_connections" {
  alarm_name          = "rds-conexoes"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "DatabaseConnections"
  namespace           = "AWS/RDS"
  period              = 300
  statistic           = "Average"
  threshold           = 150
  alarm_actions       = [aws_sns_topic.alerts.arn]
  dimensions = {
    DBInstanceIdentifier = aws_db_instance.postgres.identifier
  }
}

resource "aws_cloudwatch_metric_alarm" "rds_storage" {
  alarm_name          = "rds-storage"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "FreeStorageSpace"
  namespace           = "AWS/RDS"
  period              = 300
  statistic           = "Average"
  threshold           = 10 * 1024 * 1024 * 1024  # 10 GB
  alarm_actions       = [aws_sns_topic.alerts.arn]
  dimensions = {
    DBInstanceIdentifier = aws_db_instance.postgres.identifier
  }
}
```

## Custos (Exemplo Produção)

| Componente | Configuração | Custo/mês |
|---|---|---|
| db.r6g.large (PostgreSQL) | 2 vCPU, 16 GB RAM | ~$280 |
| Multi-AZ | 2× instância | ~$280 |
| 200 GB gp3 | Storage | ~$16 |
| Backup (30 dias) | Incluso | $0 |
| Performance Insights | 7 dias | $0 |
| **Total** | | **~$576/mês** |

## Boas Práticas

1. **Multi-AZ** obrigatório em produção (RTO < 60s)
2. **Deletion protection** ativado (evita exclusão acidental)
3. **Backup retention** de 30 dias mínimo
4. **Storage autoscaling** ativado (`max_allocated_storage`)
5. **Performance Insights** habilitado (7 dias é grátis)
6. **Parameter group** customizado (max_connections, shared_buffers)
7. **RDS Proxy** para aplicações com muitas conexões curtas (Lambda, ECS)
8. **Senha via Secrets Manager** + rotação automática
9. **Não use RDS para cache** — para isso existe ElastiCache
10. **Manutenção** em horário de baixo tráfego (madrugada)
