# Proposta 2: EKS Kubernetes

**Diretório Terraform:** `proposals/2-eks/`

## Arquitetura

<div class="diagram-container">

![Diagrama de Arquitetura - EKS Kubernetes](../assets/diagrams/2-eks.svg)

</div>
```mermaid
graph TB
    subgraph "DNS"
        R53["Route 53"]
    end

    subgraph "Ingress"
        INGRESS["NGINX Ingress Controller<br/>LoadBalancer + SSL"]
    end

    subgraph "EKS Cluster v1.30"
        subgraph "Node Groups"
            GENERAL["General Nodes<br/>t3.large<br/>on-demand<br/>3-10 replicas"]
            SPOT["Spot Nodes<br/>c5.large<br/>SPOT 60-70% off<br/>2-20 replicas"]
            KARPENTER["Karpenter<br/>Auto-provision<br/>Spot + OnDemand"]
        end

        subgraph "Namespaces & Deployments"
            NS_ADMIN["frontend/"]
            NS_PUBLIC["frontend/"]
            NS_WORKERS["workers/"]
            NS_SCRAPERS["scrapers/"]
            NS_OBS["observability/"]
        end

        subgraph "Add-ons"
            METRICS["Prometheus + Grafana"]
            LOGS["Fluent Bit"]
            DD_AGENT["Datadog Agent DaemonSet"]
            CSI["EBS CSI Driver"]
        end
    end

    subgraph "Data Layer"
        AURORA["Aurora PostgreSQL<br/>db.r6g.large<br/>1 writer + 2 readers"]
        S3_DATA["S3 Data Lake"]
        S3_SCRAPER["S3 Scraper Output"]
        SQS_W["SQS Worker Queue"]
        DDB["DynamoDB State"]
    end

    subgraph "Gerenciamento"
        IRSA["IAM Roles for<br/>Service Accounts<br/>(IRSA)"]
        SSM["SSM Parameter Store<br/>/eks-stack/*"]
    end

    R53 --> INGRESS
    INGRESS --> NS_ADMIN
    INGRESS --> NS_PUBLIC
    NS_WORKERS --> SQS_W
    NS_WORKERS --> S3_DATA
    NS_WORKERS --> AURORA
    NS_SCRAPERS --> S3_SCRAPER
    NS_WORKERS --> DDB
    NS_OBS --> METRICS
    NS_OBS --> DD_AGENT
    CSI --> AURORA
    NS_WORKERS --> IRSA
    NS_WORKERS --> SSM
    KARPENTER --> GENERAL
    KARPENTER --> SPOT
```

## Componentes

### Cluster EKS
- Kubernetes v1.30 com plano de controle gerenciado
- Endpoint privado (sem exposição pública)
- Cluster AutoScaler + Karpenter
- Node Groups: General (on-demand) + Spot (batch)
- Karpenter provisiona nós sob demanda

### Helm Charts Instalados
| Chart | Função | Namespace |
|---|---|---|
| `ingress-nginx` | Load Balancer HTTP/HTTPS | `ingress-nginx` |
| `kube-prometheus-stack` | Prometheus + AlertManager | `observability` |
| `grafana` | Dashboards + Datadog datasource | `observability` |
| `datadog` | Agent DaemonSet + APM + Logs | `observability` |

### IRSA (IAM Roles for Service Accounts)
- worker-sa: S3, SQS, DynamoDB, SSM
- ebs-csi-sa: EBS volumes

### Banco de Dados
- Aurora PostgreSQL com 1 writer + 2 readers
- Backup 35 dias, criptografia habilitada

## Prós e Contras

**Prós**
- Portabilidade total (K8s padrão)
- Ecossistema maduro (Helm, Operators, CRDs)
- Karpenter para elasticidade instantânea
- Isolamento por namespaces
- GitOps (ArgoCD, Flux)

**Contras**
- Maior complexidade operacional
- Curva de aprendizado alta
- Custo do plano de controle EKS
- Manutenção de add-ons e upgrades

## Mitigação de Vendor Lock-in

| Serviço AWS | Risco | Alternativa | Esforço |
|---|---|---|---|
| **EKS** | Médio (K8s upstream, mas plano de controle AWS) | AKS, GKE, Rancher, OpenShift, kubeadm on-prem | Baixo |
| **EBS CSI** | Baixo ( PersistentVolume padrão K8s) | EFS, Longhorn, Rook/Ceph para storage | Baixo |
| **Aurora** | Baixo | PostgreSQL padrão em qualquer K8s (CloudNativePG, Zalando operator) | Baixo |
| **S3** | Médio | MinIO, Ceph RGW, ou CSI S3 driver | Médio |
| **SQS** | Alto | Kafka (Strimzi operator), RabbitMQ, NATS | Alto |
| **IRSA** | Médio | External Secrets Operator + HashiCorp Vault | Médio |

### Por que EKS é a proposta menos dependente

- **Kubernetes é padrão da indústria**: Mesmos manifests rodam em EKS, AKS, GKE, OpenShift, Rancher
- **Helm charts são portáteis**: Os mesmos charts funcionam em qualquer cluster K8s
- **Karpenter** tem concorrentes (Cluster Autoscaler, Karpenter GCP)
- **Operadores K8s** abstraem serviços cloud (Crossplane, AWS Controllers for K8s)

### Estratégia de Saída

1. **Cluster hopping**: `kubectl config use-context` → aponta para outro cluster
2. **GitOps portável**: Mesmos repositórios ArgoCD/Flux em qualquer nuvem
3. **Storage**: PVCs com Rook/Ceph rodam igual em qualquer lugar
4. **Ingress**: NGINX Ingress é o mesmo em qualquer K8s

## Como Executar

```bash
cd proposals/2-eks
terraform init
terraform plan
terraform apply
aws eks update-kubeconfig --region us-east-1 --name eks-stack
kubectl get nodes
```
