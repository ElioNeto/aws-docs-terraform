# Elastic Load Balancing (ELB)

## O que é?
Serviço que **distribui tráfego** automaticamente entre instâncias EC2, contêineres ou IPs em múltiplas AZs.

## Tipos de Load Balancer

| Tipo | Layer | Latência | Endereço fixo | Protocolos | Ideal para |
|---|---|---|---|---|---|
| **ALB** | 7 (HTTP/HTTPS) | ~5ms | Não | HTTP, HTTPS, gRPC | Aplicações web, microservices |
| **NLB** | 4 (TCP/UDP) | <1ms | Sim (Elastic IP) | TCP, UDP, TLS | Performance máxima, jogos, VoIP |
| **GLB** | 3 | <1ms | Sim | IP | Appliances de rede (firewalls) |

## ALB Completo

```hcl
resource "aws_lb" "app" {
  name               = "alb-aplicacao"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]
  subnets            = var.public_subnet_ids

  enable_deletion_protection = true
  enable_http2               = true
  idle_timeout               = 60
  drop_invalid_header_fields = true

  access_logs {
    bucket  = aws_s3_bucket.logs.id
    prefix  = "alb"
    enabled = true
  }

  tags = { Name = "ALB-App" }
}

# Target Group
resource "aws_lb_target_group" "app" {
  name     = "tg-app"
  port     = 80
  protocol = "HTTP"
  vpc_id   = aws_vpc.main.id
  target_type = "ip"  # Fargate

  health_check {
    enabled             = true
    healthy_threshold   = 2
    unhealthy_threshold = 3
    timeout             = 5
    interval            = 30
    path                = "/health"
    port                = "traffic-port"
    matcher             = "200"
  }

  stickiness {
    type = "lb_cookie"
    cookie_duration = 86400
  }

  tags = { Name = "TG-App" }
}

# Listener HTTPS
resource "aws_lb_listener" "https" {
  load_balancer_arn = aws_lb.app.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = aws_acm_certificate.site.arn

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app.arn
  }
}

# Listener HTTP → HTTPS redirect
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.app.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type = "redirect"
    redirect {
      port        = "443"
      protocol    = "HTTPS"
      status_code = "HTTP_301"
    }
  }
}

# Path-based routing
resource "aws_lb_listener_rule" "api" {
  listener_arn = aws_lb_listener.https.arn
  priority     = 10

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.api.arn
  }

  condition {
    path_pattern {
      values = ["/api/*"]
    }
  }
}

# Host-based routing
resource "aws_lb_listener_rule" "admin" {
  listener_arn = aws_lb_listener.https.arn
  priority     = 20

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.admin.arn
  }

  condition {
    host_header {
      values = ["admin.minhaempresa.com"]
    }
  }
}
```

## NLB (UDP/TCP)

```hcl
resource "aws_lb" "nlb" {
  name               = "nlb-voip"
  internal           = true
  load_balancer_type = "network"
  subnets            = var.private_subnet_ids

  enable_deletion_protection = true
}

resource "aws_eip" "nlb" {
  domain = "vpc"
}

resource "aws_lb_target_group" "nlb" {
  name     = "tg-nlb"
  port     = 5060
  protocol = "UDP"
  vpc_id   = aws_vpc.main.id
  target_type = "ip"

  health_check {
    port     = 5060
    protocol = "TCP"
  }
}

resource "aws_lb_listener" "nlb" {
  load_balancer_arn = aws_lb.nlb.arn
  port              = 5060
  protocol          = "UDP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.nlb.arn
  }
}
```

## Preços

| Tipo | Por hora | LCU por hora |
|---|---|---|
| **ALB** | $0.0225 | $0.008 |
| **NLB** | $0.0225 | $0.006 |
| **GLB** | $0.0225 | $0.0035 |

LCU = Load Balancer Capacity Unit (calculado por novos fluxos/segundo, bytes ativos, conexões)

## Boas Práticas

- **ALB para HTTP/HTTPS** (routing por path/host, mais flexível)
- **NLB para TCP/UDP** (menor latência, IP fixo)
- **Deletion protection** sempre ativada
- **Access logs** para debugging e auditoria
- **Idle timeout** de 60s (padrão) — ajuste se necessário
- **Health checks** com path real de health da aplicação
- **Sticky sessions** apenas se a aplicação não for stateless
- **Cross-zone load balancing** habilitado (distribui entre AZs)
