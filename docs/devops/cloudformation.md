# AWS CloudFormation

## O que é?
Serviço de **Infrastructure as Code (IaC)** que modela e provisiona recursos AWS usando templates.

## Características
- **Templates:** JSON ou YAML
- **Stack:** Unidade de gerenciamento (cria, atualiza, deleta)
- **Change Sets:** Visualiza mudanças antes de aplicar
- **Drift Detection:** Detecta alterações manuais
- **StackSets:** Gerencia stacks em múltiplas contas/regiões
- **Nested Stacks:** Reutilização de templates

## Casos de Uso
- Provisionamento automatizado de infraestrutura
- Ambientes replicáveis (dev, staging, prod)
- Compliance e governança
- DR com templates regionais

## Exemplo Terraform (CloudFormation Stack via Terraform)

```hcl
resource "aws_cloudformation_stack" "network" {
  name = "network-stack"
  parameters = {
    VPCCIDR = "10.0.0.0/16"
  }
  template_body = <<EOF
AWSTemplateFormatVersion: '2010-09-09'
Parameters:
  VPCCIDR:
    Type: String
Resources:
  VPC:
    Type: AWS::EC2::VPC
    Properties:
      CidrBlock: !Ref VPCCIDR
      EnableDnsSupport: true
Outputs:
  VpcId:
    Value: !Ref VPC
EOF
}
```
