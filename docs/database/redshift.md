# Amazon Redshift

## O que é?

Redshift é um data warehouse colunar massivamente paralelo (MPP). Diferente de RDS (OLTP — muitas queries pequenas), Redshift é para OLAP — poucas queries muito pesadas sobre bilhões de linhas.

## Arquitetura Interna

```
Leader Node (coordena)
├── Compute Node 1 (slice 0-3)
│   └── 4 slices (CPU + RAM + SSD)
├── Compute Node 2 (slice 4-7)
└── Compute Node 3 (slice 8-11)
```

- **Leader Node:** recebe queries, otimiza, distribui para compute nodes
- **Compute Node:** executa as queries em paralelo (cada um em seus slices)
- **Slice:** fatia do disco — cada nó tem 4 slices

## Node Types

### Ra3 (Managed Storage — recomendado)

Storage separado do compute. Você paga pelo compute e pelo storage separadamente.

| Node | vCPU | RAM | Storage gerenciado | Preço/hora |
|---|---|---|---|---|
| ra3.xlplus | 4 | 32 GB | 32 TB (S3) | $0.85 |
| ra3.4xlarge | 16 | 128 GB | 128 TB (S3) | $3.70 |
| ra3.16xlarge | 64 | 512 GB | 512 TB (S3) | $13.04 |

### Dc2 (Storage local)

Storage no próprio nó. Você paga junto. Se acabar, precisa redimensionar.

| Node | vCPU | RAM | SSD | Preço/hora |
|---|---|---|---|---|
| dc2.large | 2 | 15 GB | 160 GB | $0.25 |
| dc2.8xlarge | 32 | 244 GB | 2.56 TB | $2.80 |

## Configuração Completa

```hcl
resource "aws_redshift_cluster" "dw" {
  cluster_identifier = "data-warehouse-prod"
  database_name      = "dw"
  master_username    = "admin"
  master_password    = random_password.redshift.result
  node_type          = "ra3.xlplus"
  cluster_type       = "multi-node"
  number_of_nodes    = 3

  # Network
  cluster_subnet_group_name = aws_redshift_subnet_group.main.name
  vpc_security_group_ids    = [aws_security_group.redshift.id]
  publicly_accessible       = false
  enhanced_vpc_routing      = true

  # Security
  encrypted      = true
  kms_key_id     = aws_kms_key.redshift.arn

  # Backup
  automated_snapshot_retention_period = 7
  snapshot_copy {
    destination_region = "us-west-2"
    retention_period   = 7
  }

  # Maintenance
  preferred_maintenance_window = "sun:04:00-sun:05:00"

  # Features
  aqua_configuration_status = "ENABLED"  # aceleração de hardware
  cluster_parameter_group_name = aws_redshift_parameter_group.dw.name

  tags = { Name = "Redshift-Prod" }
}

resource "random_password" "redshift" {
  length  = 24
  special = false
}

resource "aws_redshift_parameter_group" "dw" {
  name   = "redshift-dw-params"
  family = "redshift-1.0"

  parameter {
    name  = "wlm_json_configuration"
    value = jsonencode([
      {
        name                = "ETL"
        user_group          = ["etl_users"]
        concurrency_scaling = "auto"
        query_group         = ["etl"]
        max_running_queries = 5
      },
      {
        name                = "Dashboard"
        user_group          = ["dashboard_users"]
        concurrency_scaling = "auto"
        query_group         = ["dashboard"]
        max_running_queries = 10
      }
    ])
  }
}

resource "aws_redshift_subnet_group" "main" {
  name       = "redshift-subnet-group"
  subnet_ids = var.private_subnet_ids
}
```

## Distribution Styles

Controla como os dados são distribuídos entre os compute nodes.

| Style | Descrição | Quando usar |
|---|---|---|
| **EVEN** | Distribui uniformemente | Tabelas grandes sem chave de join óbvia |
| **KEY** | Distribui por coluna de chave | Tabelas com joins frequentes (distribute na mesma chave) |
| **ALL** | Copia para todos os nós | Tabelas pequenas (< 1M linhas) |

```sql
CREATE TABLE vendas (
    id INT,
    cliente_id INT,
    data DATE,
    valor DECIMAL(10,2)
)
DISTSTYLE KEY
DISTKEY (cliente_id)
SORTKEY (data);
```

**Regra prática:** Tabelas grandes (> 10 GB) com joins frequentes → `DISTSTYLE KEY` na mesma chave do join. Tabelas pequenas → `ALL`.

## Sort Keys

Controla a ordenação dos dados em disco.

| Tipo | Descrição | Quando usar |
|---|---|---|
| **Compound** | Colunas na ordem definida | Colunas de filtro previsível |
| **Interleaved** | Pesos iguais para todas colunas | Filtros variados (qualquer ordem) |

```sql
CREATE TABLE pedidos (
    id INT,
    data DATE,
    status VARCHAR(20),
    cliente INT
)
SORTKEY (data, status);
```

## Concurrency Scaling

Escala adicional automaticamente quando há muitas queries concorrentes:

```hcl
resource "aws_redshift_cluster" "dw" {
  concurrency_scaling_policy {
    status = "ENABLED"
  }
}
```

**Efeito:** quando o cluster principal está ocupado, a Redshift cria clusters adicionais para atender as queries extras. Você paga apenas pelos segundos de uso.

## AQUA (Advanced Query Accelerator)

Aceleração de hardware para queries de analytics:

```hcl
resource "aws_redshift_cluster" "dw" {
  aqua_configuration_status = "ENABLED"
}
```

**Acelera:** aggregations, filters, joins em até 10x. Funciona apenas com ra3.

## Redshift Spectrum (S3)

```sql
-- Criar schema externo
CREATE EXTERNAL SCHEMA spectrum
FROM DATA CATALOG DATABASE 'spectrum_db'
IAM_ROLE 'arn:aws:iam::123456789012:role/RedshiftSpectrum';

-- Consulta direta no S3
SELECT ano, COUNT(*)
FROM spectrum.vendas
WHERE ano > 2020
GROUP BY ano
ORDER BY ano;
```

## Monitoramento

```hcl
resource "aws_cloudwatch_metric_alarm" "redshift_cpu" {
  alarm_name          = "redshift-cpu-alto"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "CPUUtilization"
  namespace           = "AWS/Redshift"
  period              = 300
  statistic           = "Average"
  threshold           = 80
  dimensions = {
    ClusterIdentifier = aws_redshift_cluster.dw.cluster_identifier
  }
  alarm_actions = [aws_sns_topic.alerts.arn]
}
```

## Boas Práticas

1. **Ra3** sobre dc2 — storage separado do compute (melhor custo)
2. **Distribution KEY** na mesma chave de join entre tabelas grandes
3. **Sort KEY** na coluna mais usada em filtros WHERE
4. **Vacuum** semanalmente para recuperar espaço
5. **Analyze** após cargas grandes para estatísticas atualizadas
6. **Compress encoding** automático (zstd para a maioria dos casos)
7. **WLM** configurado para priorizar queries de dashboard vs ETL
8. **Concurrency Scaling** habilitado
9. **AQUA** ativado se usar ra3 (10x mais rápido)
10. **Spectrum** para dados históricos no S3 (consulta sem carregar)
