# Amazon Aurora

## O que é?
Banco de dados relacional compatível com MySQL e PostgreSQL com **performance 5x superior** ao MySQL padrão e **3x ao PostgreSQL** padrão.

## Características
- **Auto Scaling:** Storage cresce automaticamente até 128 TB
- **Failover instantâneo:** Menos de 30 segundos
- **Replicação:** Até 15 read replicas sem impacto na escrita
- **Backup contínuo:** Restore para qualquer ponto nos últimos 35 dias
- **Global Database:** Replicação cross-region com latência <1s
- **Serverless:** Escala automática para cargas variáveis

## Casos de Uso
- Aplicações SaaS que exigem alta disponibilidade
- Sistemas críticos com failover rápido
- Aplicações com picos de tráfego imprevisíveis
- Bancos multi-região

## Exemplo Terraform

```hcl
resource "aws_rds_cluster" "aurora" {
  cluster_identifier      = "aurora-cluster-prod"
  engine                  = "aurora-mysql"
  engine_version          = "8.0.mysql_aurora.3.02.0"
  database_name           = "minhaapp"
  master_username         = "admin"
  master_password         = var.db_password
  backup_retention_period = 35
  preferred_backup_window = "03:00-04:00"

  vpc_security_group_ids = [aws_security_group.aurora.id]
  db_subnet_group_name   = aws_db_subnet_group.main.name

  enabled_cloudwatch_logs_exports = ["audit", "error", "general"]

  storage_encrypted = true
  kms_key_id        = aws_kms_key.aurora.arn

  skip_final_snapshot = false

  tags = {
    Name = "Aurora-Cluster-Prod"
  }
}

resource "aws_rds_cluster_instance" "writer" {
  identifier         = "aurora-writer-01"
  cluster_identifier = aws_rds_cluster.aurora.id
  instance_class     = "db.r6g.large"
  engine             = aws_rds_cluster.aurora.engine
  engine_version     = aws_rds_cluster.aurora.engine_version
  publicly_accessible = false
}

resource "aws_rds_cluster_instance" "reader" {
  count              = 2
  identifier         = "aurora-reader-0${count.index + 1}"
  cluster_identifier = aws_rds_cluster.aurora.id
  instance_class     = "db.r6g.large"
  engine             = aws_rds_cluster.aurora.engine
  engine_version     = aws_rds_cluster.aurora.engine_version
  publicly_accessible = false
}
```
