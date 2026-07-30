# AWS KMS (Key Management Service)

## O que é?

KMS é o serviço central de criptografia da AWS. Ele cria e gerencia chaves criptográficas que outros serviços usam para criptografar dados em repouso.

Todo serviço AWS que oferece criptografia — S3, EBS, RDS, SQS, DynamoDB, Lambda — integra com KMS.

## Tipos de Chave

| Tipo | Quem gerencia | Rotação | Custo | Uso |
|---|---|---|---|---|
| **AWS Managed** | AWS | Automática (anual) | Grátis | S3, EBS, RDS padrão |
| **Customer Managed** | Você | Automática (anual) ou manual | $1/mês + $0.03/10k chamadas | Controle total |
| **Custom Key Store** | Você (via CloudHSM) | Você define | $1/mês + HSM $$ | FIPS 140-2 Level 3 |
| **AWS Owned** | AWS | N/A | Grátis | Multi-tenant (logs) |

## Customer Managed Key (CMK)

```hcl
resource "aws_kms_key" "primary" {
  description             = "Chave principal da aplicação"
  deletion_window_in_days = 30
  enable_key_rotation     = true
  is_enabled             = true
  multi_region           = true

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "Enable IAM User Permissions"
        Effect = "Allow"
        Principal = {
          AWS = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"
        }
        Action   = "kms:*"
        Resource = "*"
      },
      {
        Sid    = "Allow Lambda Decrypt"
        Effect = "Allow"
        Principal = {
          AWS = aws_iam_role.lambda.arn
        }
        Action = [
          "kms:Decrypt",
          "kms:GenerateDataKey"
        ]
        Resource = "*"
      }
    ]
  })

  tags = { Name = "Chave-Principal" }
}

resource "aws_kms_alias" "primary" {
  name          = "alias/app-primary"
  target_key_id = aws_kms_key.primary.key_id
}
```

### Key Policy (Controle de Acesso)

A Key Policy é o único lugar que pode negar acesso a uma chave KMS, mesmo para administradores IAM.

**Boilerplate mínima:**

```json
{
  "Sid": "Enable IAM User Permissions",
  "Effect": "Allow",
  "Principal": {
    "AWS": "arn:aws:iam::ACCOUNT_ID:root"
  },
  "Action": "kms:*",
  "Resource": "*"
}
```

**Permitir apenas Decrypt para uma role específica:**

```json
{
  "Sid": "Allow Decrypt Only",
  "Effect": "Allow",
  "Principal": {
    "AWS": "arn:aws:iam::ACCOUNT_ID:role/app-role"
  },
  "Action": [
    "kms:Decrypt",
    "kms:DescribeKey"
  ],
  "Resource": "*",
  "Condition": {
    "ForAnyValue:StringLike": {
      "kms:EncryptionContext:service": "s3"
    }
  }
}
```

## Uso com Serviços AWS

```hcl
# --- S3 ---
resource "aws_s3_bucket_server_side_encryption_configuration" "s3" {
  bucket = aws_s3_bucket.data.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.primary.arn
    }
    bucket_key_enabled = true  # reduz chamadas KMS em 99%
  }
}

# --- EBS ---
resource "aws_ebs_volume" "ebs" {
  encrypted  = true
  kms_key_id = aws_kms_key.primary.arn
}

# --- RDS ---
resource "aws_db_instance" "rds" {
  storage_encrypted = true
  kms_key_id        = aws_kms_key.primary.arn
}

# --- SQS ---
resource "aws_sqs_queue" "sqs" {
  kms_master_key_id = aws_kms_key.primary.arn
  kms_data_key_reuse_period_seconds = 300
}

# --- DynamoDB ---
resource "aws_dynamodb_table" "ddb" {
  server_side_encryption {
    enabled     = true
    kms_key_arn = aws_kms_key.primary.arn
  }
}

# --- Lambda ---
resource "aws_lambda_function" "fn" {
  environment {
    variables = {
      MEU_SEGREDO = aws_kms_ciphertext.segredo.ciphertext_blob
    }
  }
}

# --- CloudTrail ---
resource "aws_cloudtrail" "trail" {
  kms_key_id = aws_kms_key.primary.arn
}
```

## Criptografia Assimétrica

Para signing e verificação fora da AWS:

```hcl
resource "aws_kms_key" "rsa_signing" {
  description              = "Chave RSA para assinatura digital"
  key_usage                = "SIGN_VERIFY"
  customer_master_key_spec = "RSA_4096"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = { AWS = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root" }
      Action   = "kms:*"
      Resource = "*"
    }]
  })
}

resource "aws_kms_alias" "rsa" {
  name          = "alias/rsa-signing"
  target_key_id = aws_kms_key.rsa_signing.key_id
}
```

## Chave Multi-Região

```hcl
# Primária em us-east-1
resource "aws_kms_key" "primary" {
  multi_region = true
}

# Réplica em us-west-2 (mesmo material de chave)
resource "aws_kms_key" "replica" {
  provider    = aws.us-west-2
  multi_region = true
}

resource "aws_kms_replica_key" "us_west_2" {
  provider           = aws.us-west-2
  primary_key_arn    = aws_kms_key.primary.arn
  deletion_window_in_days = 30
}
```

**Uso:** CRR do S3, Aurora Global Database — a mesma chave criptografa dados em ambas regiões.

## Custos

| Componente | Preço |
|---|---|
| Customer Managed Key | $1/mês (primeiras 20 chaves) |
| Chave assimétrica | $1/mês |
| Custom Key Store | $1/mês + CloudHSM ~$1.600/mês |
| CreateKey | $0 |
| Encrypt/Decrypt | $0.03/10k operações |
| GenerateDataKey | $0.03/10k operações |
| Re-Encrypt | $0.03/10k operações |
| **Grants** | $0 |
| **Aliases** | $0 |

**Exemplo mensal típico:** 3 chaves × $1 + 50k chamadas × $0.03/10k = ~$3,15/mês.

## Prevenção de Exclusão Acidental

Nunca exclua uma chave KMS em produção. Dados criptografados com ela se tornam **irrecuperáveis**.

```hcl
resource "aws_kms_key" "main" {
  deletion_window_in_days = 30  # período de "ok, confirma?"
  # Após 30 dias, a AWS exclui permanentemente
}
```

**Se precisar desativar temporariamente:** use `is_enabled = false` em vez de excluir.

## Boas Práticas

1. **Chave por ambiente (dev/staging/prod)** — nunca compartilhe a mesma chave
2. **Aliases** (`alias/app/prod/db`) em vez de ARNs (facilita rotação)
3. **Rotação automática** habilitada
4. **Multi-região** para DR (S3 CRR, Aurora Global)
5. **Key policy strict** — apenas root pode administrar
6. **CloudTrail** para auditar uso das chaves
7. **Bucket Key** (S3) — reduz 99% das chamadas KMS, sem custo
8. **Deletion window** mínimo 30 dias — nunca 7 dias em produção
9. **Nunca exclua uma chave em uso** — os dados criptografados serão perdidos
