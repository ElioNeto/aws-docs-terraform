# Amazon Athena

## O que é?
Serviço de consultas **SQL serverless** diretamente no S3. Paga-se por consulta executada.

## Características
- **SQL padrão:** ANSI SQL, Presto/Trino compatible
- **Formatos:** CSV, JSON, Parquet, ORC, Avro
- **Integração:** Glue Data Catalog, QuickSight
- **Performance:** Particionamento, compactação, columnar
- **Federated Query:** Consulta dados em RDS, Redshift, DynamoDB

## Casos de Uso
- Análise de logs e arquivos históricos no S3
- Data Lake queries sem ETL
- Dashboards ad-hoc com QuickSight
- Auditoria de logs do CloudTrail
- Análise de dados de IoT

## Exemplo Terraform

```hcl
resource "aws_athena_workgroup" "analytics" {
  name = "workgroup-analytics"

  configuration {
    enforce_workgroup_configuration    = true
    publish_cloudwatch_metrics_enabled = true

    result_configuration {
      output_location = "s3://meu-bucket-athena-resultados/"

      encryption_configuration {
        encryption_option = "SSE_S3"
      }
    }
  }

  tags = {
    Name = "Athena-Analytics"
  }
}
```
