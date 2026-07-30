# Amazon Route 53

## O que é?

Route 53 é o serviço de DNS gerenciado da AWS. Nome vem da porta 53 (DNS). Ele resolve nomes de domínio para IPs, roteia tráfego com base em localização/latência/saúde, monitora endpoints e registra domínios.

## Funcionalidades

| Funcionalidade | Descrição | Custo |
|---|---|---|
| **DNS resolution** | Resolve nomes para IPs | $0.50/zona/mês + $0.40/milhão queries |
| **Health checks** | Monitora endpoints HTTP/HTTPS/TCP | $0.75/check/mês |
| **Routing policies** | Weighted, latency, failover, geo | $0.70/milhão queries (avançado) |
| **Domain registration** | Compra e gerencia domínios | $8-50/ano (depende do TLD) |
| **DNSSEC** | Assinatura digital de zonas | Grátis |
| **Route 53 Resolver** | DNS híbrido on-premises ↔ AWS | $0.125/milhão queries |

## Tipos de Registro

| Tipo | O que faz | Exemplo |
|---|---|---|
| **A** | Nome → IPv4 | app.minhaempresa.com → 54.xxx |
| **AAAA** | Nome → IPv6 | app.minhaempresa.com → 2600:xxx |
| **CNAME** | Nome → outro nome | www.minhaempresa.com → minhaempresa.com |
| **ALIAS** | Nome → AWS service (grátis) | app.minhaempresa.com → ALB DNS |
| **MX** | Roteamento de email | @ → mail.server.com |
| **TXT** | Texto (verificação, SPF, DKIM) | @ → "v=spf1 include:_spf.google.com ~all" |
| **NS** | Servidores DNS autoritativos | @ → ns-xxx.awsdns-xx.net |

### A vs ALIAS

**A:** retorna IP. Custa uma query de DNS.

**ALIAS:** retorna IP do serviço AWS (ALB, CloudFront, S3). **Grátis** — não conta na cobrança de queries.

```hcl
# ALIAS para ALB (recomendado - grátis)
resource "aws_route53_record" "api" {
  zone_id = aws_route53_zone.main.zone_id
  name    = "api.minhaempresa.com"
  type    = "A"

  alias {
    name                   = aws_lb.app.dns_name
    zone_id                = aws_lb.app.zone_id
    evaluate_target_health = true
  }
}

# CNAME (custa query, não funciona para zona raiz)
resource "aws_route53_record" "www" {
  zone_id = aws_route53_zone.main.zone_id
  name    = "www.minhaempresa.com"
  type    = "CNAME"
  ttl     = 60
  records = ["minhaempresa.com"]
}
```

## Routing Policies

### Simple

Um registro, um destino. Sem health check, sem failover.

```hcl
resource "aws_route53_record" "www" {
  zone_id = aws_route53_zone.main.zone_id
  name    = "www.minhaempresa.com"
  type    = "A"
  ttl     = 300
  records = ["203.0.113.10"]
}
```

### Weighted (Teste A/B, Canary)

```hcl
# 90% do tráfego para a versão estável
resource "aws_route53_record" "stable" {
  zone_id = aws_route53_zone.main.zone_id
  name    = "app.minhaempresa.com"
  type    = "A"
  set_identifier = "stable"
  weighted_routing_policy { weight = 90 }
  alias {
    name    = aws_lb.stable.dns_name
    zone_id = aws_lb.stable.zone_id
    evaluate_target_health = true
  }
}

# 10% para canary
resource "aws_route53_record" "canary" {
  zone_id = aws_route53_zone.main.zone_id
  name    = "app.minhaempresa.com"
  type    = "A"
  set_identifier = "canary"
  weighted_routing_policy { weight = 10 }
  alias {
    name    = aws_lb.canary.dns_name
    zone_id = aws_lb.canary.zone_id
    evaluate_target_health = true
  }
}
```

### Latency (Menor latência)

```hcl
resource "aws_route53_record" "latency_us" {
  zone_id = aws_route53_zone.main.zone_id
  name    = "app.minhaempresa.com"
  type    = "A"
  set_identifier = "us-east-1"
  latency_routing_policy { region = "us-east-1" }
  alias {
    name    = aws_lb.us_east.dns_name
    zone_id = aws_lb.us_east.zone_id
    evaluate_target_health = true
  }
}
```

### Failover (Primário + DR)

