# Amazon Cognito

## O que é?
Serviço de **identidade e autenticação** para aplicações web e mobile. Suporta login social e MFA.

## Características
- **User Pools:** Cadastro e login de usuários
- **Identity Pools:** Acesso federado a recursos AWS
- **Integração:** Facebook, Google, Apple, SAML, OIDC
- **MFA:** TOTP, SMS, email
- **Adaptive Authentication:** Detecta comportamentos suspeitos
- **Web UI:** Tela de login customizável

## Casos de Uso
- Autenticação em aplicações web/mobile
- Login social (Google, Facebook, Apple)
- Acesso federado a recursos AWS
- Controle de acesso baseado em grupos
- Projetos serverless com autenticação

## Exemplo Terraform

```hcl
resource "aws_cognito_user_pool" "pool" {
  name = "user-pool-app"

  auto_verified_attributes = ["email"]

  password_policy {
    minimum_length    = 8
    require_lowercase = true
    require_numbers   = true
    require_symbols   = true
    require_uppercase = true
  }

  mfa_configuration = "OPTIONAL"

  software_token_mfa_configuration {
    enabled = true
  }

  account_recovery_setting {
    recovery_mechanism {
      name     = "verified_email"
      priority = 1
    }
  }

  email_configuration {
    email_sending_account = "COGNITO_DEFAULT"
  }

  schema {
    name                = "cpf"
    attribute_data_type = "String"
    mutable             = true
    required            = false

    string_attribute_constraints {
      min_length = 11
      max_length = 14
    }
  }

  tags = {
    Name = "UserPool-App"
  }
}

resource "aws_cognito_user_pool_client" "client" {
  name         = "app-client"
  user_pool_id = aws_cognito_user_pool.pool.id

  generate_secret = true
  explicit_auth_flows = [
    "ALLOW_USER_PASSWORD_AUTH",
    "ALLOW_REFRESH_TOKEN_AUTH"
  ]

  callback_urls = ["https://app.minhaempresa.com.br/login"]
  logout_urls   = ["https://app.minhaempresa.com.br"]
}
```
