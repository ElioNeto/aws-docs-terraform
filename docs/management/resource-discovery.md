# Descoberta de Recursos AWS

Como listar todos os serviços e recursos em uso na sua conta AWS.

---

## Por que descobrir recursos?

- **Governança**: Saber o que está rodando para auditar custos e segurança
- **Migração**: Mapear dependências antes de migrar workloads
- **Documentação**: Manter inventário atualizado da infraestrutura
- **Cleanup**: Identificar recursos órfãos (não gerenciados por IaC)
- **Compliance**: Verificar conformidade com políticas internas

---

## 1. AWS Resource Explorer (Recomendado)

Serviço nativo da AWS para descoberta e pesquisa de recursos em múltiplas regiões.

### Ativação

```bash
# Criar o índice (uma vez por conta)
aws resource-explorer-2 create-index --region us-east-1

# Opcional: adicionar regiões adicionais
aws resource-explorer-2 associate-default-view \
  --view-arn arn:aws:resource-explorer-2:us-east-1:123456789012:view/AllResources

# Opcional: criar visão agregada multi-conta (Organization)
aws resource-explorer-2 create-index --region us-east-1
```

### Consultas

```bash
# Listar todos os recursos
aws resource-explorer-2 search \
  --query-string "resourcetype:AWS::*" \
  --max-results 1000 \
  --output table

# Filtrar por serviço específico (ex: S3)
aws resource-explorer-2 search \
  --query-string "resourcetype:AWS::S3::Bucket" \
  --output json | jq '.Resources[].Arn'

# Filtrar por região
aws resource-explorer-2 search \
  --query-string "region:us-east-1"

# Filtrar por tag
aws resource-explorer-2 search \
  --query-string "tag.Environment:production"

# Filtrar por serviço + tag
aws resource-explorer-2 search \
  --query-string "resourcetype:AWS::EC2::Instance tag.Name:web"
```

### Exemplo Python (boto3)

```python
import boto3
import json

client = boto3.client("resource-explorer-2")

def list_all_resources():
    resources = []
    paginator = client.get_paginator("search")
    
    for page in paginator.paginate(QueryString="resourcetype:AWS::*"):
        for r in page.get("Resources", []):
            resources.append({
                "type": r["ResourceType"],
                "arn": r["Arn"],
                "region": r.get("Region", "global"),
                "account": r.get("AccountId"),
            })
    
    return resources

all_res = list_all_resources()

# Agrupar por tipo de recurso
from collections import Counter
types = Counter(r["type"] for r in all_res)
for t, count in types.most_common():
    print(f"{count:4d}  {t}")
```

---

## 2. Tag Editor (AWS Console)

Interface gráfica no console da AWS.

```
Console AWS → Resource Groups → Tag Editor

1. Regiões: selecione todas
2. Tipos de recurso: marque "Todos os tipos"
3. Botão: "Pesquisar recursos"
```

**Limitação**: Retorna no máximo 5000 recursos. Para contas maiores, use Resource Explorer ou Config.

---

## 3. AWS Config Advanced Queries

Se você já tem o AWS Config ligado, pode usar SQL para consultar o estado dos recursos.

### Habilitar Config (se necessário)

```bash
aws configservice put-configuration-recorder \
  --configuration-recorder name=default,roleARN=arn:aws:iam::123456789012:role/aws-service-role/config.amazonaws.com/AWSServiceRoleForConfig

aws configservice put-delivery-channel \
  --delivery-channel name=default,s3BucketName=meu-bucket-config

aws configservice start-configuration-recorder \
  --configuration-recorder-name default
```

### Consultas SQL

```sql
-- Listar todos os tipos de recurso
SELECT DISTINCT resourceType, count(*) as total
FROM aws_resources
GROUP BY resourceType
ORDER BY total DESC

-- Recursos não criptografados
SELECT resourceType, resourceId, resourceName
WHERE resourceType = 'AWS::S3::Bucket'
  AND resourceCreationTime > '2024-01-01'
  AND supplementaryConfiguration.BucketServerSideEncryption IS NULL

-- Instâncias EC2 sem tags obrigatórias
SELECT resourceId, resourceName, tags
WHERE resourceType = 'AWS::EC2::Instance'
  AND tags NOT LIKE '%Owner%'

-- Buckets S3 públicos
SELECT resourceId, resourceName
WHERE resourceType = 'AWS::S3::Bucket'
  AND supplementaryConfiguration.PublicAccessBlockConfiguration IS NULL
```

