# Amazon SageMaker

## O que é?
Plataforma **fully managed de Machine Learning** para construir, treinar e implantar modelos em escala.

## Características
- **Studio:** IDE visual para ML
- **Autopilot:** AutoML para criação automática de modelos
- **Training:** Treinamento distribuído com instâncias GPU
- **Hyperparameter tuning:** Otimização automática de parâmetros
- **Model Registry:** Versionamento e governança de modelos
- **Inference:** Tempo real, batch e serverless
- **Pipelines:** Orquestração de workflows de ML

## Casos de Uso
- Modelos de classificação e regressão
- Processamento de linguagem natural (NLP)
- Visão computacional (classificação de imagens)
- Detecção de fraude e anomalias
- Sistemas de recomendação

## Exemplo Terraform

```hcl
resource "aws_sagemaker_notebook_instance" "ds" {
  name          = "notebook-data-science"
  role_arn      = aws_iam_role.sagemaker.arn
  instance_type = "ml.t3.medium"

  tags = {
    Name = "Notebook-DS"
  }
}

resource "aws_sagemaker_model" "model" {
  name               = "modelo-classificacao"
  execution_role_arn = aws_iam_role.sagemaker.arn
  primary_container {
    image = "763104351884.dkr.ecr.us-east-1.amazonaws.com/tensorflow-inference:2.11-cpu"
    model_data_url = "s3://meu-bucket-modelos/model.tar.gz"
  }
}

resource "aws_sagemaker_endpoint_configuration" "config" {
  name = "endpoint-config"

  production_variants {
    variant_name           = "main"
    model_name             = aws_sagemaker_model.model.name
    initial_instance_count = 1
    instance_type          = "ml.m5.large"
  }
}

resource "aws_sagemaker_endpoint" "endpoint" {
  name                 = "endpoint-modelo"
  endpoint_config_name = aws_sagemaker_endpoint_configuration.config.name
}
```
