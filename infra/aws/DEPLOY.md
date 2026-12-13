# Deploy AWS do Galley Ops

Esta pasta contem a infraestrutura reutilizavel: VPC, ALB, ECS Fargate, RDS PostgreSQL, Redis, ECR, Secrets Manager, CloudWatch e front estatico em S3/CloudFront. Os valores reais de cada instalacao ficam em arquivos ignorados pelo Git.

## Arquivos publicos e privados

| Publico | Local e ignorado |
| --- | --- |
| `*.tf`, `.terraform.lock.hcl` | `terraform.tfvars` |
| `terraform.tfvars.example` | `backend.hcl` |
| `backend.hcl.example` | `.terraform/`, estado e planos |
| Este guia e a arquitetura no README | Anotacoes operacionais em `../../.local/` |

Nao cadastre tokens, senhas ou certificados em variaveis Terraform, exemplos ou commits. O Terraform gerencia as referencias dos segredos; seus valores sao cadastrados separadamente no Secrets Manager. Marcar uma variavel como `sensitive` nao impede que seu valor seja armazenado no estado.

## Preparar uma instalacao

1. Copie `terraform.tfvars.example` para `terraform.tfvars` e `backend.hcl.example` para `backend.hcl`, sem sobrescrever arquivos existentes.
2. Configure regiao, ID AWS permitido, prefixo dos recursos, nome unico do bucket do front, banco, usuario, AMI de migracao, dominios e tag de imagem. Os exemplos sao ficticios; a AMI precisa existir na regiao escolhida.
3. Configure `backend.hcl` com o bucket de estado existente, a chave e a regiao. Credenciais AWS devem vir do perfil de login ou da identidade do ambiente, nunca desse arquivo.
4. Escolha o perfil com `export AWS_PROFILE=seu-perfil` e inicialize:

```bash
terraform init -backend-config=backend.hcl
terraform fmt -check
terraform validate
terraform plan
```

O backend nao usa variaveis de `terraform.tfvars`; `-backend-config` fornece sua configuracao separadamente.

### Instalacao existente

Preserve os valores de prefixo, bucket, banco, usuario, AMI e dominios. Preserve tambem o bucket, a chave e a regiao do estado. Alterar valores de identificacao pode propor substituicoes de recursos.

Ao trocar apenas de backend fixo no codigo para `backend.hcl`, apontando exatamente para o mesmo estado, use:

```bash
terraform init -reconfigure -backend-config=backend.hcl
terraform plan -refresh=false -lock=false
```

O segundo comando e uma verificacao de configuracao contra o estado salvo, sem refresh nem lock. Nao substitui o plano normal antes de um deploy. Nao execute migracao de estado, `apply` ou `destroy` como parte de uma simples limpeza de configuracao.

## Configuracao da aplicacao

Os nomes dos segredos usam o `resource_prefix` configurado. Por exemplo, um prefixo ficticio `galley-example` gera `galley-example-openai-api-key`.

- Chave Django, token Telegram, segredo do webhook, chave OpenAI e auth key Tailscale: segredos separados.
- Senha RDS: segredo gerenciado pelo proprio RDS.
- `<prefixo>-restaurant-runtime-config`: JSON com dados do emitente e responsavel tecnico, `NFCE_ENVIRONMENT`, `KITCHEN_CHAT_ID`, `GENERAL_CHAT_ID` e `PRINTER_SERVER_URL`.
- Certificado X.509 e chave privada NFC-e: segredos PEM separados em texto puro, preservando as quebras de linha. Uma chave publica isolada nao substitui o certificado.
- Credenciais fiscais: JSON com `token_homologacao` e `csc_homologacao`, conforme a task definition atual. Alterar o ambiente fiscal exige revisar tambem a injecao das credenciais correspondentes.

Os valores operacionais sao lidos do Secrets Manager. O valor fiscal padrao do backend e homologacao; `DEBUG` nao seleciona esse ambiente. Segredos sao carregados quando a task inicia: apos rotacao de senha ou token, renove as tasks para capturar a versao atual.

## Publicar backend e workers

Construa `service/`, publique uma tag nova no ECR e informe `service_image_tag` localmente. O Terraform nao faz build nem push. `run_services = false` mantem web, ASGI e workers desligados; `true` gera custo Fargate enquanto as tasks estiverem rodando.

A homologacao pode usar o dominio padrao do CloudFront com `use_aws_homologation_domain = true`. Nessa configuracao, `allow_http_testing = true` permite a conexao HTTP de teste ao ALB. O corte de producao exige revisar certificados, HTTPS, DNS e configuracoes da aplicacao.

O worker de impressao consome `kitchen,bar,printing` com concorrencia 3 e inclui um proxy Tailscale. Ative `run_print_workers` somente depois de preencher a auth key e validar conectividade e permissoes do driver. O endereco real da impressora fica no segredo operacional, nao no Terraform.

Depois de revisar o plano, um deploy autorizado pode ser aplicado. Verifique o rollout ECS e os logs no grupo `/ecs/<prefixo>`.

## Publicar o front

As URLs `NEXT_PUBLIC_*` sao incorporadas no build e ficam publicas no navegador. Nao coloque segredos nessas variaveis. Consulte os outputs para obter o endereco da instalacao:

```bash
terraform output -raw app_cloudfront_domain_name
terraform output -raw app_bucket_name
terraform output -raw app_cloudfront_distribution_id
```

Use esses valores no build de `app/`, no envio do export estatico ao bucket e na invalidacao CloudFront. O bucket permanece privado; CloudFront usa Origin Access Control. As rotas `/api/*`, `/ws/*`, `/health*`, `/admin*` e `/static/*` sao encaminhadas ao ALB sem cache.

## Verificacoes antes de producao

- `GET /health/` confirma o processo web; confirme tambem uma rota que consulte o banco.
- Valide login, cardapio, WebSockets e o fluxo Telegram com usuario vinculado.
- Valide impressao de cozinha, bar e fechamento quando a rede local estiver pronta.
- Teste emissao e cancelamento NFC-e em homologacao, mediante autorizacao especifica.
- Confira migracoes, backups, rotacao de segredos e recuperacao de tarefas pendentes.
- Se migrar de outra infraestrutura, planeje a copia final do banco e a interrupcao das escritas antes de trocar o trafego.

A pausa de ECS nao interrompe automaticamente os custos de banco, Redis, NAT, ALB, armazenamento ou demais recursos provisionados.
