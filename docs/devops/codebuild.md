# AWS CodeBuild

## O que é?
Serviço **serverless** de integração contínua. Compila, testa e empacota código.

## Características
- **Build environments:** Ubuntu, Windows, Linux, custom Docker
- **Artifacts:** S3, ECR
- **Cache:** Dependências em cache para builds rápidos
- **VPC:** Build dentro da VPC para acesso a recursos internos
- **Batch builds:** Múltiplos builds em paralelo

## Casos de Uso
- CI/CD pipelines
- Build e teste automatizados
- Análise estática de código
- Empacotamento e deploy de aplicações

## Exemplo Terraform

```hcl
resource "aws_codebuild_project" "app" {
  name          = "build-app"
  description   = "Build da aplicação principal"
  service_role  = aws_iam_role.codebuild.arn

  artifacts {
    type = "S3"
    location = aws_s3_bucket.artifacts.id
  }

  environment {
    compute_type    = "BUILD_GENERAL1_MEDIUM"
    image           = "aws/codebuild/standard:7.0"
    type            = "LINUX_CONTAINER"
    privileged_mode = true

    environment_variable {
      name  = "AWS_DEFAULT_REGION"
      value = "us-east-1"
    }
  }

  source {
    type      = "CODECOMMIT"
    location  = aws_codecommit_repository.app.clone_url_http
  }

  artifacts {
    type = "NO_ARTIFACTS"
  }

  cache {
    type = "S3"
    location = aws_s3_builder.cache.id
  }

  logs_config {
    cloudwatch_logs {
      group_name  = "codebuild-logs"
      stream_name = "app-build"
    }
  }

  tags = {
    Name = "CodeBuild-App"
  }
}
```
