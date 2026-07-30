# AWS CodeDeploy

## O que é?
Serviço de **deploy automatizado** de código para EC2, Lambda e ECS.

## Características
- **Deploy strategies:** Rolling, Blue/Green, Canary, Linear
- **Rollback:** Reversão automática em caso de falha
- **Traffic shifting:** Balanceamento gradual de tráfego
- **Health monitoring:** Validação pós-deploy
- **Integration:** GitHub, CodePipeline, Jenkins

## Casos de Uso
- Deploy automatizado em múltiplas instâncias
- Blue/Green deployment com ALB
- Deploy de funções Lambda
- Deploy de aplicações em ECS Fargate

## Exemplo Terraform

```hcl
resource "aws_codedeploy_app" "app" {
  name             = "deploy-app"
  compute_platform = "ECS"
}

resource "aws_codedeploy_deployment_group" "ecs" {
  app_name               = aws_codedeploy_app.app.name
  deployment_group_name  = "ecs-prod"
  service_role_arn       = aws_iam_role.codedeploy.arn

  deployment_config_name = "CodeDeployDefault.ECSAllAtOnce"

  ecs_service {
    cluster_name = aws_ecs_cluster.main.name
    service_name = aws_ecs_service.app.name
  }

  blue_green_deployment_config {
    deployment_ready_option {
      action_on_timeout = "STOP_DEPLOYMENT"
      wait_time_in_minutes = 5
    }

    terminate_blue_instances_on_deployment_success {
      action                           = "TERMINATE"
      termination_wait_time_in_minutes = 5
    }
  }

  auto_rollback_configuration {
    enabled = true
    events  = ["DEPLOYMENT_FAILURE"]
  }
}
```
