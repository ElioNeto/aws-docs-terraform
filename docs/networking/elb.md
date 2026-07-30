# Elastic Load Balancing (ELB)

## O que é?
Serviço que **distribui tráfego** automaticamente entre múltiplas instâncias EC2, contêineres ou IPs.

## Tipos
- **ALB (Application Load Balancer):** Layer 7 (HTTP/HTTPS), routing por host/path
- **NLB (Network Load Balancer):** Layer 4 (TCP/UDP), latência ultrabaixa, IP estático
- **GLB (Gateway Load Balancer):** Layer 3, para appliances de rede (firewalls, IDS/IPS)

## Características
- **Auto Scaling integration:** Funciona automaticamente com ASG
- **Health checks:** Monitora instâncias saudáveis
- **SSL Termination:** HTTPS com ACM
- **Sticky sessions:** Mantém sessão no mesmo target
- **Access logs:** Logs de requisições no S3
- **Deletion protection:** Evita exclusão acidental

## Casos de Uso
- ALB: Aplicações web, microservices, APIs REST
- NLB: Aplicações de alta performance, VoIP, gaming
- GLB: Firewalls, IDS/IPS, appliances de segurança

## Exemplo Terraform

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

  access_logs {
    bucket  = aws_s3_bucket.logs.id
    enabled = true
  }

  tags = {
    Name = "ALB-Aplicacao"
  }
}

resource "aws_lb_target_group" "app" {
  name     = "tg-aplicacao"
  port     = 80
  protocol = "HTTP"
  vpc_id   = aws_vpc.main.id
  target_type = "instance"

  health_check {
    enabled             = true
    healthy_threshold   = 2
    unhealthy_threshold = 2
    timeout             = 5
    interval            = 30
    path                = "/health"
  }

  tags = {
    Name = "TG-Aplicacao"
  }
}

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

resource "aws_lb_listener_rule" "api" {
  listener_arn = aws_lb_listener.https.arn
  priority     = 100

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.api.arn
  }

  condition {
    host_header {
      values = ["api.minhaempresa.com.br"]
    }
  }
}
```
