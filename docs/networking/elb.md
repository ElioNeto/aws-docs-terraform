# Elastic Load Balancing (ELB)

## O que é?

ELB distribui tráfego automaticamente entre instâncias EC2, contêineres ou IPs em múltiplas AZs. Três tipos: ALB (HTTP/HTTPS), NLB (TCP/UDP), GLB (appliances de rede).

## Quando usar cada tipo

| Critério | ALB | NLB | GLB |
|---|---|---|---|
| **Protocolo** | HTTP, HTTPS, gRPC | TCP, UDP, TLS | IP (Layer 3) |
| **Latência** | ~5ms | **< 1ms** | < 1ms |
| **IP fixo (Elastic IP)** | Não | **Sim** | **Sim** |
| **Path-based routing** | **Sim** | Não | Não |
| **Host-based routing** | **Sim** | Não | Não |
| **Sticky sessions** | **Sim** | Sim (origem) | Não |
| **WebSockets** | **Sim** | Sim | Não |
| **TLS termination** | **Sim** | Sim (pass-through) | Não |
| **Preserve client IP** | Sim (via X-Forwarded-For) | **Sim (nativamente)** | Sim |
| **Custo** | $0.0225/hora + LCU | $0.0225/hora + LCU | $0.0225/hora + LCU |
| **Ideal para** | Aplicações web, APIs, microservices | Performance, VoIP, jogos, IP fixo | Firewalls, IDS/IPS |

## ALB (Application Load Balancer)

### Configuração Completa

```hcl
resource "aws_lb" "app" {
  name                       = "alb-aplicacao"
  internal                   = false
  load_balancer_type         = "application"
  security_groups            = [aws_security_group.alb.id]
  subnets                    = var.public_subnet_ids

  enable_deletion_protection = true
  enable_http2               = true
  idle_timeout               = 60
  drop_invalid_header_fields = true

  # Preserve host header
  preserve_host_header = true

  # Desabilitar HTTP/1.0
  enable_zonal_shift = false

  access_logs {
    bucket  = aws_s3_bucket.logs.id
    prefix  = "alb"
    enabled = true
  }

  tags = { Name = "ALB-App" }
}
```

### Target Groups

```hcl
# Target group para containers (IP)
resource "aws_lb_target_group" "app" {
  name        = "tg-app"
  port        = 80
  protocol    = "HTTP"
  protocol_version = "HTTP1"  # ou "HTTP2", "GRPC"
  vpc_id      = aws_vpc.main.id
  target_type = "ip"  # "ip" (Fargate), "instance" (EC2), "lambda"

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
    type            = "lb_cookie"
    cookie_duration = 86400   # 24 horas
    enabled         = true
  }

  tags = { Name = "TG-App" }
}

# Target group para Lambda
resource "aws_lb_target_group" "lambda" {
  name        = "tg-lambda"
  target_type = "lambda"
}

resource "aws_lambda_permission" "alb" {
  statement_id  = "AllowALBInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.api.function_name
  principal     = "elasticloadbalancing.amazonaws.com"
  source_arn    = aws_lb_target_group.lambda.arn
}

resource "aws_lb_target_group_attachment" "lambda" {
  target_group_arn = aws_lb_target_group.lambda.arn
  target_id        = aws_lambda_function.api.arn
}
```

### Listeners

```hcl
# HTTP → HTTPS redirect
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

# HTTPS
resource "aws_lb_listener" "https" {
  load_balancer_arn = aws_lb.app.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = aws_acm_certificate.site.arn

  default_action {
    type = "fixed-response"
    fixed_response {
      content_type = "text/plain"
      message_body = "404 Not Found"
      status_code  = "404"
    }
  }
}
```

### Path-Based Routing

```hcl
# /api/* → target group da API
resource "aws_lb_listener_rule" "api" {
  listener_arn = aws_lb_listener.https.arn
  priority     = 10

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.api.arn
  }

  condition {
    path_pattern {
      values = ["/api/*", "/v1/*"]
    }
  }
}

# /admin/* → target group do admin
resource "aws_lb_listener_rule" "admin" {
  listener_arn = aws_lb_listener.https.arn
  priority     = 20

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.admin.arn
  }

  condition {
    path_pattern {
      values = ["/admin/*"]
    }
  }
}

# host-based: admin.* → target group admin
resource "aws_lb_listener_rule" "host_admin" {
  listener_arn = aws_lb_listener.https.arn
  priority     = 30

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

## NLB (Network Load Balancer)

Para aplicações que precisam de latência ultrabaixa e IP estático:

```hcl
resource "aws_lb" "nlb" {
  name               = "nlb-voip"
  internal           = true
  load_balancer_type = "network"

  subnets = var.private_subnet_ids

  enable_deletion_protection = true
  enable_cross_zone_load_balancing = true
}