```hcl
# Primário
resource "aws_route53_health_check" "primary" {
  fqdn              = "api.minhaempresa.com"
  port              = 443
  type              = "HTTPS"
  resource_path     = "/health"
  failure_threshold = 3
  request_interval  = 30
}

resource "aws_route53_record" "primary" {
  zone_id = aws_route53_zone.main.zone_id
  name    = "api.minhaempresa.com"
  type    = "A"
  set_identifier = "primary"
  failover_routing_policy { type = "PRIMARY" }
  health_check_id = aws_route53_health_check.primary.id
  alias {
    name    = aws_lb.primary.dns_name
    zone_id = aws_lb.primary.zone_id
    evaluate_target_health = true
  }
}

# DR (us-west-2)
resource "aws_route53_record" "secondary" {
  zone_id = aws_route53_zone.main.zone_id
  name    = "api.minhaempresa.com"
  type    = "A"
  set_identifier = "secondary"
  failover_routing_policy { type = "SECONDARY" }
  alias {
    name    = aws_lb.dr.dns_name
    zone_id = aws_lb.dr.zone_id
    evaluate_target_health = true
  }
}
```

### Geolocation (Conteúdo Regional)

```hcl
resource "aws_route53_record" "us" {
  zone_id = aws_route53_zone.main.zone_id
  name    = "portal.minhaempresa.com"
  type    = "A"
  set_identifier = "US"
  geo_location_routing_policy {
    continent = "NA"
    country   = "US"
  }
  alias {
    name    = aws_lb.us.dns_name
    zone_id = aws_lb.us.zone_id
    evaluate_target_health = true
  }
}

resource "aws_route53_record" "br" {
  zone_id = aws_route53_zone.main.zone_id
  name    = "portal.minhaempresa.com"
  type    = "A"
  set_identifier = "BR"
  geo_location_routing_policy {
    country = "BR"
  }
  alias {
    name    = aws_lb.sa.dns_name
    zone_id = aws_lb.sa.zone_id
    evaluate_target_health = true
  }
}
```

## Private Hosted Zones (DNS Interno)

```hcl
resource "aws_route53_zone" "internal" {
  name = "internal.minhaempresa.com"

  vpc {
    vpc_id = aws_vpc.main.id
  }

  tags = { Name = "Zona-Interna" }
}

resource "aws_route53_record" "db" {
  zone_id = aws_route53_zone.internal.zone_id
  name    = "db.internal.minhaempresa.com"
  type    = "CNAME"
  ttl     = 60
  records = [aws_rds_cluster.aurora.endpoint]
}
```

**Uso:** Aplicações acessam `db.internal.minhaempresa.com` em vez do endpoint real do RDS. Se o banco mudar, só atualiza o registro DNS.

## DNSSEC

```hcl
resource "aws_kms_key" "dnssec" {
  description             = "KMS key for Route 53 DNSSEC"
  customer_master_key_spec = "ECC_NIST_P256"
  key_usage               = "SIGN_VERIFY"
}

resource "aws_route53_key_signing_key" "ksk" {
  hosted_zone_id             = aws_route53_zone.main.zone_id
  key_management_service_arn = aws_kms_key.dnssec.arn
  name                       = "dnssec-ksk"
}

resource "aws_route53_hosted_zone_dnssec" "dnssec" {
  hosted_zone_id = aws_route53_zone.main.zone_id
}
```

**DNSSEC** protege contra DNS spoofing — o resolvedor valida a assinatura digital da resposta DNS.

## Health Checks

```hcl
# HTTP (recomendado)
resource "aws_route53_health_check" "api" {
  fqdn              = "api.minhaempresa.com"
  port              = 443
  type              = "HTTPS"
  resource_path     = "/health"
  failure_threshold = 3
  request_interval  = 30

  tags = { Name = "HC-API" }
}

# TCP (apenas conectividade)
resource "aws_route53_health_check" "tcp" {
  fqdn              = "db.internal.minhaempresa.com"
  port              = 5432
  type              = "TCP"
  failure_threshold = 3

  tags = { Name = "HC-DB" }
}

# Calculated (combina múltiplos checks)
resource "aws_route53_health_check" "calculated" {
  type                   = "CALCULATED"
  child_health_threshold = 2
  child_health_checks = [
    aws_route53_health_check.api.id,
    aws_route53_health_check.tcp.id,
  ]
}
```

## Custos

| Item | Preço |
|---|---|
| Zona hospedada | $0.50/mês |
| 1M queries (standard) | $0.40 |
| 1M queries (latency/geo) | $0.70 |
| Health check (HTTP) | $0.75/mês |
| Health check (calculated) | $1.50/mês |
| DNSSEC | Grátis |
| Domain registration (.com) | $9-12/ano |

## Boas Práticas

1. **ALIAS records** para serviços AWS (grátis, evita custo de query)
2. **TTL baixo (60s)** durante deploys, TTL alto (300-3600) em produção
3. **Weighted routing** para canary deploys graduais
4. **Failover routing** com health checks para DR
5. **Health checks** em todos os endpoints críticos
6. **Private hosted zones** para DNS interno da VPC
7. **DNSSEC** para proteção contra cache poisoning
8. **Tagging** em todos os registros e health checks
