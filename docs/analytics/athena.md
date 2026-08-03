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

## Best Practices
- Use formatos colunares (Parquet, ORC) para reduzir o custo e aumentar a performance.
- Particione os dados no S3 para minimizar o volume de dados escaneados.
- Utilize o AWS Glue Data Catalog para centralizar os metadados.

## Troubleshooting
- **Query Slower que o esperado:** Verifique se os dados estão particionados e no formato correto. Use a função `EXPLAIN` para analisar o plano de execução.
- **Permissões Negadas:** Verifique se a IAM role possui acesso tanto ao bucket S3 de dados quanto ao bucket de resultados.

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
