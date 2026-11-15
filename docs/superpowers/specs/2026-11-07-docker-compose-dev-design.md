# Compose local para app, driver e service

## Intenção

Subir o app Next.js, o driver FastAPI e a stack Django já existente com um único `docker compose up`, para testar a integração local.

## Objetivos e limites

- O app fica disponível em `http://localhost:3000` e usa as URLs locais já documentadas para API e WebSocket.
- O driver fica disponível em `http://localhost:8000`. Em modo de teste, os endpoints de impressão escrevem o payload nos logs e não acessam impressoras.
- A stack global sobe Django, Channels, Celery, Redis e PostgreSQL local com volume persistente.
- A impressão física e mudanças de arquitetura do backend ficam fora deste escopo.

## Abordagens

1. **Declarar a stack inteira no Compose raiz (escolhida):** app, driver, Django, ASGI, workers Celery, Redis e PostgreSQL ficam visíveis no mesmo arquivo e sob um único comando. Um modo de log no driver permite executá-lo em container Linux sem carregar as dependências Windows de impressão. A configuração do backend fica duplicada com `service/docker-compose.yml` e pode exigir sincronização.
2. **Incluir o Compose do service:** reduz duplicação e mantém a configuração do backend num lugar só, mas deixa os serviços do backend invisíveis na seção `services` do arquivo global, contra a preferência do usuário.
3. **Executar a impressão física dentro dos containers:** não atende ao objetivo informado e exigiria integrar o driver com outro mecanismo de impressão.

## Restrições e decisões de implementação

- Tratar esta configuração como ambiente local de desenvolvimento.
- Declarar app, driver, Django, ASGI, workers Celery, Redis e PostgreSQL diretamente no Compose raiz.
- Manter `service/docker-compose.yml` para quem quiser subir apenas o backend.
- O driver deve só importar os módulos que dependem de `pywin32` quando estiver no modo de impressão física; no modo de teste, deve imprimir o payload no stdout.
- A URL que o service usa para o driver deve resolver pelo nome do serviço dentro da rede Compose. O app usa `localhost` porque as chamadas partem do navegador do desenvolvedor.
- Documentar o comando de subida, portas e a configuração do banco local.

## Critério de conclusão

Um único comando sobe app, driver e componentes do service; chamadas aos endpoints do driver aparecem nos logs sem tentar usar uma impressora.
