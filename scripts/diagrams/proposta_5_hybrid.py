"""
Gera diagrama da Proposta 5: Híbrido (ECS + Lambda + Batch)
"""
from pathlib import Path
from diagrams import Diagram, Cluster
from diagrams.aws.network import Route53, ALB, APIGateway
from diagrams.aws.compute import ECS, Fargate, LambdaFunction, Batch
from diagrams.aws.storage import S3
from diagrams.aws.database import Aurora, Dynamodb
from diagrams.aws.integration import SQS, Eventbridge
from diagrams.aws.management import Cloudwatch, SystemsManager
from diagrams.aws.security import IAM

OUT = Path("docs/assets/diagrams")
OUT.mkdir(parents=True, exist_ok=True)

with Diagram(
    "Proposta 5: Híbrido (ECS + Lambda + Batch)",
    filename=str(OUT / "5-hybrid"),
    show=False, outformat='svg',
    direction="TB",
    graph_attr={"pad": "0.3", "dpi": "72", "size": "10,8"},
):
    dns = Route53("Route 53")
    alb = ALB("ALB HTTPS")
    gw = APIGateway("API Gateway")

    with Cluster("ECS Fargate - Frontends"):
        admin = Fargate("Frontend Admin\nReact\n2 tasks")
        public = Fargate("Frontend Public\nReact\n3 tasks")

    api = LambdaFunction("API Handler\nPython 3.12")
    workers = LambdaFunction("Workers Leves\n30 concorrências")

    with Cluster("AWS Batch - Scrapers Pesados"):
        batch = Batch("Compute Environment\nSPOT c5/r5\n0-256 vCPUs")

    aurora = Aurora("Aurora Serverless v2\n0.5 - 32 ACUs")
    s3_data = S3("S3 Data Lake")
    s3_batch_in = S3("S3 Batch Input")
    s3_batch_out = S3("S3 Batch Output")
    sqs_w = SQS("Worker Queue")
    ddb = Dynamodb("State")

    cw = Cloudwatch("CloudWatch\nDashboard")
    ssm = SystemsManager("SSM Parameter\nStore")
    iam = IAM("IAM Roles")

    dns >> alb
    alb >> admin
    alb >> public
    admin >> gw
    public >> gw
    gw >> api
    api >> aurora
    api >> ddb
    workers >> sqs_w
    workers >> aurora
    workers >> s3_data
    workers >> ddb
    batch >> s3_batch_in
    batch >> s3_batch_out
    [admin, public, workers, batch] >> cw
    [admin, public, workers, batch] >> ssm
    [admin, public, workers, batch] >> iam

print("✓ Diagrama 5-hybrid.svg gerado")
