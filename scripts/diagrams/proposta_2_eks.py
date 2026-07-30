"""
Gera diagrama da Proposta 2: EKS Kubernetes
"""
from pathlib import Path
from diagrams import Diagram, Cluster, Edge
from diagrams.aws.network import Route53
from diagrams.aws.compute import EKS, AutoScaling
from diagrams.aws.storage import S3, EBS
from diagrams.aws.database import Aurora, Dynamodb
from diagrams.aws.integration import SQS
from diagrams.aws.management import SystemsManager
from diagrams.aws.security import IAM
from diagrams.aws.analytics import Grafana
from diagrams.onprem.monitoring import Prometheus
from diagrams.aws.compute import LambdaFunction

OUT = Path("docs/assets/diagrams")
OUT.mkdir(parents=True, exist_ok=True)

with Diagram(
    "Proposta 2: EKS Kubernetes",
    filename=str(OUT / "2-eks"),
    show=False, outformat='svg',
    direction="TB",
    graph_attr={"pad": "0.5", "dpi": "150"},
):
    dns = Route53("Route 53")

    with Cluster("EKS Cluster v1.30"):
        with Cluster("Node Groups"):
            general = AutoScaling("General\n3 nodes\nt3.large\non-demand")
            spot = AutoScaling("Spot Batch\n2-20 nodes\nc5.large\n60-70% off")

        with Cluster("Namespaces"):
            frontend_admin = LambdaFunction("frontend/admin")
            frontend_public = LambdaFunction("frontend/public")
            workers_ns = LambdaFunction("workers/")
            scrapers_ns = LambdaFunction("scrapers/")

        with Cluster("Add-ons"):
            prom = Prometheus("Prometheus + Grafana")
            ebs = EBS("EBS CSI Driver")

    with Cluster("Data Layer"):
        aurora = Aurora("Aurora PostgreSQL\n1 writer + 2 readers")
        s3_data = S3("S3 Data Lake")
        s3_scraper = S3("S3 Scraper Output")
        sqs_w = SQS("Worker Queue")
        ddb = Dynamodb("State")

    ssm = SystemsManager("SSM Parameter Store")
    iam = IAM("IAM IRSA")

    dns >> frontend_admin
    dns >> frontend_public
    workers_ns >> sqs_w
    workers_ns >> s3_data
    workers_ns >> aurora
    workers_ns >> ddb
    scrapers_ns >> s3_scraper
    ebs >> aurora
    workers_ns >> iam
    workers_ns >> ssm

print("✓ Diagrama 2-eks.svg gerado")
