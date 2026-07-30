# AWS IAM (Identity and Access Management)

## O que é?
Serviço que gerencia **acesso** a recursos AWS. Define **quem** (autenticação) pode fazer **o que** (autorização) em **quais** recursos.

## Estrutura

```mermaid
graph LR
    User["IAM User<br/>Pessoa / App"] --> Group["IAM Group<br/>Conjunto de usuários"]
    User --> Role["IAM Role<br/>Permissão temporária"]
    Role --> Policy["IAM Policy<br/>Documento JSON"]
    Group --> Policy
    Policy --> Action["Ações<br/>s3:GetObject"]
    Policy --> Resource["Recursos<br/>arn:aws:s3:::bucket/*"]
```

## Tipos de Políticas

| Tipo | Escopo | Exemplo |
|---|---|---|
| **AWS Managed** | Serviço AWS, pré-definida | `AmazonS3ReadOnlyAccess` |
| **Customer Managed** | Criada por você | `MinhaApp-Policy` |
| **Inline** | Embutida no usuário/role | Só existe vinculada |
| **Resource-Based** | No recurso (bucket policy) | S3 Bucket Policy |
| **Service Control (SCP)** | Organizational Units | Governança multi-conta |

## Política Least Privilege

### Exemplo Restrito: Worker

```hcl
resource "aws_iam_policy" "worker" {
  name = "worker-restricted"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "SQS"
        Effect = "Allow"
        Action = [
          "sqs:ReceiveMessage",
          "sqs:DeleteMessage",
          "sqs:GetQueueAttributes"
        ]
        Resource = "arn:aws:sqs:us-east-1:123456789012:fila-pedidos"
      },
      {
        Sid    = "S3Data"
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject"
        ]
        Resource = [
          "arn:aws:s3:::data-lake/dados/*",
          "arn:aws:s3:::data-lake/resultados/*"
        ]
      },
      {
        Sid    = "DenyDelete"
        Effect = "Deny"
        Action = [
          "s3:DeleteObject",
          "sqs:DeleteQueue"
        ]
        Resource = "*"
      }
    ]
  })
}
```

### Exemplo: Acesso ao Secrets Manager

```hcl
resource "aws_iam_policy" "secret_reader" {
  name = "secret-reader"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "secretsmanager:GetSecretValue",
        "secretsmanager:DescribeSecret"
      ]
      Resource = "arn:aws:secretsmanager:us-east-1:123456789012:secret:producao/*"
      Condition = {
        StringEquals = {
          "aws:ResourceTag/Environment" = "producao"
        }
      }
    }]
  })
}
```

## IAM Roles (Assumir Permissões)

```hcl
# EC2 Role
resource "aws_iam_role" "ec2" {
  name = "ec2-s3-access"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = {
        Service = "ec2.amazonaws.com"
      }
    }]
  })
}

# Lambda Role
resource "aws_iam_role" "lambda" {
  name = "lambda-dynamo"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = {
        Service = "lambda.amazonaws.com"
      }
    }]
  })
}

# Cross-Account Role
resource "aws_iam_role" "cross_account" {
  name = "cross-account-admin"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = {
        AWS = "arn:aws:iam::987654321098:root"
      }
      Condition = {
        Bool = {
          "aws:MultiFactorAuthPresent" = "true"
        }
      }
    }]
  })
}
```

## Identity Federation (SSO)

```hcl
# SAML 2.0
resource "aws_iam_saml_provider" "corp" {
  name                   = "corp-saml"
  saml_metadata_document = file("metadata.xml")
}

# OIDC (GitHub Actions, EKS)
resource "aws_iam_openid_connect_provider" "github" {
  url = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
  thumbprint_list = [var.github_thumbprint]
}
```

## Access Analyzer

```hcl
resource "aws_accessanalyzer_analyzer" "main" {
  analyzer_name = "access-analyzer"
  type          = "ACCOUNT"
}
```

## Credential Report

```bash
aws iam generate-credential-report
aws iam get-credential-report --output text --query Content | base64 -d
```

## Exemplo: Usuário Programático

```hcl
resource "aws_iam_user" "deploy" {
  name = "deploy-bot"
}

resource "aws_iam_user_policy_attachment" "deploy" {
  user       = aws_iam_user.deploy.name
  policy_arn = "arn:aws:iam::aws:policy/PowerUserAccess"
}

resource "aws_iam_access_key" "deploy" {
  user = aws_iam_user.deploy.name
}
```

## Limites por Conta

| Recurso | Limite |
|---|---|
| **Roles** | 5.000 |
| **Users** | 5.000 |
| **Groups** | 300 |
| **Customer managed policies** | 5.000 |
| **Tamanho da policy** | 6.144 caracteres |
| **Groups per user** | 10 |

## Boas Práticas

- **Sempre usado IAM Role** em vez de User para serviços (EC2, Lambda, ECS)
- **Least privilege**: conceda apenas as permissões necessárias
- **Conditions**: restrinja por IP, MFA, horário, tags
- **Access Analyzer**: identifique recursos compartilhados externamente
- **Credential report**: audite credenciais regularmente
- **Rotação de chaves**: troque access keys a cada 90 dias
- **MFA**: obrigatório para usuários com acesso ao console
- **SCP**: para governança em Organization
- **IRSA**: para pods no EKS (evita keys estáticas)
