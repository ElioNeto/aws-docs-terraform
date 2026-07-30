# AWS CodePipeline

## O que é?
Serviço **fully managed de CI/CD** que automatiza pipelines de release.

## Características
- **Stages:** Source, Build, Test, Deploy, Approval
- **Actions:** CodeCommit, S3, ECR, GitHub, Jenkins
- **Manual approval:** Gates de aprovação entre stages
- **Parallel actions:** Múltiplas ações simultâneas
- **Cross-account:** Pipelines entre contas AWS

## Casos de Uso
- Pipeline completo de CI/CD
- Deploy multi-ambiente (dev -> staging -> prod)
- Deploy multi-região
- Automação de release com aprovação

## Exemplo Terraform

```hcl
resource "aws_codepipeline" "pipeline" {
  name     = "pipeline-app"
  role_arn = aws_iam_role.codepipeline.arn

  artifact_store {
    location = aws_s3_bucket.artifacts.bucket
    type     = "S3"
  }

  stage {
    name = "Source"

    action {
      name             = "Source"
      category         = "Source"
      owner            = "AWS"
      provider         = "CodeCommit"
      version          = "1"
      output_artifacts = ["source_output"]

      configuration = {
        RepositoryName = aws_codecommit_repository.app.repository_name
        BranchName     = "main"
      }
    }
  }

  stage {
    name = "Build"

    action {
      name             = "Build"
      category         = "Build"
      owner            = "AWS"
      provider         = "CodeBuild"
      version          = "1"
      input_artifacts  = ["source_output"]
      output_artifacts = ["build_output"]

      configuration = {
        ProjectName = aws_codebuild_project.app.name
      }
    }
  }

  stage {
    name = "Deploy"

    action {
      name            = "Deploy"
      category        = "Deploy"
      owner           = "AWS"
      provider        = "ECS"
      version         = "1"
      input_artifacts = ["build_output"]

      configuration = {
        ClusterName = aws_ecs_cluster.main.name
        ServiceName = aws_ecs_service.app.name
      }
    }
  }

  stage {
    name = "Approval"

    action {
      name     = "Approval"
      category = "Approval"
      owner    = "AWS"
      provider = "Manual"
      version  = "1"

      configuration = {
        CustomData = "Aprovar deploy em producao?"
      }
    }
  }
}
```
