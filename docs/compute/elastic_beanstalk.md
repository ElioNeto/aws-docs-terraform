# AWS Elastic Beanstalk

## O que é?
Serviço **PaaS (Platform as a Service)** que automatiza o deploy e a escala de aplicações. Você faz upload do código e ele cuida da infraestrutura.

## Características
- **Plataformas:** Java, .NET, PHP, Python, Ruby, Go, Docker
- **Ambientes:** Web Tier e Worker Tier
- **Gerenciamento:** Auto Scaling, health monitoring, rolling updates
- **Personalização:** Arquivos `.ebextensions` para customizações

## Casos de Uso
- Aplicações web tradicionais
- APIs REST
- Aplicações que precisam de deploy rápido sem gerenciar infra
- Aplicações com tráfego variável

## Exemplo Terraform

```hcl
resource "aws_elastic_beanstalk_application" "app" {
  name        = "minha-aplicacao"
  description = "App de e-commerce"
}

resource "aws_elastic_beanstalk_environment" "prod" {
  name                = "producao"
  application         = aws_elastic_beanstalk_application.app.name
  solution_stack_name = "64bit Amazon Linux 2 v5.8.0 running Node.js 16"
  tier                = "WebServer"

  setting {
    namespace = "aws:ec2:instances"
    name      = "InstanceTypes"
    value     = "t3.medium,t3.large"
  }

  setting {
    namespace = "aws:autoscaling:asg"
    name      = "MinSize"
    value     = "2"
  }

  setting {
    namespace = "aws:autoscaling:asg"
    name      = "MaxSize"
    value     = "10"
  }
}
```
