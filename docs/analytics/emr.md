# Amazon EMR (Elastic MapReduce)

## O que é?
Plataforma gerenciada para processamento de **big data** usando frameworks como Spark, Hadoop, Hive, Presto.

## Características
- **Frameworks:** Apache Spark, Hadoop, Hive, HBase, Flink, Presto
- **Modos:** Cluster, Serverless (EMR Serverless)
- **Auto Scaling:** Baseado em carga de trabalho
- **Integração S3:** Leitura direta, sem HDFS
- **Spot instances:** Redução de custos de até 80%

## Casos de Uso
- Processamento ETL em larga escala
- Análise de logs e dados de sensores
- Machine Learning com Spark MLlib
- Transformações de dados com Hive/Presto
- Processamento de dados genômicos

## Exemplo Terraform

```hcl
resource "aws_emr_cluster" "spark" {
  name          = "cluster-spark-etl"
  release_label = "emr-6.12.0"

  applications = ["Spark", "Hive", "Hadoop"]

  ec2_attributes {
    subnet_id                         = var.private_subnet_ids[0]
    emr_managed_master_security_group = aws_security_group.emr_master.id
    emr_managed_slave_security_group  = aws_security_group.emr_slave.id
    instance_profile                  = aws_iam_instance_profile.emr.arn
  }

  master_instance_group {
    instance_type = "r5.xlarge"
  }

  core_instance_group {
    instance_type  = "r5.xlarge"
    instance_count = 3

    bid_price = "0.30"
  }

  service_role = aws_iam_role.emr_service.arn
  autoscaling_role = aws_iam_role.emr_autoscaling.arn

  tags = {
    Name = "EMR-Spark-ETL"
  }
}
```