### Via AWS CLI

```bash
aws configservice select-resource-config \
  --expression "SELECT resourceType, resourceId, awsRegion, tags FROM aws_resources"

# Contagem por tipo
aws configservice select-resource-config \
  --expression "SELECT resourceType, count(resourceType) as total FROM aws_resources GROUP BY resourceType"
```

---

## 4. Script Boto3 Completo (Multi-serviço)

Quando você precisa descobrir recursos sem depender do Resource Explorer ou Config.

```python
#!/usr/bin/env python3
"""
Scanner de recursos AWS usando boto3.
Percorre serviços conhecidos e regiões ativas.
"""
import boto3
from concurrent.futures import ThreadPoolExecutor, as_completed
import json
from datetime import datetime

SCANNERS = {
    "EC2": ["describe_instances", "Instances", ["Reservations"]],
    "EC2::VPC": ["describe_vpcs", "Vpcs", []],
    "EC2::SecurityGroup": ["describe_security_groups", "SecurityGroups", []],
    "EC2::Volume": ["describe_volumes", "Volumes", []],
    "S3": ["list_buckets", "Buckets", []],
    "RDS": ["describe_db_instances", "DBInstances", []],
    "Lambda": ["list_functions", "Functions", []],
    "DynamoDB": ["list_tables", "TableNames", []],
    "ELBv2": ["describe_load_balancers", "LoadBalancers", []],
    "ECS": ["list_clusters", "clusterArns", []],
    "SQS": ["list_queues", "QueueUrls", []],
    "SNS": ["list_topics", "Topics", []],
    "CloudFront": ["list_distributions", "DistributionList", ["Items"]],
    "Route53": ["list_hosted_zones", "HostedZones", []],
    "IAM": ["list_roles", "Roles", []],
}

def scan_service(client, service_name, config):
    method_name, result_key, nested_keys = config
    method = getattr(client, method_name)
    try:
        resp = method()
        data = resp[result_key]
        for key in nested_keys:
            data = data.get(key, data)
        if isinstance(data, list):
            return [(service_name, item) for item in data], len(data)
        return [(service_name, {"name": item}) for item in data], len(data)
    except Exception as e:
        return [], 0

def scan_region(region):
    results = []
    counts = {}
    session = boto3.Session(region_name=region)
    for service, config in SCANNERS.items():
        client_name = service.split("::")[0].lower()
        if client_name == "elbv2":
            client_name = "elbv2"
        try:
            if client_name == "s3":
                # S3 é global, não regional
                cli = session.client(client_name, region_name="us-east-1")
            else:
                cli = session.client(client_name)
            items, count = scan_service(cli, service, config)
            results.extend(items)
            if count > 0:
                counts[service] = counts.get(service, 0) + count
        except Exception:
            pass
    return region, results, counts

def main():
    session = boto3.Session()
    account_id = session.client("sts").get_caller_identity()["Account"]
    print(f"Conta: {account_id}")
    print(f"Início: {datetime.now().isoformat()}")
    print("=" * 60)

    # Descobrir regiões ativas
    ec2 = session.client("ec2", region_name="us-east-1")
    regions = [r["RegionName"] for r in ec2.describe_regions()["Regions"]]

    all_results = {}
    all_counts = Counter()

    with ThreadPoolExecutor(max_workers=10) as executor:
        futures = [executor.submit(scan_region, r) for r in regions]
        for future in as_completed(futures):
            region, results, counts = future.result()
            all_results[region] = results
            all_counts.update(counts)

    # Sumário
    print("\nRecursos por serviço (total geral):")
    print("-" * 40)
    for service, count in all_counts.most_common():
        print(f"{count:5d}  {service}")

    total = sum(all_counts.values())
    print("-" * 40)
    print(f"{total:5d}  TOTAL")
    print(f"Fim: {datetime.now().isoformat()}")

if __name__ == "__main__":
    from collections import Counter
    main()
```

