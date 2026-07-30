# Amazon Route 53

## O que é?
Serviço de **DNS (Domain Name System)** gerenciado com roteamento global, health checks e registro de domínios.

## Características
- **Routing policies:** Simple, Weighted, Latency, Failover, Geolocation, Geoproximity, Multi-value
- **Health checks:** Monitoramento de endpoints com failover automático
- **Alias records:** Mapeamento para AWS services (ALB, CloudFront, S3)
- **DNSSEC:** Assinatura de zonas
- **Resolver:** DNS híbrido entre on-premises e AWS
- **Domain registration:** Compra e gerenciamento de domínios

## Casos de Uso
- Roteamento de tráfego para aplicações multi-região
- Failover automático entre regiões
- Balanceamento de carga global
- Monitoramento e health checking de endpoints
- DNS privado dentro da VPC

## Exemplo Terraform

```hcl
resource "aws_route53_zone" "main" {
  name = "minhaempresa.com.br"

  tags = {
    Name = "Zona-Principal"
  }
}

resource "aws_route53_record" "www" {
  zone_id = aws_route53_zone.main.zone_id
  name    = "www.minhaempresa.com.br"
  type    = "A"

  alias {
    name                   = aws_lb.app.dns_name
    zone_id                = aws_lb.app.zone_id
    evaluate_target_health = true
  }
}

resource "aws_route53_record" "api_weighted" {
  zone_id = aws_route53_zone.main.zone_id
  name    = "api.minhaempresa.com.br"
  type    = "A"
  set_identifier = "us-east-1"

  weighted_routing_policy {
    weight = 70
  }

  alias {
    name                   = aws_lb.us_east.dns_name
    zone_id                = aws_lb.us_east.zone_id
    evaluate_target_health = true
  }
}

resource "aws_route53_health_check" "api" {
  fqdn              = "api.minhaempresa.com.br"
  port              = 443
  type              = "HTTPS"
  resource_path     = "/health"
  failure_threshold = 3
  request_interval  = 30

  tags = {
    Name = "HealthCheck-API"
  }
}
```
