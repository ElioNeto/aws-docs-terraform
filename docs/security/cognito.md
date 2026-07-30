# Amazon Cognito

## O que é?
Serviço de **identidade e autenticação** para aplicações web e mobile. Suporta login social, MFA e federação.

## Componentes

| Componente | Função |
|---|---|
| **User Pools** | Cadastro, login e gerenciamento de usuários |
| **Identity Pools** | Acesso federado a recursos AWS (STS) |
| **Cognito Sync** | Sincronização de dados do usuário entre devices |

## User Pool Completo

```hcl
resource "aws_cognito_user_pool" "pool" {
  name = "user-pool-app"

  # Política de senha
  password_policy {
    minimum_length    = 8
    require_lowercase = true
    require_uppercase = true
    require_numbers   = true
    require_symbols   = true
  }

  # MFA
  mfa_configuration = "OPTIONAL"
  software_token_mfa_configuration {
    enabled = true
  }

  # Verificação de contato
  auto_verified_attributes = ["email"]

  # Recuperação de conta
  account_recovery_setting {
    recovery_mechanism {
      name     = "verified_email"
      priority = 1
    }
  }

  # Atributos customizados
  schema {
    name                = "tenant_id"
    attribute_data_type = "String"
    mutable             = true
    required            = false
    string_attribute_constraints {
      min_length = 1
      max_length = 32
    }
  }

  # Lambda triggers
  lambda_config {
    post_confirmation = aws_lambda_function.post_signup.arn
    pre_sign_up       = aws_lambda_function.pre_signup.arn
    custom_message    = aws_lambda_function.custom_email.arn
  }

  tags = { Name = "UserPool-App" }
}

# App Client (aplicação web)
resource "aws_cognito_user_pool_client" "web" {
  name         = "web-client"
  user_pool_id = aws_cognito_user_pool.pool.id

  generate_secret = true
  explicit_auth_flows = [
    "ALLOW_USER_PASSWORD_AUTH",
    "ALLOW_REFRESH_TOKEN_AUTH"
  ]

  callback_urls = ["https://app.minhaempresa.com/login"]
  logout_urls   = ["https://app.minhaempresa.com"]

  allowed_oauth_flows  = ["code"]
  allowed_oauth_scopes = ["openid", "email", "profile"]

  supported_identity_providers = ["COGNITO"]
}

# Domínio customizado
resource "aws_cognito_user_pool_domain" "domain" {
  domain       = "auth.minhaempresa"
  user_pool_id = aws_cognito_user_pool.pool.id
}

# Grupo de usuários
resource "aws_cognito_user_group" "admin" {
  name         = "admin"
  user_pool_id = aws_cognito_user_pool.pool.id
  description  = "Administradores"
  precedence   = 1
}

resource "aws_cognito_user_group" "users" {
  name         = "users"
  user_pool_id = aws_cognito_user_pool.pool.id
  description  = "Usuários regulares"
  precedence   = 10
}
```

## Identity Pool (Acesso AWS)

```hcl
resource "aws_cognito_identity_pool" "pool" {
  identity_pool_name               = "app-identity-pool"
  allow_unauthenticated_identities = false

  cognito_identity_providers {
    client_id               = aws_cognito_user_pool_client.web.id
    provider_name           = aws_cognito_user_pool.pool.endpoint
    server_side_token_check = false
  }
}

resource "aws_iam_role" "authenticated" {
  name = "cognito-authenticated"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Federated = "cognito-identity.amazonaws.com"
      }
      Action = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "cognito-identity.amazonaws.com:aud" = aws_cognito_identity_pool.pool.id
        }
      }
    }]
  })
}
```

## Integração com API Gateway (JWT)

```hcl
resource "aws_apigatewayv2_authorizer" "jwt" {
  api_id           = aws_apigatewayv2_api.http.id
  authorizer_type  = "JWT"
  name             = "cognito-auth"
  identity_sources = ["$request.header.Authorization"]

  jwt_configuration {
    audience = [aws_cognito_user_pool_client.web.id]
    issuer   = "https://cognito-idp.us-east-1.amazonaws.com/${aws_cognito_user_pool.pool.id}"
  }
}
```

## Login Social

```hcl
resource "aws_cognito_identity_provider" "google" {
  user_pool_id  = aws_cognito_user_pool.pool.id
  provider_name = "Google"
  provider_type = "Google"
  provider_details = {
    client_id        = var.google_client_id
    client_secret    = var.google_client_secret
    authorize_scopes = "profile email openid"
  }
  attribute_mapping = {
    email    = "email"
    name     = "name"
    username = "sub"
  }
}
```

## Preços

| Recurso | Custo |
|---|---|
| **MAU (Monthly Active Users)** — primeiros 50k | Grátis |
| **MAU > 50k** | $0.0055/usuário |
| **MFA (TOTP)** | $0.002/usuário |
| **Advanced Security** | $0.05/usuário |

## Boas Práticas

- **API Gateway JWT Authorizer** (não valide token na sua aplicação — deixe o API Gateway fazer isso)
- **MFA opcional** para começar, obrigatório para admin
- **Atributos customizados** apenas para dados que não mudam (evite cog:signIn)
- **Lambda triggers** para validação customizada (post confirmation, pre sign-up)
- **Grupos de usuários** para controle de autorização (admin vs user)
- **CloudWatch Logs** para auditar tentativas de login
- **Senha forte** com requisitos de complexidade
