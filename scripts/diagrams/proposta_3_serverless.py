"""
Gera diagrama da Proposta 3: Serverless
"""
from pathlib import Path
from diagrams import Diagram, Cluster
from diagrams.aws.network import Route53, CloudFront
from diagrams.aws.storage import S3
from diagrams.aws.database import Aurora, Dynamodb
from diagrams.aws.integration import SQS, SNS, Eventbridge
from diagrams.aws.compute import LambdaFunction
from diagrams.aws.network import APIGateway
from diagrams.aws.management import Cloudwatch, SystemsManager
from diagrams.aws.security import IAM
from diagrams.aws.mobile import SNS

OUT = Path("docs/assets/diagrams")
OUT.mkdir(parents=True, exist_ok=True)

with Diagram(
    "Proposta 3: Serverless Lambda + API Gateway",
    filename=str(OUT / "3-serverless"),
    show=False, outformat='svg',
    direction="TB",
    graph_attr={"pad": "0.5", "dpi": "150"},
):
    dns = Route53("Route 53")
    cf_admin = CloudFront("CloudFront\nadmin.*")
    cf_public = CloudFront("CloudFront\napp.*")
    s3_admin = S3("S3 Admin\nReact Build")
    s3_public = S3("S3 Public\nReact Build")

    gw = APIGateway("API Gateway HTTP")
    api = LambdaFunction("API Handler\n512MB / 30s")

    with Cluster("Lambda Workers"):
        workers = LambdaFunction("Workers\n50 concorrências\n1024MB / 300s")
        scrapers = LambdaFunction("Scrapers\n20 concorrências\n512MB / 180s")
        scheduler = LambdaFunction("Scheduler\nEventBridge trigger")

    eb = Eventbridge("EventBridge\nScheduler 15min")
    sqs_w = SQS("Worker Queue")
    sqs_s = SQS("Scraper Queue")
    dlq = SQS("DLQ")

    aurora = Aurora("Aurora Serverless v2\nPostgreSQL\n0.5 - 64 ACUs")
    s3_data = S3("S3 Data Lake")
    s3_scraper = S3("S3 Scraper Output")

    cw = Cloudwatch("CloudWatch\nLogs + Dashboards")
    sns = SNS("SNS Alerts")
    ssm = SystemsManager("SSM Parameter\nStore")
    iam = IAM("IAM Lambda\nExecution Role")
    ddb = Dynamodb("State\nPAY_PER_REQUEST")

    dns >> cf_admin
    dns >> cf_public
    cf_admin >> s3_admin
    cf_public >> s3_public
    s3_admin >> gw
    s3_public >> gw
    gw >> api
    api >> aurora
    api >> ddb
    eb >> scheduler
    scheduler >> sqs_w
    scheduler >> sqs_s
    sqs_w >> workers
    sqs_s >> scrapers
    workers >> dlq
    workers >> aurora
    workers >> s3_data
    workers >> ddb
    scrapers >> s3_scraper
    [workers, scrapers, api, scheduler] >> cw
    cw >> sns
    [workers, scrapers, api, scheduler] >> ssm
    [workers, scrapers, api, scheduler] >> iam

print("✓ Diagrama 3-serverless.svg gerado")
