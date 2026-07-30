# AWS KMS (Key Management Service)

## O que é?
Serviço gerenciado para **criação e controle de chaves criptográficas**. Integra-se com serviços AWS para criptografia em repouso.

## Características
- **Chaves simétricas:** AES-256, usadas pela maioria dos serviços AWS
- **Chaves assimétricas:** RSA, ECC para signing/verification
- **HSM:** FIPS 140-2 Level 2 (padrão) e Level 3 (CloudHSM)
- **Automatic rotation:** Rotação anual automática
- **Custom Key Store:** CloudHSM dedicado
- **Grants:** Delegação temporária de permissões

## Casos de Uso
- Criptografia de dados em repouso (S3, EBS, RDS)
- Criação de chaves gerenciadas pelo cliente
- Assinatura digital de documentos
- Gerenciamento de chaves para compliance (PCI, HIPAA)

## Exemplo Terraform

```hcl
resource "aws_kms_key" "main" {
  description             = "Chave principal da aplicacao"
  deletion_window_in_days = 30
  enable_key_rotation     = true
  is_enabled             = true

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

  tags = {
    Name = "Chave-Principal"
  }
}

resource "aws_kms_alias" "main" {
  name          = "alias/minhaapp"
  target_key_id = aws_kms_key.main.key_id
}

resource "aws_kms_ciphertext" "senha_db" {
  key_id = aws_kms_key.main.key_id
  plaintext = "minha_senha_super_secreta"
}
```
