# AWS IAM (Identity and Access Management)

## O que é?
Serviço que **gerencia acesso** a recursos da AWS de forma segura. Define quem (autenticação) pode fazer o que (autorização).

## Características
- **Users:** Representam pessoas ou aplicações
- **Groups:** Conjunto de usuários com permissões comuns
- **Roles:** Permissões assumidas por serviços AWS
- **Policies:** Documentos JSON que definem permissões
- **Identity Federation:** SAML 2.0, OIDC, Active Directory
- **Access Analyzer:** Identifica recursos compartilhados publicamente
- **Credential Report:** Relatório de credenciais do usuário

## Casos de Uso
- Controle de acesso granular a recursos AWS
- Acesso entre contas (cross-account roles)
- Automação com roles para EC2, Lambda, ECS
- Federação com SSO corporativo
- Rotação de credenciais

## Exemplo Terraform

```hcl
resource "aws_iam_user" "developers" {
  count = 3
  name  = "dev-${count.index + 1}"
}

resource "aws_iam_group" "developers" {
  name = "Developers"
}

resource "aws_iam_group_membership" "dev_team" {
  name  = "dev-group-membership"
  group = aws_iam_group.developers.name
  users = aws_iam_user.developers[*].name
}

resource "aws_iam_group_policy_attachment" "dev_policies" {
  count      = length(var.developer_policies)
  group      = aws_iam_group.developers.name
  policy_arn = element(var.developer_policies, count.index)
}

resource "aws_iam_role" "ec2_s3_access" {
  name = "ec2-s3-access"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "s3_read" {
  role       = aws_iam_role.ec2_s3_access.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonS3ReadOnlyAccess"
}

resource "aws_iam_instance_profile" "ec2_profile" {
  name = "ec2-s3-profile"
  role = aws_iam_role.ec2_s3_access.name
}

resource "aws_iam_policy" "custom" {
  name        = "CustomPolicy"
  description = "Política customizada para acesso limitado"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:PutObject",
          "s3:GetObject"
        ]
        Resource = "arn:aws:s3:::meu-bucket/*"
      }
    ]
  })
}
```
