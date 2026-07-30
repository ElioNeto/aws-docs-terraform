# AWS Elastic Beanstalk

## O que é?

Elastic Beanstalk é um serviço **PaaS (Platform as a Service)** onde você faz upload do código e ele gerencia a infraestrutura automaticamente: EC2, ASG, ALB, RDS, CloudWatch. Você não precisa saber como provisionar esses recursos — o Beanstalk cria e configura tudo com base na plataforma escolhida.

**Analogia:** Beanstalk é como usar um framework web (Rails, Django) versus montar um servidor do zero. Você ganha produtividade mas perde controle granular.

## Como funciona

1. Você cria um **Application** (contêiner lógico para seu projeto)
2. Cria um **Environment** (Web Tier ou Worker Tier)
3. Escolhe uma **Platform** (Node.js, Python, Docker, Java, .NET, PHP, Ruby, Go)
4. Faz upload do **Source Bundle** (.zip, .war, .jar)
5. Beanstalk cria: EC2, ASG, ALB, SG, CloudWatch alarms, S3 bucket, IAM role

## Platform Tiers

| Tier | Descrição | Scaling |
|---|---|---|
| **Web Server** | Recebe tráfego HTTP/HTTPS via ALB | Scale up/down por req. |
| **Worker** | Processa mensagens de SQS | Scale por fila |

## Platform Branches

### Python

| Branch | SO | Python | Linux |
|---|---|---|---|
| **Python 3.11** | Amazon Linux 2023 | 3.11.6 | AL2023 |
| **Python 3.10** | Amazon Linux 2 | 3.10.13 | AL2 |
| **Python 3.9** | Amazon Linux 2 | 3.9.18 | AL2 |
| **Python 3.8** | Amazon Linux 2 | 3.8.18 | AL2 |

### Node.js

| Branch | Node | SO |
|---|---|---|
| **Node.js 20** | 20.x | AL2023 |
| **Node.js 18** | 18.x | AL2 |
| **Node.js 16** | 16.x | AL2 |

### Docker

| Branch | Runtime |
|---|---|
| **Docker** | Executa Dockerfile ou docker-compose.yml |
| **ECS (pré-configurado)** | Usa ECS por baixo (recomendado) |
| **Multicontainer Docker** | docker-compose.yml com vários containers |

## Arquitetura Interna

Quando você cria um environment, Beanstalk cria:

```
Application (meu-app)
└── Environment (meu-app-prod) [WebServer]
    ├── Load Balancer (ALB)
    ├── Auto Scaling Group
    │   ├── EC2 Instance 1 (Amazon Linux + Platform)
    │   ├── EC2 Instance 2
    │   └── ...
    ├── Security Group
    ├── CloudWatch Alarms
    ├── S3 Bucket (deploy artifacts)
    ├── IAM Role (ec2-role + service-role)
    └── CloudFormation Stack (gerencia tudo)
```

Tudo é gerenciado por uma **CloudFormation stack** que o Beanstalk cria para você. Você pode ver a stack no console CloudFormation e inspecionar todos os recursos.

## Configuração Terraform

```hcl
# Application (contêiner lógico)
resource "aws_elastic_beanstalk_application" "app" {
  name        = "minha-aplicacao"
  description = "App de e-commerce"
}

# Environment (produção)
resource "aws_elastic_beanstalk_environment" "prod" {
  name                = "producao"
  application         = aws_elastic_beanstalk_application.app.name
  solution_stack_name = "64bit Amazon Linux 2023 v3.1.0 running Python 3.11"
  tier                = "WebServer"

  # EC2
  setting {
    namespace = "aws:ec2:instances"
    name      = "InstanceTypes"
    value     = "t3.medium,t3.large"
  }

  setting {
    namespace = "aws:autoscaling:launchconfiguration"
    name      = "IamInstanceProfile"
    value     = "aws-elasticbeanstalk-ec2-role"
  }

  setting {
    namespace = "aws:autoscaling:launchconfiguration"
    name      = "EC2KeyName"
    value     = var.key_name
  }

  # Auto Scaling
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

  setting {
    namespace = "aws:autoscaling:trigger"
    name      = "MeasureName"
    value     = "CPUUtilization"
  }

  setting {
    namespace = "aws:autoscaling:trigger"
    name      = "UpperThreshold"
    value     = "70"
  }

  setting {
    namespace = "aws:autoscaling:trigger"
    name      = "LowerThreshold"
    value     = "30"
  }

  # Load Balancer
  setting {
    namespace = "aws:elasticloadbalancing:loadbalancer"
    name      = "CrossZone"
    value     = "true"
  }

  # Environment variables
  setting {
    namespace = "aws:elasticbeanstalk:application:environment"
    name      = "DJANGO_SETTINGS_MODULE"
    value     = "myapp.settings.prod"
  }

  setting {
    namespace = "aws:elasticbeanstalk:application:environment"
    name      = "DB_HOST"
    value     = aws_rds_cluster.aurora.endpoint
  }

  # Rolling updates
  setting {
    namespace = "aws:autoscaling:updatepolicy:rollingupdate"
    name      = "RollingUpdateType"
    value     = "Health"
  }

  setting {
    namespace = "aws:autoscaling:updatepolicy:rollingupdate"
    name      = "MaxBatchSize"
    value     = "50"
  }

  setting {
    namespace = "aws:autoscaling:updatepolicy:rollingupdate"
    name      = "MinInstancesInService"
    value     = "1"
  }

  # Health check
  setting {
    namespace = "aws:elasticloadbalancing:healthcheck"
    name      = "Path"
    value     = "/health/"
  }

  tags = { Name = "Beanstalk-Prod" }
}
```

