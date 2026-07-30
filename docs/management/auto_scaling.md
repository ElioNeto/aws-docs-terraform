# AWS Auto Scaling

## O que é?
Serviço que **ajusta automaticamente** a capacidade computacional para manter performance e otimizar custos.

## Características
- **Launch Templates:** Configuração de instâncias (AMI, instance type, SG)
- **Auto Scaling Groups (ASG):** Grupo de instâncias gerenciadas
- **Scaling Policies:** Target tracking, step scaling, simple scaling
- **Scheduled scaling:** Baseado em previsão de carga
- **Predictive scaling:** ML para prever demanda futura
- **Lifecycle hooks:** Ações durante launch/terminate

## Casos de Uso
- Escala automática de servidores web
- Manutenção de instâncias saudáveis
- Substituição automática de instâncias com falha
- Redução de custos (diminuir fora do horário comercial)

## Exemplo Terraform

```hcl
resource "aws_launch_template" "app" {
  name_prefix   = "template-app-"
  image_id      = "ami-0c55b159cbfafe1f0"
  instance_type = "t3.medium"

  vpc_security_group_ids = [aws_security_group.app.id]
  key_name               = "minha-chave"
  user_data              = base64encode("#!/bin/bash\necho 'Hello World'")

  tag_specifications {
    resource_type = "instance"
    tags = {
      Name = "Auto-Scaling-App"
    }
  }
}

resource "aws_autoscaling_group" "app" {
  name               = "asg-app-producao"
  vpc_zone_identifier = var.private_subnet_ids
  target_group_arns  = [aws_lb_target_group.app.arn]
  health_check_type  = "ELB"
  health_check_grace_period = 300

  min_size         = 2
  max_size         = 10
  desired_capacity = 2

  launch_template {
    id      = aws_launch_template.app.id
    version = "$Latest"
  }

  tag {
    key                 = "Name"
    value               = "ASG-App"
    propagate_at_launch = true
  }
}

resource "aws_autoscaling_policy" "cpu" {
  name                   = "cpu-target-tracking"
  autoscaling_group_name = aws_autoscaling_group.app.name
  policy_type            = "TargetTrackingScaling"

  target_tracking_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ASGAverageCPUUtilization"
    }
    target_value = 70.0
  }
}

resource "aws_autoscaling_schedule" "night" {
  scheduled_action_name  = "scale-down-night"
  autoscaling_group_name = aws_autoscaling_group.app.name
  min_size              = 1
  max_size              = 3
  desired_capacity      = 1
  recurrence            = "0 22 * * *"
}

resource "aws_autoscaling_schedule" "morning" {
  scheduled_action_name  = "scale-up-morning"
  autoscaling_group_name = aws_autoscaling_group.app.name
  min_size              = 2
  max_size              = 10
  desired_capacity      = 2
  recurrence            = "0 6 * * *"
}
```
