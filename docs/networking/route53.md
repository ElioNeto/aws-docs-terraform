# Amazon Route 53

## O que é?
Serviço de **DNS gerenciado** com roteamento global, health checks e registro de domínios. Nome vem da porta 53 (DNS).

## Routing Policies

| Policy | Uso |
|---|---|
| **Simple** | Um registro, um destino |
| **Weighted** | Distribuição percentual (teste A/B, canary) |
| **Latency** | Menor latência para o usuário |
| **Geolocation** | Baseado na localização do usuário |
| **Geoproximity** | Baseado na localização + bias ajustável |
| **Failover** | Primário + secundário com health check |
| **Multi-value** | Múltiplos registros com health check |

## Exemplo: Aplicação Multi-Região

```hcl
# Zona hospedada
resource "aws_route53_zone" "main" {
  name = "minhaempresa.com.br"

  tags = { Name = "Zona-Principal" }
}

# Health check para failover
resource "aws_route53_health_check" "api_primary" {
  fqdn              = "api.minhaempresa.com"
  port              = 443
  type              = "HTTPS"
  resource_path     = "/health"
  failure_threshold = 3
  request_interval  = 30

  tags = { Name = "health-api-primary" }
}

# Registro com failover
resource "aws_route53_record" "api" {
  zone_id = aws_route53_zone.main.zone_id
  name    = "api.minhaempresa.com"
  type    = "A"

  set_identifier = "primary"

  failover_routing_policy {
    type = "PRIMARY"
  }

  health_check_id = aws_route53_health_check.api_primary.id

  alias {
    name                   = aws_lb.us_east.dns_name
    zone_id                = aws_lb.us_east.zone_id
    evaluate_target_health = true
  }
}

# Registro secundário (DR)
resource "aws_route53_record" "api_dr" {
  zone_id = aws_route53_zone.main.zone_id
  name    = "api.minhaempresa.com"
  type    = "A"

  set_identifier = "secondary"

  failover_routing_policy {
    type = "SECONDARY"
  }

  alias {
    name                   = aws_lb.us_west.dns_name
    zone_id                = aws_lb.us_west.zone_id
    evaluate_target_health = true
  }
}
```

## Weighted Routing (Canary Deploy)

```hcl
# Versão estável (95% do tráfego)
resource "aws_route53_record" "stable" {
  zone_id = aws_route53_zone.main.zone_id
  name    = "app.minhaempresa.com"
  type    = "A"
  set_identifier = "stable"

  weighted_routing_policy {
    weight = 95
  }

  alias {
    name    = aws_lb.stable.dns_name
    zone_id = aws_lb.stable.zone_id
    evaluate_target_health = true
  }
}

# Versão canary (5% do tráfego)
resource "aws_route53_record" "canary" {
  zone_id = aws_route53_zone.main.zone_id
  name    = "app.minhaempresa.com"
  type    = "A"
  set_identifier = "canary"

  weighted_routing_policy {
    weight = 5
  }

  alias {
    name    = aws_lb.canary.dns_name
    zone_id = aws_lb.canary.zone_id
    evaluate_target_health = true
  }
}
```

## Private DNS (VPC Interno)

```hcl
resource "aws_route53_zone" "internal" {
  name = "internal.minhaempresa.com"
  vpc {
    vpc_id = aws_vpc.main.id
  }
}

resource "aws_route53_record" "db" {
  zone_id = aws_route53_zone.internal.zone_id
  name    = "db.internal.minhaempresa.com"
  type    = "CNAME"
  ttl     = 60
  records = [aws_rds_cluster.aurora.endpoint]
}
```

## DNSSEC

```hcl
resource "aws_route53_key_signing_key" "ksk" {
  hosted_zone_id             = aws_route53_zone.main.zone_id
  key_management_service_arn = aws_kms_key.dnssec.arn
  name                       = "dnssec-ksk"
}

resource "aws_route53_hosted_zone_dnssec" "dnssec" {
  hosted_zone_id = aws_route53_zone.main.zone_id
}
```

## Preços

| Serviço | Custo |
|---|---|
| **Zona hospedada** | $0.50/mês por zona |
| **Queries (milhão)** | $0.40 |
| **Health check** | $0.75/mês |
| **Latency/Geolocation** | $0.70/milhão queries |
| **Domain registration** | $8-$50/ano (depende do TLD) |

## Boas Práticas

- **Alias records** para AWS services (grátis, sem custo de query)
- **Health checks** sempre habilitados para failover
- **TTL baixo (60s)** durante deploys, TTL normal (300-3600) em produção
- **Weighted routing** para canary deploys (5% → 50% → 100%)
- **Private hosted zones** para DNS interno (evita depender de DNS on-premises)
- **DNSSEC** para evitar cache poisoning (DNS spoofing)
- **Delegation set** reutilizável para múltiplas zonas
