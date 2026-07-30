"""
Gera diagrama da Proposta 4: EC2 + ASG
"""
from pathlib import Path
from diagrams import Diagram, Cluster
from diagrams.aws.network import Route53, ALB
from diagrams.aws.compute import EC2, AutoScaling
from diagrams.aws.storage import S3
from diagrams.aws.database import RDS, Dynamodb
from diagrams.aws.integration import SQS
from diagrams.aws.management import Cloudwatch, SystemsManager

OUT = Path("docs/assets/diagrams")
OUT.mkdir(parents=True, exist_ok=True)

with Diagram(
    "Proposta 4: EC2 + ASG Tradicional",
    filename=str(OUT / "4-ec2"),
    show=False, outformat='svg',
    direction="TB",
    graph_attr={"pad": "0.3", "dpi": "72", "size": "10,8"},
):
    dns = Route53("Route 53")
    alb = ALB("ALB HTTPS\nDeletion Protection")

    with Cluster("Auto Scaling Groups (VPC Privada)"):
        asg_admin = AutoScaling("Frontend Admin\nt3.large\nmin:2 max:6")
        asg_public = AutoScaling("Frontend Public\nt3.large\nmin:3 max:10")
        asg_worker = AutoScaling("Python Workers\nc5.2xlarge\nmin:5 max:20")

    grafana = EC2("Grafana Server\nt3.large")
    rds = RDS("RDS PostgreSQL\ndb.r6g.2xlarge\nMulti-AZ\n500GB gp3")

    with Cluster("Storage"):
        s3_data = S3("S3 Data Lake")
        s3_scraper = S3("S3 Scraper Output")
        s3_logs = S3("S3 Logs")

    sqs_w = SQS("Worker Queue")
    ddb = Dynamodb("State")

    cw = Cloudwatch("CloudWatch\nAgent + Alarms")

    dns >> alb
    alb >> asg_admin
    alb >> asg_public
    asg_worker >> sqs_w
    asg_worker >> rds
    asg_worker >> s3_data
    asg_worker >> ddb
    asg_worker >> cw
    grafana >> rds
    grafana >> cw
    alb >> s3_logs

print("✓ Diagrama 4-ec2.svg gerado")
