"""
Gera diagramas de arquitetura AWS usando a biblioteca 'diagrams'.
Requer: pip install diagrams
Executar: python3 scripts/diagrams/proposta_1_fargate.py
Saída: docs/assets/diagrams/1-fargate.svg
"""
from pathlib import Path
from diagrams import Diagram, Cluster
from diagrams.aws.network import Route53, ALB
from diagrams.aws.compute import Fargate, LambdaFunction
from diagrams.aws.storage import S3
from diagrams.aws.database import RDS, Dynamodb
from diagrams.aws.integration import SQS, SNS
from diagrams.aws.management import Cloudwatch, SystemsManager
from diagrams.aws.security import IAM, KMS
from diagrams.aws.storage import StorageGateway

OUT = Path("docs/assets/diagrams")
OUT.mkdir(parents=True, exist_ok=True)

with Diagram(
    "Proposta 1: ECS Fargate",
    filename=str(OUT / "1-fargate"),
    show=False, outformat='svg',
    direction="TB",
    graph_attr={"pad": "0.5", "dpi": "150"},
):
    dns = Route53("Route 53")
    alb = ALB("ALB HTTPS")
    admin = Fargate("Frontend Admin\n2 tasks")
    public = Fargate("Frontend Public\n3 tasks")
    workers = [Fargate(f"Worker") for _ in range(3)]
    scrapers = [Fargate(f"Scraper") for _ in range(2)]
    sqs_w = SQS("Worker Queue")
    sqs_s = SQS("Scraper Queue")
    dlq = SQS("DLQ")
    ddb = Dynamodb("Worker State")
    rds = RDS("RDS PostgreSQL\nMulti-AZ\n200GB gp3")
    s3_data = S3("Data Lake")
    s3_scraper = S3("Scraper Output")
    s3_logs = S3("Logs")
    cw = Cloudwatch("CloudWatch")
    sns = SNS("SNS Alerts")
    dd = LambdaFunction("Datadog Forwarder")
    ssm = SystemsManager("SSM Parameter Store")
    iam = IAM("IAM Roles")

    dns >> alb
    alb >> admin
    alb >> public
    admin >> workers
    public >> workers
    workers >> sqs_w
    scrapers >> sqs_s
    sqs_w >> dlq
    workers >> ddb
    workers >> rds
    workers >> s3_data
    scrapers >> s3_scraper
    alb >> s3_logs
    workers >> cw
    scrapers >> cw
    cw >> sns
    workers >> dd
    workers >> ssm
    workers >> iam

print(f"✓ 1-fargate.svg gerado em {OUT}")