## Configuração via .ebextensions

Para configurações avançadas que não existem nos namespaces padrão, você cria arquivos `.ebextensions/*.config` no seu source bundle:

### `.ebextensions/01-packages.config`

```yaml
packages:
  yum:
    postgresql-devel: []
    libxml2-devel: []

commands:
  01_migrate:
    command: "source /var/app/venv/*/bin/activate && python manage.py migrate"
    cwd: "/var/app/current"
    leader_only: true
```

### `.ebextensions/02-logs.config`

```yaml
files:
  "/opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json":
    mode: "000644"
    owner: root
    group: root
    content: |
      {
        "metrics": {
          "metrics_collected": {
            "mem": { "measurement": ["mem_used_percent"] },
            "disk": { "measurement": ["disk_used_percent"] }
          }
        }
      }
```

## Deploy Strategies

| Tipo | Descrição | Downtime |
|---|---|---|
| **All at once** | Atualiza todas as instâncias simultaneamente | Sim (minutos) |
| **Rolling** | Atualiza em lotes | Mínimo |
| **Rolling with batch** | Atualiza em lotes com nova ASG | Zero |
| **Immutable** | Cria ASG nova, troca DNS | Zero |
| **Blue/Green** | Environment novo, swap CNAME | Zero (manual) |
| **Traffic splitting** | Roteia % do tráfego para nova versão (canary) | Zero |

## Beanstalk vs Alternativas

| Característica | **Beanstalk** | **ECS Fargate** | **Lambda** | **EC2 puro** |
|---|---|---|---|---|
| **Setup time** | Minutos | Minutos | Minutos | Horas |
| **Controle** | Baixo | Médio | Mínimo | Total |
| **Gerenciamento** | Automático | Container | Serverless | Manual |
| **Custo noturno** | EC2 | EC2 (se running) | $0 | EC2 |
| **Personalização SO** | Limitada | Container | Não | Total |
| **Pacotes** | Yum/Docker | Container | Lambda Layers | Yum/Docker |
| **Ideal** | MVP, equipes pequenas | Microservices escaláveis | Event-driven | Controle total |

## Monitoramento

Beanstalk cria automaticamente:

- CloudWatch alarmes de CPU (alta e baixa)
- Health dashboard no console Beanstalk
- Enhanced health reporting (se ativado)
- Rotação de logs (opcional, para S3)

```hcl
# Ativar health reporting avançado
setting {
  namespace = "aws:elasticbeanstalk:healthreporting:system"
  name      = "SystemType"
  value     = "enhanced"
}
```

## Limitações Conhecidas

- **Ambiente único por aplicação web**: você não pode ter dois ambientes web diferentes compartilhando o mesmo application
- **Customização limitada do SO**: você está preso ao Amazon Linux da plataforma
- **Deploy lento** para aplicações grandes (upload do bundle + deploy)
- **Beanstalk não scale down a zero**: sempre tem pelo menos min_size instâncias rodando (diferente de Lambda)
- **VPC complexa**: se você tem VPC com conectividade complexa, o Beanstalk pode ser limitante

## Boas Práticas

1. **Use .ebextensions** para customizações (não modifique o ambiente manualmente)
2. **Immutable deployments** em produção (zero downtime)
3. **Enhanced health reporting** ativado
4. **RDS separado do Beanstalk** (não use CreateEnvironment para RDS)
5. **Banco de dados gerenciado externamente** (RDS/Aurora criado via Terraform, não no Beanstalk)
6. **Environment variables** para config (não hardcode)
7. **Logs no CloudWatch** (não perca logs quando instância é terminada)
8. **Beanstalk é ótimo para começar**, mas considere ECS para crescimento
