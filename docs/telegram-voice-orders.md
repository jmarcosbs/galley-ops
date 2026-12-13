# Pedidos por áudio no Telegram

## Comportamento

O garçom envia um áudio com um pedido completo para uma mesa. O bot responde com o resumo e botões Confirmar/Cancelar. O pedido só é criado após confirmar; então seguem impressão, notificações e atualização do app. Cancelar responde “Ordem cancelada”. Áudio sem clareza suficiente solicita novo áudio, sem criar pedido parcial. O resumo expira 10 minutos depois de preparado, mesmo se sua entrega demorar.

Use “mesa 12” para mesa interna e “mesa R12” ou “mesa externa 12” para externa. Informe quantidades, produtos e acompanhamentos de forma clara. Cada áudio é independente; observações de porções diferentes permanecem em linhas separadas.

A entrada inicial aceita a mensagem de voz (`voice`) do Telegram em conversa privada. Arquivos anexados como documento/áudio musical não iniciam interpretação. Limites padrão configuráveis: 60 segundos e 10 MiB. Texto recebe orientação para enviar áudio. Contas sem vínculo ativo são ignoradas.

## Preparação

1. Atualize as dependências do service a partir de requirements.txt e aplique `python manage.py migrate` no ambiente correto.
2. No Django Admin, cadastre TelegramAccount: usuário do garçom, Telegram user ID numérico e ativo. Há um vínculo por usuário e ID único. Desativar o vínculo ou o usuário impede novas ações.
3. Configure as variáveis de service/.env a partir do exemplo: TELEGRAM_TOKEN, TELEGRAM_WEBHOOK_SECRET (segredo aleatório exclusivo do webhook), AWS_REGION, OPENAI_MODEL e OPENAI_API_KEY. Não registre tokens ou .env no Git.
4. A interpretação de pedidos e fechamentos usa LangChain com OpenAI. As notas de voz Ogg/Opus são transcritas em pt-BR pelo Amazon Transcribe Streaming.

## Autenticação AWS

Em ECS, a task role fornece credenciais temporárias para Transcribe. Em desenvolvimento local, configure uma credencial AWS apropriada para o processo sem colocar chaves em arquivos do projeto ou na imagem Docker.

Exemplo LOCAL, a partir da raiz, depois de preparar os .env exigidos pelo Compose existente:

```bash
docker compose up -d --build
```

Em produção, use a task role ECS; não monte credenciais pessoais. O token Telegram é independente da identidade AWS.

## Workers e recuperação

O worker default processa voz e cliques; mantenha também os workers notifications e printing existentes. Os limites exclusivos da tarefa de voz são 270 segundos (soft) e 300 (hard); o lease de evento dura 10 minutos. O lease evita processamento concorrente e permite retomar após perda do worker.

Rode uma única instância de Celery Beat para a recuperação configurada a cada minuto. Se o projeto já tem Beat, aproveite a instância existente. Alternativa operacional: execute periodicamente `python manage.py recover_telegram_updates`. O comando reencaminha eventos pendentes/leases vencidos e respostas não entregues, inclusive avisos de expiração. Até três execuções técnicas por evento; ambiguidades não provocam nova tentativa de interpretação.

A confirmação é uma transação independente da entrega da mensagem. Uma falha de comunicação depois do commit não recria o pedido. A API do Telegram não garante envio exatamente uma vez: um timeout após entrega pode produzir uma mensagem repetida. Apenas a mensagem de resumo registrada no rascunho é aceita para os cliques; o pedido continua único. Botões em mensagens antigas podem permanecer visíveis, mas o servidor sempre verifica estado, dono, versão e prazo.

A intenção de publicar impressão e notificação é salva em OrderDispatch na mesma transação do pedido. Se o broker falhar após o commit, a recuperação publica os efeitos ainda pendentes sem recriar o pedido. Cada efeito é marcado separadamente após o broker aceitar a publicação. Um aceite do broker seguido de falha de banco pode causar publicação repetida; não há garantia de impressão física exatamente uma vez.

## Webhook

Endpoint: `POST /api/telegram/webhook/`, exposto por HTTPS. O proxy deve preservar o header `X-Telegram-Bot-Api-Secret-Token`. A rota tem sua própria autenticação por segredo e validação de remetente; as outras rotas mantêm a autenticação existente.

Registrar um webhook muda a entrega do bot. Configure-o manualmente no ambiente escolhido usando `setWebhook` da Bot API com:

- `url`: URL HTTPS completa do endpoint;
- `secret_token`: o mesmo valor de TELEGRAM_WEBHOOK_SECRET;
- `allowed_updates`: `["message", "callback_query"]`.

Use `getWebhookInfo` para conferir e `deleteWebhook` para remover. Não coloque o token em logs nem em comandos compartilhados. A implementação não registrou ou modificou nenhum webhook real.

Referência: https://core.telegram.org/bots/api#setwebhook

## Avaliações e testes

Dentro do ambiente Python do service:

```bash
python manage.py check
python manage.py makemigrations --check --dry-run
python manage.py test
```

A suíte usa PostgreSQL para verificar concorrência real e substitui somente serviços externos. Não cria pedidos no banco operacional, não aciona impressoras e não manda mensagens reais.

Para avaliação explícita com OpenAI (consome o provedor):

```bash
python manage.py evaluate_order_parser --fixtures ai/evals/orders.jsonl
```

Os sete casos iniciais passaram na avaliação real de texto: válido, sem mesa, item ambíguo, várias mesas, meia porção, observação em uma porção e tentativa de instruir o modelo. Esse conjunto pequeno é um ponto de partida, não uma garantia de entendimento. A comparação ignora a ordem das linhas e diferenças de capitalização nas notas, mantendo IDs e quantidades.

Antes do uso operacional, validar áudios reais dos garçons com ruído e vocabulário do cardápio, entrega de resumo no Telegram e impressão em ambiente de teste. Sem gravações fornecidas, esses testes reais de campo permanecem pendentes. O guia `langchain-order-parser-walkthrough.md` explica cada etapa da integração.

## Retenção

O arquivo de áudio é temporário e removido ao terminar o bloco de processamento, inclusive em exceções tratáveis. Uma interrupção forçada do processo/SIGKILL pode impedir limpeza; use a política operacional de limpeza de temporários/container para esses arquivos órfãos.

Execute diariamente `python manage.py purge_voice_order_content` pelo agendador operacional. O comando remove transcrições e payloads de rascunhos terminais e eventos concluídos com mais de sete dias, preservando chaves de deduplicação, estado, dono e relação com o pedido. Rascunhos ativos não são apagados; mantenha a recuperação para expirar os antigos. Orders e seus itens não são apagados.

Logs novos guardam identificadores de evento e classes de erro; não guardam áudio, transcrição ou credenciais. O tempo de retenção dos logs deve seguir a configuração da implantação.
