# Amazon QuickSight

## O que é?
Serviço de **BI (Business Intelligence) serverless** para criar dashboards e visualizações.

## Características
- **SPICE engine:** Engine in-memory para queries rápidas
- **ML Insights:** Previsões, anomalias, narrativas em linguagem natural
- **Embedded:** Dashboards embutidos em aplicações
- **Fontes:** S3, Athena, Redshift, RDS, Salesforce, Excel
- **Pricing:** Per-user ou per-session (reader)

## Casos de Uso
- Dashboards executivos e operacionais
- Análise de vendas e marketing
- Relatórios financeiros
- Monitoramento de KPIs de negócio
- BI self-service para equipes

## Exemplo Terraform

```hcl
resource "aws_quicksight_user" "admin" {
  user_name     = "admin.quick"
  email         = "admin@minhaempresa.com"
  identity_type = "IAM"
  user_role     = "ADMIN"
}

resource "aws_quicksight_group" "analistas" {
  group_name    = "analistas-dados"
  description   = "Grupo de analistas de dados"
}

resource "aws_quicksight_data_source" "athena" {
  data_source_id = "athena-datasource"
  name          = "Athena - Data Lake"
  type          = "ATHENA"
  parameters {
    athena {
      work_group = "primary"
    }
  }
}
```
