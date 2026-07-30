# AWS Secrets Manager

## O que é?

Secrets Manager armazena, rotaciona e gerencia segredos (senhas, chaves de API, tokens). É o lugar certo para colocar credenciais — nunca em código, nunca em variáveis de ambiente no repositório.

## Secrets Manager vs SSM Parameter Store

| Característica | Secrets Manager | SSM Parameter Store |
|---|---|---|
| **Preço/segredo** | $0.40/mês | Grátis (Standard) |
| **Preço/10k chamadas** | $0.05 | $0.05 (Advanced) |
| **Tamanho máximo** | 65.536 bytes | 8 KB |
| **Rotação** | Automática (integrada RDS) | Manual |
| **Cross-account** | Sim | Sim (Advanced) |
| **IAM Resource policy** | Sim | Sim (Advanced) |
| **Replicação multi-região** | Sim | Sim |
| **Uso recomendado** | Senhas de banco, API keys | Configs, URLs, parâmetros |

**Regra:** Secrets Manager para segredos que RODAM (senhas, tokens). SSM Parameter Store para configs que NÃO RODAM (URLs, settings, feature flags).

## Configuração

### Segredo simples com valor manual

```hcl
resource "aws_secretsmanager_secret" "api_key" {
  name                    = "producao/external/api-key"
  description             = "API Key do provedor XPTO"
  recovery_window_in_days = 30

  tags = { Name = "API-Key-Provedor" }
}

resource "aws_secretsmanager_secret_version" "api_key" {
  secret_id = aws_secretsmanager_secret.api_key.id
  secret_string = "sk-proj-chave-super-secreta"
}
```

### Segredo com JSON (credenciais de banco)

```hcl
resource "aws_secretsmanager_secret" "db" {
  name                    = "producao/db/pedidos"
  description             = "Credenciais do banco de produção"
  recovery_window_in_days = 30

  rotation_rules {
    automatically_after_days = 30
  }

  tags = { Name = "DB-Pedidos" }
}

resource "aws_secretsmanager_secret_version" "db" {
  secret_id = aws_secretsmanager_secret.db.id
  secret_string = jsonencode({
    username = "appadmin"
    password = random_password.db.result
    host     = aws_db_instance.postgres.address
    port     = 5432
    dbname   = "appdb"
    engine   = "postgres"
  })
}

resource "random_password" "db" {
  length           = 32
  special          = false
  override_special = "!@#"
}
```

## Leitura na Aplicação

### Python (boto3)

```python
import boto3
import json

secrets = boto3.client("secretsmanager")

def get_db_credentials():
    response = secrets.get_secret_value(SecretId="producao/db/pedidos")
    secret = json.loads(response["SecretString"])

    return {
        "host": secret["host"],
        "port": secret["port"],
        "database": secret["dbname"],
        "user": secret["username"],
        "password": secret["password"],
    }
```

### Lambda (via environment variable + Secrets Manager)

```python
import os
import json
import boto3

secrets = boto3.client("secretsmanager")

def handler(event, context):
    secret_name = os.environ["SECRET_NAME"]
    response = secrets.get_secret_value(SecretId=secret_name)
    secret = json.loads(response["SecretString"])

    # use secret["password"], secret["username"], etc.
```

### ECS / EKS (via secrets no task definition)

```hcl
container_definitions = jsonencode([
  {
    name = "app"
    image = "app:latest"
    secrets = [
      {
        name      = "DB_PASSWORD"
        valueFrom = aws_secretsmanager_secret.db.arn
      }
    ]
  }
])
```

## Rotação Automática

### Lambda de rotação (custom)

```python
# lambda_rotate.py
import boto3
import json
import random
import string

secrets = boto3.client("secretsmanager")
rds = boto3.client("rds")

def lambda_handler(event, context):
    secret_id = event["SecretId"]
    token = event["ClientRequestToken"]
    step = event["Step"]

    if step == "createSecret":
        create_secret(secret_id, token)
    elif step == "setSecret":
        set_secret(secret_id, token)
    elif step == "testSecret":
        test_secret(secret_id, token)
    elif step == "finishSecret":
        finish_secret(secret_id, token)

    return {}

def create_secret(secret_id, token):
    password = "".join(random.choices(string.ascii_letters + string.digits, k=32))
    secrets.put_secret_value(
        SecretId=secret_id,
        ClientRequestToken=token,
        SecretString=json.dumps({"password": password}),
        VersionStages=["AWSPENDING"],
    )
```

```hcl
resource "aws_secretsmanager_secret_rotation" "rotate" {
  secret_id           = aws_secretsmanager_secret.db.id
  rotation_lambda_arn = aws_lambda_function.rotate.arn

  rotation_rules {
    automatically_after_days = 30
  }
}
```

## Replicação Multi-Região

```hcl
resource "aws_secretsmanager_secret_replication" "replica" {
  secret_id = aws_secretsmanager_secret.db.id
  replica {
    region = "us-west-2"
  }
  replica {
    region = "eu-west-1"
  }
}
```

## Preços

| Recurso | Preço |
|---|---|
| **Segredo** | $0.40/mês |
| **10k chamadas API** | $0.05 |
| **Rotação (Lambda)** | Preço Lambda padrão (< $0.01/mês) |
| **Replicação multi-região** | $1.00/mês por réplica |

**Exemplo mensal típico:** 5 segredos × $0.40 + 10k chamadas × $0.05 = **~$2,50/mês**.

## Boas Práticas

1. **Secrets Manager para senhas** (SSM para configs simples)
2. **Rotação automática** habilitada para bancos de produção
3. **Recovery window** de 30 dias (evita exclusão acidental)
4. **IAM policy** restrita ao mínimo (`secretsmanager:GetSecretValue` no ARN exato)
5. **JSON estruturado** no SecretString (username, password, host, port, dbname)
6. **Lambda de rotação** testada antes de ativar (já vem pronta para RDS)
7. **Replicação multi-região** para DR
8. **Monitoramento**: alerte se `GetSecretValue` for chamado fora do padrão esperado
