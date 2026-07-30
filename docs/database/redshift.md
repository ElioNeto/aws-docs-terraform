# Amazon Redshift

## O que é?
Serviço de **data warehouse** fully managed, otimizado para análises em larga escala (petabytes).

## Características
- **Arquitetura:** Colunar, massivamente paralelo (MPP)
- **Performance:** Resultados rápidos usando machine learning, materialized views
- **Redshift Spectrum:** Consultas diretamente no S3 sem carregar dados
- **Concurrency Scaling:** Escala automática de consultas
- **AQUA:** Cache de hardware avançado para consultas 10x mais rápidas

## Casos de Uso
- Data Warehousing e BI
- Dashboards analíticos
- Relatórios financeiros e de negócios
- Análise de logs e eventos

## Exemplo Terraform

```hcl
resource "aws_redshift_cluster" "dw" {
  cluster_identifier = "data-warehouse-prod"
  database_name      = "dw"
  master_username    = "admin"
  master_password    = var.redshift_password
  node_type          = "dc2.large"
  cluster_type       = "single-node"
  number_of_nodes    = 1

  publicly_accessible = false
  cluster_subnet_group_name = aws_redshift_subnet_group.main.name
  vpc_security_group_ids    = [aws_security_group.redshift.id]

  encrypted          = true
  kms_key_id         = aws_kms_key.redshift.arn

  automated_snapshot_retention_period = 7

  tags = {
    Name = "Redshift-Prod"
  }
}

resource "aws_redshift_subnet_group" "main" {
  name       = "redshift-subnet-group"
  subnet_ids = var.private_subnet_ids
}
```
