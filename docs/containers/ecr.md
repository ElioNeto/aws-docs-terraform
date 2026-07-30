# Amazon ECR (Elastic Container Registry)

## O que é?
Serviço de **registro de imagens Docker** gerenciado e seguro.

## Características
- **Private/Public:** Repositórios privados e públicos
- **Image scanning:** Varredura de vulnerabilidades
- **Cross-region replication:** Replicação de imagens
- **Lifecycle policies:** Limpeza automática de imagens antigas
- **IAM integration:** Controle de acesso granular

## Casos de Uso
- Armazenamento de imagens Docker para ECS/EKS
- CI/CD pipeline com push automático
- Compliance com scan de vulnerabilidades

## Exemplo Terraform

```hcl
resource "aws_ecr_repository" "app" {
  name                 = "minhaapp"
  image_tag_mutability = "MUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }

  tags = {
    Name = "ECR-App"
  }
}

resource "aws_ecr_lifecycle_policy" "cleanup" {
  repository = aws_ecr_repository.app.name
  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Manter as ultimas 5 imagens"
        selection = {
          tagStatus   = "tagged"
          tagPrefixList = ["prod"]
          countType   = "imageCountMoreThan"
          countNumber = 5
        }
        action = {
          type = "expire"
        }
      },
      {
        rulePriority = 2
        description  = "Remover imagens com mais de 30 dias"
        selection = {
          tagStatus   = "untagged"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = 30
        }
        action = {
          type = "expire"
        }
      }
    ]
  })
}
```
