# AWS Secrets Manager

## O que é?
Serviço que gerencia **segredos** (senhas, chaves de API, tokens) com rotação automática.

## Características
- **Rotação automática:** Integrado com RDS, Redshift, DocumentDB
- **Criptografia:** KMS (AES-256)
- **Auditoria:** CloudTrail para todas as operações
- **Cross-account:** Compartilhamento de segredos entre contas
- **Replicação multi-região**

## Casos de Uso
- Senhas de banco de dados (RDS, Aurora)
- Chaves de API para integrações
- Tokens OAuth / JWT
- Certificados TLS (não públicos)

## Exemplo Terraform

```hcl
resource "aws_secretsmanager_secret" "db_credentials" {
  name = "producao/db/pedidos"
  description = "Credenciais do banco de dados de producao"

  rotation_rules {
    automatically_after_days = 30
  }

  tags = {
    Name = "DB-Credentials-Prod"
  }
}

resource "aws_secretsmanager_secret_version" "current" {
  secret_id = aws_secretsmanager_secret.db_credentials.id
  secret_string = jsonencode({
    username = "admin"
    password = "senha_segura_123"
    host     = "db.producao.internal"
    port     = 5432
    dbname   = "pedidos"
  })
}
```