---

## 5. CloudQuery (Open Source)

Ferramenta de código aberto que sincroniza recursos AWS para um banco SQL (PostgreSQL, DuckDB, etc).

### Instalação

```bash
# macOS
brew install cloudquery/tap/cloudquery

# Linux
curl -L https://github.com/cloudquery/cloudquery/releases/latest/download/cloudquery_linux_amd64 -o /usr/local/bin/cloudquery
chmod +x /usr/local/bin/cloudquery
```

### Configuração

```yaml title="cloudquery.yml"
kind: source
spec:
  name: aws
  path: cloudquery/aws
  version: "v25.0.0"
  tables: ["aws_*"]
  destinations: ["postgresql"]
---
kind: destination
spec:
  name: postgresql
  path: cloudquery/postgresql
  version: "v8.0.0"
  spec:
    connection_string: ${PG_CONNECTION_STRING}
```

### Sincronizar

```bash
# Sync completo
cloudquery sync cloudquery.yml

# Consultar recursos por serviço
psql -c "SELECT DISTINCT _cq_service_name as servico, count(*) as total
FROM aws_resources GROUP BY _cq_service_name ORDER BY total DESC;"
```

---

## 6. Terraform (Resource Count)

Se você gerencia infra com Terraform, pode usar `data sources` para descobrir recursos existentes.

```hcl
# Descobrir todos os buckets S3
data "aws_s3_buckets" "all" {}

# Descobrir instâncias EC2 por tag
data "aws_instances" "web" {
  filter {
    name   = "tag:Environment"
    values = ["production"]
  }
}

output "all_buckets" {
  value = data.aws_s3_buckets.all.ids
}

output "web_instances" {
  value = data.aws_instances.web.ids
}
```

---

## 7. Steampipe (Open Source)

Alternativa ao CloudQuery. Usa SQL para consultar recursos AWS em tempo real (sem sync).

```bash
# Instalar
brew install steampipe
steampipe plugin install aws

# Consultar
steampipe query "SELECT DISTINCT service, count(*) FROM aws_all_resources GROUP BY service ORDER BY count DESC"
```

---

## Comparação dos Métodos

| Método | Cobertura | Velocidade | Requer Config | Offline | Preço |
|---|---|---|---|---|---|
| **Resource Explorer** | ~200 tipos | Rápido | Sim (1x) | Sim | Grátis |
| **Tag Editor** | ~200 tipos | Médio | Não | Não | Grátis |
| **AWS Config** | ~300+ tipos | Lento | Sim (Config) | Sim | Pago |
| **Boto3 Script** | ~20 tipos (custom) | Variável | Não | Sim | Grátis |
| **CloudQuery** | ~300+ tipos | Lento (sync) | Sim | Sim | Open Source |
| **Steampipe** | ~300+ tipos | Em tempo real | Sim | Não | Open Source |
| **Terraform data** | Limitado | Rápido | Sim (state) | Sim | Grátis |

---

## Recomendação

| Cenário | Ferramenta |
|---|---|
| **Quick & dirty** (uma vez) | Tag Editor (Console) |
| **Inventário contínuo** | Resource Explorer + AWS Config |
| **Auditoria de segurança** | AWS Config Advanced Queries |
| **Análise avançada** (SQL, BI) | CloudQuery ou Steampipe |
| **Automação/Customização** | Script boto3 |
| **IaC completo** | Terraform + Resource Explorer |

**Setup mínimo recomendado:**

```bash
# 1. Habilitar Resource Explorer
aws resource-explorer-2 create-index --region us-east-1

# 2. Consulta inicial
aws resource-explorer-2 search \
  --query-string "resourcetype:AWS::*" \
  --output table

# 3. (Opcional) Habilitar AWS Config para auditoria contínua
aws configservice put-configuration-recorder \
  --configuration-recorder name=default,roleARN=arn:aws:iam::$(aws sts get-caller-identity --query Account --output text):role/aws-service-role/config.amazonaws.com/AWSServiceRoleForConfig
```
