# AWS DMS (Database Migration Service)

## O que é?
Serviço que **migra bancos de dados** para a AWS com mínimo downtime.

## Características
- **Homogeneous:** MySQL -> MySQL, PostgreSQL -> PostgreSQL
- **Heterogeneous:** Oracle -> Aurora, SQL Server -> PostgreSQL
- **Continuous replication:** CDC (Change Data Capture)
- **Full load + CDC:** Migração completa sem parar o banco
- **DMS Fleet:** Múltiplas réplicas em paralelo

## Casos de Uso
- Migração de bancos on-premises para RDS/Aurora
- Replicação contínua para Data Warehouse (Redshift)
- Migração entre engines de banco
- Disaster Recovery com replicação

## Exemplo Terraform

```hcl
resource "aws_dms_replication_instance" "main" {
  replication_instance_class = "dms.c5.large"
  replication_instance_id    = "dms-instance-main"
  allocated_storage          = 100
  vpc_security_group_ids     = [aws_security_group.dms.id]
  replication_subnet_group_id = aws_dms_replication_subnet_group.main.id

  tags = {
    Name = "DMS-Migration"
  }
}

resource "aws_dms_endpoint" "source" {
  endpoint_id   = "source-oracle"
  endpoint_type = "source"
  engine_name   = "oracle"
  server_name   = "192.168.1.100"
  port          = 1521
  username      = "admin"
  password      = var.source_password
  database_name = "ORCL"
}

resource "aws_dms_endpoint" "target" {
  endpoint_id   = "target-aurora"
  endpoint_type = "target"
  engine_name   = "aurora"
  server_name   = aws_rds_cluster.aurora.endpoint
  port          = 3306
  username      = "admin"
  password      = var.target_password
  database_name = "minhaapp"
}

resource "aws_dms_replication_task" "migration" {
  replication_task_id       = "migracao-oracle-aurora"
  replication_instance_arn  = aws_dms_replication_instance.main.arn
  source_endpoint_arn       = aws_dms_endpoint.source.endpoint_arn
  target_endpoint_arn       = aws_dms_endpoint.target.endpoint_arn
  migration_type            = "full-load-and-cdc"
  table_mappings            = jsonencode({
    rules = [
      {
        rule-type = "selection"
        rule-id   = "1"
        rule-name = "1"
        object-locator = {
          schema-name = "APP"
          table-name  = "%"
        }
        rule-action = "include"
      }
    ]
  })
}
```
