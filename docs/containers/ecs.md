# Amazon ECS (Elastic Container Service)

## O que é?
Serviço de **orquestração de contêineres** altamente escalável e performático.

## Características
- **Launch types:** Fargate (serverless) e EC2 (controle)
- **Task definitions:** Definição de CPU, memória, imagem, portas
- **Services:** Manutenção de tasks desejadas
- **Auto Scaling:** Escala baseada em CPU/memória ou custom metrics
- **Service Connect:** Comunicação entre services
- **Integration:** ALB, NLB, VPC, CloudWatch, ECR

## Casos de Uso
- Microservices em contêineres
- Aplicações web em escala
- Batch processing com contêineres
- Migração de Docker Compose para produção

## Exemplo Terraform

```hcl
resource "aws_ecs_cluster" "main" {
  name = "cluster-producao"
  setting {
    name  = "containerInsights"
    value = "enabled"
  }
  tags = {
    Name = "ECS-Cluster-Prod"
  }
}

resource "aws_ecs_task_definition" "app" {
  family                   = "app-task"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = "512"
  memory                   = "1024"
  execution_role_arn       = aws_iam_role.ecs_execution.arn
  task_role_arn            = aws_iam_role.ecs_task.arn

  container_definitions = jsonencode([
    {
      name      = "app"
      image     = "${aws_ecr_repository.app.repository_url}:latest"
      essential = true
      portMappings = [
        {
          containerPort = 3000
          protocol      = "tcp"
        }
      ]
      environment = [
        {
          name  = "DB_HOST"
          value = aws_rds_cluster.aurora.endpoint
        }
      ]
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.ecs.name
          "awslogs-region"        = "us-east-1"
          "awslogs-stream-prefix" = "app"
        }
      }
    }
  ])
}

resource "aws_ecs_service" "app" {
  name            = "app-service"
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.app.arn
  desired_count   = 2
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = var.private_subnet_ids
    security_groups  = [aws_security_group.ecs.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.app.arn
    container_name   = "app"
    container_port   = 3000
  }

  deployment_controller {
    type = "CODE_DEPLOY"
  }

  force_new_deployment = true

  tags = {
    Name = "ECS-Service-App"
  }
}

resource "aws_appautoscaling_target" "ecs" {
  max_capacity       = 10
  min_capacity       = 2
  resource_id        = "service/${aws_ecs_cluster.main.name}/${aws_ecs_service.app.name}"
  scalable_dimension = "ecs:service:DesiredCount"
  service_namespace  = "ecs"
}

resource "aws_appautoscaling_policy" "cpu" {
  name               = "cpu-auto-scaling"
  policy_type        = "TargetTrackingScaling"
  resource_id        = aws_appautoscaling_target.ecs.resource_id
  scalable_dimension = aws_appautoscaling_target.ecs.scalable_dimension
  service_namespace  = aws_appautoscaling_target.ecs.service_namespace

  target_tracking_scaling_policy_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ECSServiceAverageCPUUtilization"
    }
    target_value = 70
  }
}
```