# IP fixo (Elastic IP)
resource "aws_eip" "nlb" {
  domain = "vpc"
}

resource "aws_eip" "nlb_az2" {
  domain = "vpc"
}

resource "aws_lb" "nlb" {
  subnet_mapping {
    subnet_id     = var.private_subnet_ids[0]
    allocation_id = aws_eip.nlb.id
  }

  subnet_mapping {
    subnet_id     = var.private_subnet_ids[1]
    allocation_id = aws_eip.nlb_az2.id
  }
}

# Target group TCP
resource "aws_lb_target_group" "nlb" {
  name        = "tg-nlb"
  port        = 5060
  protocol    = "TCP_UDP"
  vpc_id      = aws_vpc.main.id
  target_type = "ip"

  health_check {
    port     = 5060
    protocol = "TCP"
  }
}
```

## GLB (Gateway Load Balancer)

Para appliances de rede (firewalls, IDS/IPS):

```hcl
resource "aws_lb" "glb" {
  name               = "glb-firewall"
  internal           = true
  load_balancer_type = "gateway"
  subnets            = var.private_subnet_ids
}
```

## Monitoramento

```hcl
# Métricas importantes
resource "aws_cloudwatch_metric_alarm" "alb_5xx" {
  alarm_name          = "alb-5xx-count"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "HTTPCode_ELB_5XX_Count"
  namespace           = "AWS/ApplicationELB"
  period              = 60
  statistic           = "Sum"
  threshold           = 10

  dimensions = {
    LoadBalancer = aws_lb.app.arn_suffix
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
}

resource "aws_cloudwatch_metric_alarm" "alb_targets_healthy" {
  alarm_name          = "alb-targets-healthy"
  comparison_operator = "LessThanThreshold"
  evaluation_periods  = 1
  metric_name         = "HealthyHostCount"
  namespace           = "AWS/ApplicationELB"
  period              = 60
  statistic           = "Average"
  threshold           = 2

  dimensions = {
    TargetGroup  = aws_lb_target_group.app.arn_suffix
    LoadBalancer = aws_lb.app.arn_suffix
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
}
```

## Access Logs

```hcl
resource "aws_s3_bucket" "logs" {
  bucket = "alb-logs-${data.aws_caller_identity.current.account_id}"
}

resource "aws_s3_bucket_lifecycle_configuration" "logs" {
  bucket = aws_s3_bucket.logs.id
  rule {
    id     = "expire-90-days"
    status = "Enabled"
    expiration { days = 90 }
  }
}

resource "aws_lb" "app" {
  access_logs {
    bucket  = aws_s3_bucket.logs.id
    prefix  = "alb"
    enabled = true
  }
}
```

Os logs são salvos em formato JSON com campos como:
- `type`: HTTP/HTTPS/WS
- `time`: timestamp
- `elb`: load balancer ID
- `client_ip`: IP do cliente
- `target_ip`: IP do destino
- `request_processing_time`: tempo no ALB
- `target_processing_time`: tempo no target
- `response_status`: código HTTP

## Boas Práticas

1. **Deletion protection** sempre ativado
2. **Access logs** habilitados (S3 + lifecycle para expirar)
3. **Idle timeout** de 60s (padrão) — ajuste para 300s se tiver uploads lentos
4. **Desabilitar HTTP/1.0** (`drop_invalid_header_fields = true`)
5. **Health checks** com path real de health da aplicação
6. **Sticky sessions** apenas se a aplicação não for stateless
7. **Cross-zone load balancing** habilitado (distribui tráfego entre todas as AZs)
8. **WAF** integrado no ALB para proteção L7
9. **Shield** para proteção DDoS
10. **ALB para web** (HTTP/HTTPS), NLB para performance (TCP/UDP)
