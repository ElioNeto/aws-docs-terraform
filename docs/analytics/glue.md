# AWS Glue

## O que é?
Serviço **serverless de ETL** (Extract, Transform, Load). Prepara dados para análise.

## Características
- **Crawlers:** Descobre e cataloga dados automaticamente
- **Data Catalog:** Catálogo central de metadados
- **ETL Jobs:** Spark serverless para transformação
- **Flex:** Workflows com jobs e triggers
- **Data Quality:** Monitoramento de qualidade
- **Studio:** IDE visual para criação de jobs

## Casos de Uso
- Criação de Data Lake / Data Catalog
- ETL para Data Warehouse (Redshift)
- Limpeza e transformação de dados
- Orquestração de pipelines de dados
- Catalogação automática de datasets

## Exemplo Terraform

```hcl
resource "aws_glue_catalog_database" "database" {
  name = "database_vendas"
}

resource "aws_glue_crawler" "crawler" {
  database_name = aws_glue_catalog_database.database.name
  name          = "crawler-vendas"
  role          = aws_iam_role.glue.arn

  s3_target {
    path = "s3://data-lake/vendas/"
  }

  schema_change_policy {
    delete_behavior = "LOG"
    update_behavior = "UPDATE_IN_DATABASE"
  }
}

resource "aws_glue_job" "etl" {
  name     = "etl-vendas-diario"
  role_arn = aws_iam_role.glue.arn

  command {
    script_location = "s3://scripts-glue/etl_vendas.py"
    python_version  = "3"
  }

  default_arguments = {
    "--job-language"    = "python"
    "--TempDir"         = "s3://temp-glue/"
    "--s3_bucket_destino" = "s3://data-warehouse/"
  }

  max_retries     = 1
  timeout         = 60
  worker_type     = "G.1X"
  number_of_workers = 5
}

resource "aws_glue_trigger" "daily" {
  name     = "trigger-diario"
  type     = "SCHEDULED"
  schedule = "cron(0 2 * * ? *)"
  actions {
    job_name = aws_glue_job.etl.name
  }
}
```
