# Amazon RDS (Relational Database Service)

## O que é?
Serviço gerenciado de **banco de dados relacional**. Automatiza backup, patch, replicação e failover.

## Motores Suportados
- **Amazon Aurora** (MySQL e PostgreSQL compatível)
- **MySQL**
- **PostgreSQL**
- **MariaDB**
- **Oracle**
- **SQL Server**

## Características
- **Multi-AZ:** Failover automático para outra AZ
- **Read Replicas:** Até 15 réplicas de leitura
- **Backup automático:** Retention de 1 a 35 dias
- **Performance Insights:** Monitoramento de performance
- **Aumento de storage:** Sem downtime

## Casos de Uso
- Aplicações web tradicionais
- Sistemas ERP, CRM, e-commerce
- Aplicações que exigem transações ACID
- Migração de bancos on-premises

## Exemplo Terraform

```hcl
resource "aws_db_instance" "producao" {
  engine               = "postgres"
  engine_version       = "15.3"
  instance_class       = "db.r6g.large"
  allocated_storage    = 100
  storage_type         = "gp3"
  db_name              = "minhaapp"
  username             = "admin"
  password             = var.db_password
  port                 = 5432
  vpc_security_group_ids = [aws_security_group.rds.id]
  db_subnet_group_name   = aws_db_subnet_group.main.name

  multi_az               = true
  backup_retention_period = 30
  backup_window          = "03:00-04:00"
  maintenance_window     = "Mon:04:00-Mon:05:00"
  auto_minor_version_upgrade = true

  skip_final_snapshot = false
  final_snapshot_identifier = "snapshot-final-producao"

  storage_encrypted = true
  kms_key_id        = aws_kms_key.rds.arn

  enabled_cloudwatch_logs_exports = ["postgresql"]

  tags = {
    Name = "RDS-Producao"
  }
}

resource "aws_db_subnet_group" "main" {
  name       = "main-subnet-group"
  subnet_ids = var.private_subnet_ids
}
```
