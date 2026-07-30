# Amazon Lightsail

## O que é?

Lightsail é a versão simplificada da AWS para quem não precisa da complexidade de VPC, subnets, múltiplas AZs e dezenas de serviços integrados. É um **VPS (Virtual Private Server)** com preço fixo mensal — você paga um valor e recebe vCPU, RAM, SSD e transferência de dados.

**Para quem é:**
- Iniciantes em cloud (vindo de DigitalOcean, Linode, Vultr)
- Projetos pequenos (portfolio, landing page, blog WordPress)
- MVPs e prototipação rápida
- Aplicações que não precisam de alta disponibilidade

**Para quem NÃO é:**
- Aplicações enterprise com requisitos de SLA
- Trabalhos que exigem vCPU > 8 ou RAM > 32 GB
- Arquiteturas multi-AZ ou multi-região
- Workloads que precisam de integração com dezenas de serviços AWS

## Planos (Bundle)

| Bundle | vCPU | RAM | SSD | Transferência | Preço/mês |
|---|---|---|---|---|---|
| **Micro** | 1 | 0.5 GB | 20 GB | 1 TB | $3.50 |
| **Small** | 1 | 1 GB | 40 GB | 2 TB | $5.00 |
| **Medium** | 1 | 2 GB | 60 GB | 3 TB | $10.00 |
| **Large** | 2 | 4 GB | 80 GB | 4 TB | $20.00 |
| **XLarge** | 2 | 8 GB | 160 GB | 5 TB | $40.00 |
| **2XL** | 4 | 16 GB | 320 GB | 6 TB | $80.00 |
| **4XL** | 8 | 32 GB | 640 GB | 7 TB | $160.00 |

## Configuração Terraform

```hcl
# Instância WordPress
resource "aws_lightsail_instance" "wordpress" {
  name              = "meu-site"
  availability_zone = "us-east-1a"
  blueprint_id      = "wordpress"       # Imagem: WordPress, LAMP, Node.js, etc.
  bundle_id         = "medium_2_0"       # Plano: micro_2_0, small_2_0, medium_2_0, etc.
  key_pair_name     = "minha-chave"

  tags = {
    Name = "WordPress-Site"
  }
}

# Static IP
resource "aws_lightsail_static_ip" "ip" {
  name = "meu-site-ip"
}

resource "aws_lightsail_static_ip_attachment" "ip" {
  static_ip_name = aws_lightsail_static_ip.ip.name
  instance_name  = aws_lightsail_instance.wordpress.name
}

# Firewall rules
resource "aws_lightsail_instance_public_ports" "firewall" {
  instance_name = aws_lightsail_instance.wordpress.name

  port_info {
    protocol  = "tcp"
    from_port = 80
    to_port   = 80
    cidr_list = ["0.0.0.0/0"]
  }

  port_info {
    protocol  = "tcp"
    from_port = 443
    to_port   = 443
    cidr_list = ["0.0.0.0/0"]
  }

  port_info {
    protocol  = "tcp"
    from_port = 22
    to_port   = 22
    cidr_list = ["SEU_IP/32"]
  }
}

# Database (Lightsail DB)
resource "aws_lightsail_database" "db" {
  relational_database_name = "meu-banco"
  blueprint_id            = "mysql_8_0"
  bundle_id               = "micro_1_0"
  master_database_name    = "wordpress"
  master_username         = "dbadmin"
  master_password         = var.db_password
  publicly_accessible     = false

  tags = { Name = "MySQL-Blog" }
}

# Snapshot (backup)
resource "aws_lightsail_instance_snapshot" "backup" {
  instance_name       = aws_lightsail_instance.wordpress.name
  instance_snapshot_name = "backup-semanal"
}

# Container Service (Lightsail Containers)
resource "aws_lightsail_container_service" "api" {
  name        = "api-service"
  power       = "nano"    # nano, micro, small, medium, large
  scale       = 1
  is_disabled = false

  tags = { Name = "API-Container" }
}

resource "aws_lightsail_container_service_deployment" "api" {
  service_name = aws_lightsail_container_service.api.name

  containers {
    container_name = "api"
    image          = "nginx:alpine"
    command        = []
    environment {
      key   = "NODE_ENV"
      value = "production"
    }
    ports {
      port        = 80
      protocol    = "HTTP"
    }
  }

  public_endpoint {
    container_name = "api"
    container_port = 80
  }
}

# Load Balancer
resource "aws_lightsail_lb" "lb" {
  name              = "meu-lb"
  health_check_path = "/"
  instance_port     = 80

  tags = { Name = "LB-Principal" }
}

resource "aws_lightsail_lb_attachment" "attach" {
  lb_name       = aws_lightsail_lb.lb.name
  instance_name = aws_lightsail_instance.wordpress.name
}

# CDN (Lightsail CDN)
resource "aws_lightsail_distribution" "cdn" {
  name      = "meu-cdn"
  bundle_id = "small_1_0"

  origin {
    name        = "origin-site"
    region_name = "us-east-1"
  }

  default_cache_behavior {
    behavior = "cache"
  }
}
```

## Blueprints (Imagens)

| Blueprint | SO / Stack |
|---|---|
| `amazon_linux_2` | Amazon Linux 2 |
| `ubuntu_22_04` | Ubuntu Server 22.04 LTS |
| `wordpress` | WordPress + Apache + MySQL |
| `lamp_8_3` | Linux + Apache + MySQL + PHP 8.3 |
| `nodejs_18` | Node.js 18 |
| `nginx` | Nginx |
| `mean` | MongoDB + Express + Angular + Node.js |
| `docker` | Docker CE |
| `joomla` | Joomla + Apache + MySQL |
| `magento` | Magento + Apache + MySQL |

## Lightsail vs EC2

| Aspecto | **Lightsail** | **EC2** |
|---|---|---|
| **VPC** | Gerenciada (automática) | Manual |
| **Subnets** | Automática | Manual |
| **Security Groups** | Port-based (simples) | SG completo |
| **Preço** | Fixo (bundles) | Por hora + recursos |
| **Múltiplas AZs** | Não (LB + CDN disponível) | Sim |
| **Integração AWS** | Limitada | Total |
| **Snapshots** | Sim (manual + automático) | Sim (manual + DLM) |
| **GPU** | Não | Sim |
| **VPC Peering** | Limitado | Completo |
| **IAM roles** | Limitado | Completo |

## Limitações

- Máximo 20 instâncias por conta (pode solicitar aumento)
- Máximo 5 databases por conta
- Máximo 5 load balancers
- **Não suporta VPC peering** completo (só com VPC importada)
- **Não suporta Transit Gateway** ou Direct Connect
- **Não suporta Lambda, SQS, SNS** como serviços integrados (você pode usar APIs externas)
- Lightsail CDN tem menos features que CloudFront

## Boas Práticas

1. **Snapshots automáticos** configurados para instâncias de produção
2. **Static IP** para não perder o IP ao reiniciar
3. **Firewall** restrinja SSH ao seu IP
4. **Load Balancer** para alta disponibilidade (embora dentro da mesma AZ)
5. **Database separada** da instância (use Lightsail Database)
6. **Migração para EC2** se o projeto crescer (há guia de migração)
7. **Lightsail é ótimo para começar**, mas planeje a migração para EC2/ECS antes de atingir os limites
