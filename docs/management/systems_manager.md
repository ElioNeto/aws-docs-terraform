# AWS Systems Manager (SSM)

## O que é?
Serviço que oferece **gerenciamento operacional** de instâncias EC2 e on-premises.

## Características
- **Session Manager:** Acesso SSH sem abrir portas (sem bastion host)
- **Parameter Store:** Armazenamento central de parâmetros e segredos
- **Patch Manager:** Automação de patches de segurança
- **Run Command:** Execução remota de comandos
- **State Manager:** Manutenção de estado desejado
- **Automation:** Automação de tarefas de manutenção
- **OpsCenter:** Central de operações com tickets

## Casos de Uso
- Gerenciamento de servidores em escala
- Acesso seguro sem SSH direto
- Patch automation (Windows/Linux)
- Armazenamento de configurações (Parameter Store)
- Automação de runbooks

## Exemplo Terraform

```hcl
resource "aws_ssm_parameter" "db_url" {
  name  = "/producao/database/url"
  type  = "String"
  value = "postgresql://db.internal:5432/app"
}

resource "aws_ssm_parameter" "api_key" {
  name  = "/producao/api/key"
  type  = "SecureString"
  value = "sk-proj-chave-super-secreta"

  tier = "Advanced"
}

resource "aws_ssm_document" "patch_baseline" {
  name          = "patch-linux-security"
  document_type = "Command"

  content = jsonencode({
    schemaVersion = "2.2"
    description = "Aplica patches de segurança"
    mainSteps = [
      {
        action = "aws:runShellScript"
        name   = "PatchLinux"
        inputs = {
          runCommand = [
            "sudo yum update -y --security",
            "sudo reboot"
          ]
        }
      }
    ]
  })
}

resource "aws_ssm_association" "patch_assoc" {
  name = aws_ssm_document.patch_baseline.name

  targets {
    key    = "tag:Environment"
    values = ["producao"]
  }

  schedule_expression = "cron(0 3 ? * SUN *)"
}
```
