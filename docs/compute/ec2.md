# Amazon EC2 (Elastic Compute Cloud)

## O que é?
O **Amazon EC2** fornece capacidade de computação redimensionável na nuvem. Você pode provisionar servidores virtuais (instâncias) em minutos, com controle total sobre o sistema operacional, hardware, rede e armazenamento.

## Famílias de Instância

| Família | Caso de Uso | Exemplos | vCPU:Memória |
|---|---|---|---|
| **General Purpose** | Aplicações web, microsserviços, ambientes dev | t3, t3a, m7i | 1:4 |
| **Compute Optimized** | Processamento batch, HPC, renderização | c7i, c6g | 1:2 |
| **Memory Optimized** | Bancos de dados, caching, análise em tempo real | r7i, x2gd | 1:8 |
| **Storage Optimized** | Data lakes, processamento de logs, armazenamento distribuído | i4i, d3 | 1:4 (NVMe) |
| **GPU** | Machine Learning, renderização 3D, jogos | p4d, g5 | GPU NVIDIA |

## Modelos de Precificação

| Modelo | Desconto | Compromisso | Ideal para |
|---|---|---|---|
| **Sob Demanda** | 0% | Nenhum | Trabalhos esporádicos, testes |
| **Reserved (1 ano)** | ~40% | 1 ano | Carga contínua previsível |
| **Reserved (3 anos)** | ~60% | 3 anos | Carga estável de longo prazo |
| **Spot** | 60-90% | Nenhum (pode terminar) | Batch, processamento flexível |
| **Savings Plans** | ~30-60% | 1-3 anos (USD/hora) | Carga geral mista |

## Exemplo Completo: Aplicação Web com Auto Scaling

```hcl
# Launch Template
resource "aws_launch_template" "web" {
  name_prefix   = "web-server-"
  image_id      = "ami-0c55b159cbfafe1f0"
  instance_type = "t3.medium"

  vpc_security_group_ids = [aws_security_group.web.id]
  key_name               = "minha-chave"

  user_data = base64encode(<<-EOF
    #!/bin/bash
    yum update -y
    yum install -y httpd
    systemctl enable httpd
    systemctl start httpd
    echo "<h1>Servidor: $(hostname)</h1>" > /var/www/html/index.html
  EOF
  )

  block_device_mappings {
    device_name = "/dev/xvda"
    ebs {
      volume_size = 30
      volume_type = "gp3"
      encrypted   = true
    }
  }

  tag_specifications {
    resource_type = "instance"
    tags = { Name = "Web-AutoScaling" }
  }
}

# Auto Scaling Group
resource "aws_autoscaling_group" "web" {
  name               = "web-asg"
  vpc_zone_identifier = var.subnet_ids
  min_size           = 2
  max_size           = 10
  desired_capacity   = 2
  health_check_type  = "ELB"
  target_group_arns  = [aws_lb_target_group.web.arn]

  launch_template {
    id      = aws_launch_template.web.id
    version = "$Latest"
  }
}

# Scaling Policy
resource "aws_autoscaling_policy" "cpu" {
  name                   = "cpu-auto-scaling"
  autoscaling_group_name = aws_autoscaling_group.web.name
  policy_type            = "TargetTrackingScaling"

  target_tracking_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ASGAverageCPUUtilization"
    }
    target_value = 70.0
  }
}
```

## Segurança

```hcl
# Security Group restrito
resource "aws_security_group" "web" {
  name        = "web-sg"
  description = "Web server security group"
  vpc_id      = aws_vpc.main.id

  ingress {
    from_port       = 80
    to_port         = 80
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
  }

  ingress {
    from_port       = 443
    to_port         = 443
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# IAM Role para EC2 acessar S3 e SSM
resource "aws_iam_role" "ec2_role" {
  name = "ec2-app-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.ec2_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "ec2" {
  name = "ec2-app-profile"
  role = aws_iam_role.ec2_role.name
}
```

## Monitoramento com CloudWatch

```hcl
# Métricas detalhadas
resource "aws_cloudwatch_metric_alarm" "high_cpu" {
  alarm_name          = "ec2-high-cpu"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "CPUUtilization"
  namespace           = "AWS/EC2"
  period              = 300
  statistic           = "Average"
  threshold           = 80
  alarm_actions       = [aws_sns_topic.alerts.arn]
  dimensions = {
    AutoScalingGroupName = aws_autoscaling_group.web.name
  }
}
```

## Instance Metadata e User Data

```hcl
# Metadata Options (IMDSv2)
resource "aws_instance" "app" {
  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
    http_endpoint               = "enabled"
  }
}
```

## Boas Práticas

- **Sempre use IMDSv2** (`http_tokens = "required"`) para segurança
- **Prefira gp3** sobre gp2 (20% mais barato, IOPS base maior)
- **Use Spot + On-Demand** misto no ASG para otimizar custo
- **Habilite `termination protection`** em instâncias críticas
- **Use SSM Session Manager** em vez de SSH (sem expor porta 22)
- **Tags** consistentes para rastreamento de custo
- **Snapshots regulares** do EBS para backup
