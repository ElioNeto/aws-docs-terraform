# Amazon RDS (Relational Database Service)

## O que é?
Serviço gerenciado de **banco de dados relacional**. Automatiza provisionamento, backup, patch, replicação e failover.

## Motores Suportados

| Engine | Caso de Uso | Limitação |
|---|---|---|
| **MySQL** | Aplicações web, WordPress, e-commerce | Até 16 TB |
| **PostgreSQL** | Aplicações empresariais, GIS, analytics | Até 16 TB |
| **MariaDB** | Migração de MySQL, aplicações leves | Até 16 TB |
| **Oracle** | Sistemas legados, ERP | Até 16 TB |
| **SQL Server** | Aplicações .NET, Windows | Até 16 TB |
| **Aurora MySQL** | Alta performance, serverless | Até 128 TB |
| **Aurora PostgreSQL** | Alta performance, compatibilidade PG | Até 128 TB |

## Configuração Completa para Produção

```hcl
resource "aws_db_instance" "producao" {
  engine         = "postgres"
  engine_version = "16.3"
  instance_class = "db.r6g.large"

  # Database
  db_name  = "appdb"
  username = "appadmin"
  password = random_password.db.result
  port     = 5432

  # Storage
  allocated_storage     = 100
  max_allocated_storage = 500
  storage_type          = "gp3"
  storage_encrypted     = true
  kms_key_id            = aws_kms_key.rds.arn

  # Network
  vpc_security_group_ids = [aws_security_group.rds.id]
  db_subnet_group_name   = aws_db_subnet_group.main.name
  publicly_accessible    = false

  # High Availability
  multi_az = true

  # Backup
  backup_retention_period = 30
  backup_window          = "03:00-04:00"
  maintenance_window     = "Mon:04:00-Mon:05:00"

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
  final_snapshot_identifier = "rds-final-${formatdate("YYYY-MM-DD-hhmm", timestamp())}"

  # Parameters
  parameter_group_name = aws_db_parameter_group.postgres16.name

  tags = {
    Name        = "RDS-Producao"
    Environment = "prod"
  }
}

resource "random_password" "db" {
  length  = 24
  special = false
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
}

resource "aws_db_subnet_group" "main" {
  name       = "rds-subnet-group"
  subnet_ids = var.private_subnet_ids
}
```

## Read Replicas

```hcl
resource "aws_db_instance" "primary" {
  engine         = "postgres"
  instance_class = "db.r6g.large"
  db_name        = "appdb"
  username       = "admin"
  password       = var.db_password
  allocated_storage = 100
  skip_final_snapshot = true
}

# Read Replica
resource "aws_db_instance" "replica" {
  engine         = "postgres"
  instance_class = "db.r6g.large"
  identifier     = "appdb-read-replica"
  replicate_source_db = aws_db_instance.primary.identifier
  skip_final_snapshot = true
}
```

## Segurança

```hcl
resource "aws_security_group" "rds" {
  name        = "rds-sg"
  description = "RDS PostgreSQL access"
  vpc_id      = aws_vpc.main.id

  ingress {
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.app.id]
    description     = "App access"
  }
}
```

## Backup e Restore

```hcl
# Backup automático já configurado no recurso main
# Para backup manual
resource "aws_db_snapshot" "manual" {
  db_instance_identifier = aws_db_instance.producao.identifier
  db_snapshot_identifier = "backup-pre-deploy-${formatdate("YYYY-MM-DD", timestamp())}"
}

# Restore a partir de snapshot
resource "aws_db_instance" "restored" {
  snapshot_identifier = aws_db_snapshot.manual.id
  instance_class      = "db.r6g.large"
  skip_final_snapshot = true
}
```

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
    DBInstanceIdentifier = aws_db_instance.producao.identifier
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
}
```

## Boas Práticas

- **Multi-AZ** para failover automático (obrigatório em produção)
- **Read Replicas** para descarregar leituras (até 15 réplicas)
- **Performance Insights** para identificar queries lentas
- **Backup retention** de 30 dias mínimo
- **Deletion protection** para evitar exclusão acidental
- **Parameter groups** customizados para tuning
- **Storage autoscaling** (`max_allocated_storage`) para crescimento inesperado
- **Senha via Secrets Manager** ou `random_password` (nunca hardcoded)
