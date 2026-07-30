# AWS App Runner

## O que é?
Serviço **serverless para contêineres** que deploya aplicações sem gerenciar infraestrutura.

## Características
- **Source:** Código fonte (GitHub) ou imagem ECR
- **Auto Scaling:** Escala automática baseada em tráfego
- **HTTPS:** Certificado SSL automático
- **Custom domain:** Domínio customizado
- **Health checks:** Monitoramento automático
- **VPC:** Conectividade com recursos privados

## Casos de Uso
- Aplicações web e APIs
- Backends containerizados simples
- Deploy rápido de aplicações
- Aplicações que não precisam de orquestração complexa

## Exemplo Terraform

```hcl
resource "aws_apprunner_service" "api" {
  service_name = "api-apprunner"

  source_configuration {
    authentication_configuration {
      access_role_arn = aws_iam_role.apprunner.arn
    }
    image_repository {
      image_configuration {
        port = "8080"
      }
      image_identifier      = "${aws_ecr_repository.api.repository_url}:latest"
      image_repository_type = "ECR"
    }
    auto_deployments_enabled = true
  }

  instance_configuration {
    cpu    = "1 vCPU"
    memory = "2 GB"
  }

  tags = {
    Name = "AppRunner-API"
  }
}
```
