# AWS CodeCommit

## O que é?
Serviço gerenciado de **repositórios Git** privados e seguros. Alternativa ao GitHub/GitLab.

## Características
- **Repositórios privados:** Criptografados em repouso e trânsito
- **Integração:** CodeBuild, CodeDeploy, CodePipeline
- **Autenticação:** IAM, SSH, HTTPS
- **Pull requests:** Code review integrado
- **Notificações:** SNS, Lambda, CloudWatch Events

## Casos de Uso
- Repositórios privados de alto compliance
- Organizações que já usam ecossistema AWS
- CI/CD totalmente dentro da AWS

## Exemplo Terraform

```hcl
resource "aws_codecommit_repository" "app" {
  repository_name = "minha-aplicacao"
  description     = "Repositório da aplicação principal"
  default_branch  = "main"

  tags = {
    Name = "CodeCommit-App"
  }
}
```
