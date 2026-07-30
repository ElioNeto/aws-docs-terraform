# Amazon KMS (Key Management Service)

## O que é?
Serviço gerenciado para **criação e controle de chaves criptográficas**. Integra-se com 50+ serviços AWS para criptografia em repouso.

## Tipos de Chave

| Tipo | Uso | Gerenciamento |
|---|---|---|
| **AWS Managed** | Serviços AWS (S3, RDS, EBS) | AWS gerencia |
| **Customer Managed (CMK)** | Você controla rotação e política | Você gerencia |
| **Custom Key Store** | HSM dedicado (CloudHSM) | Você gerencia (FIPS 140-2 Level 3) |
| **AWS Owned** | Multi-tenant, sem custo | AWS gerencia |

## Criação de Chave com Rotação

```hcl
resource "aws_kms_key" "main" {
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
      }
    ]
  })

  tags = { Name = "Chave-Principal" }
}

resource "aws_kms_alias" "main" {
  name          = "alias/app-primary"
  target_key_id = aws_kms_key.main.key_id
}

# Chave multi-região (para replicação)
resource "aws_kms_key" "replica" {
  provider = aws.us-west-2
  description             = "Chave réplica (mesma material)"
  deletion_window_in_days = 30
  multi_region = true

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        AWS = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"
      }
      Action   = "kms:*"
      Resource = "*"
    }]
  })
}
```

## Exemplos de Uso por Serviço

```hcl
# S3
resource "aws_s3_bucket_server_side_encryption_configuration" "secure" {
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.main.arn
    }
  }
}

# EBS
resource "aws_ebs_volume" "data" {
  encrypted  = true
  kms_key_id = aws_kms_key.main.arn
}

# RDS
resource "aws_db_instance" "db" {
  storage_encrypted = true
  kms_key_id        = aws_kms_key.main.arn
}

# SQS
resource "aws_sqs_queue" "queue" {
  kms_master_key_id = aws_kms_key.main.arn
  kms_data_key_reuse_period_seconds = 300
}

# Lambda env vars
resource "aws_lambda_function" "fn" {
  environment {
    variables = {
      MEU_SEGREDO = aws_kms_ciphertext.segredo.ciphertext_blob
    }
  }
}
```

## Grants (Permissões Temporárias)

```hcl
resource "aws_kms_grant" "lambda" {
  name              = "lambda-decrypt-grant"
  key_id            = aws_kms_key.main.key_id
  grantee_principal = aws_iam_role.lambda.arn
  operations        = ["Decrypt", "GenerateDataKey"]
  retire_limit      = 3600
}
```

## Criptografia Assimétrica

```hcl
resource "aws_kms_key" "rsa_key" {
  description            = "Chave RSA para signing"
  key_usage              = "SIGN_VERIFY"
  customer_master_key_spec = "RSA_4096"
}
```

## Boas Práticas

- **Rotação automática** habilitada (anual)
- **Aliases** em vez de ARNs (facilita troca de chave)
- **Multi-região** para DR (mesmo material de chave em outra região)
- **Least privilege** nas key policies (apenas IAM roles específicas)
- **CloudTrail** para auditar uso das chaves (quem usou, quando, qual serviço)
- **Key expiration**: `deletion_window_in_days = 30` (padrão) — pode mudar para 7
- **Custom Key Store**: apenas se precisar de HSM FIPS 140-2 Level 3
- **Chaves assimétricas** para signing/verification fora da AWS
