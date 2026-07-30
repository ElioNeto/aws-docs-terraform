# AWS Secrets Manager

## O que é?
Serviço que gerencia **segredos** (senhas, chaves de API, tokens) com rotação automática integrada a bancos de dados AWS.

## Secrets Manager vs SSM Parameter Store

| Característica | Secrets Manager | SSM Parameter Store |
|---|---|---|
| **Rotação automática** | Sim (integrado RDS, Redshift) | Não |
| **Preço por segredo** | $0.40/mês | Grátis (Standard) / $0.05 (Advanced) |
| **Preço por 10k chamadas** | $0.05 | $0.05 (Standard) |
| **Tamanho máximo** | 65.536 bytes | 8 KB (Standard) / 8 KB (Advanced) |
| **Cross-account** | Sim (policy) | Sim (Advanced tier) |
| **CloudFormation** | Suporte total | Suporte total |

## Configuração Básica

```hcl
resource "aws_secretsmanager_secret" "db" {
  name                    = "producao/db/pedidos"
  description             = "Credenciais do banco de dados de produção"
  recovery_window_in_days = 30

  # Rotação automática (a cada 30 dias)
  rotation_rules {
    automatically_after_days = 30
  }

  tags = { Name = "DB-Credentials" }
}

resource "aws_secretsmanager_secret_version" "db" {
  secret_id = aws_secretsmanager_secret.db.id
  secret_string = jsonencode({
    username = "appadmin"
    password = random_password.db.result
    host     = aws_db_instance.postgres.address
    port     = 5432
    dbname   = "appdb"
  })
}

resource "random_password" "db" {
  length  = 32
  special = false
}
```

## Rotação com Lambda

```hcl
resource "aws_lambda_function" "rotate_db" {
  filename      = "rotate.zip"
  function_name = "rotate-db-credentials"
  role          = aws_iam_role.rotate.arn
  handler       = "rotate.handler"
  runtime       = "python3.12"
  timeout       = 60

  environment {
    variables = {
      SECRET_ID = aws_secretsmanager_secret.db.name
    }
  }
}

resource "aws_lambda_permission" "secrets" {
  statement_id  = "AllowSecretsManager"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.rotate_db.function_name
  principal     = "secretsmanager.amazonaws.com"
}

resource "aws_secretsmanager_secret_rotation" "rotate" {
  secret_id           = aws_secretsmanager_secret.db.id
  rotation_lambda_arn = aws_lambda_function.rotate_db.arn

  rotation_rules {
    automatically_after_days = 30
  }
}
```

## Lendo Segredos (Aplicação)

```python
import boto3
import json

client = boto3.client("secretsmanager")
response = client.get_secret_value(SecretId="producao/db/pedidos")
secret = json.loads(response["SecretString"])

db_url = f"postgresql://{secret['username']}:{secret['password']}@{secret['host']}:{secret['port']}/{secret['dbname']}"
```

## Preços

| Recurso | Custo |
|---|---|
| **Segredo** | $0.40/mês |
| **10k chamadas API** | $0.05 |
| **Rotação (Lambda)** | Preço Lambda padrão |
| **Replicação multi-região** | $1.00/mês por réplica |

## Boas Práticas

- **Sempre use Secrets Manager** para senhas de banco (rotação automática)
- **SSM Parameter Store** para configs não sensíveis (menor custo)
- **Recovery window** de 30 dias (evita exclusão acidental)
- **Rotação automática** habilitada para bancos de produção
- **IAM policy** restrita ao mínimo de segredos necessário (`secretsmanager:GetSecretValue` + ARN específico)
- **Monitoramento**: alerte se `GetSecretValue` for chamado de fora do horário comercial
