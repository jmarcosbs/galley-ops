# Seed de desenvolvimento

## Intenção

Disponibilizar um comando Django para preparar o banco local com poucos dados que permitam navegar e exercitar o Galley Ops. O banco deve ter registros nas tabelas de domínio, incluindo uma venda encerrada, sem precisar criar volume grande de cardápio.

## Objetivos

- Criar um comando `seed_dev`, executável pelo serviço Django no Compose.
- Popular usuário de desenvolvimento, catálogo, traduções, acompanhamentos, prato customizado e o fluxo de pedido/liquidação.
- Criar ticket encerrado e liquidação simulada, sem XML, chave, protocolo ou emissão de NFC-e.
- Tornar a execução repetível sem duplicar o conjunto de demonstração e sem apagar dados existentes.
- Usar o conjunto NCM já carregado pelas migrations.

## Fora de escopo

- Popular os modelos internos do Django ou substituir dados fiscais de NCM carregados pelas migrations.
- Criar muitos pratos, tickets, usuários ou registros.
- Limpar/resetar o banco ou criar tickets em aberto.
- Emitir documentos fiscais ou chamar o driver de impressão.

## Abordagens

1. Criar `seed_dev` com um catálogo compacto próprio. O comando atual `makesampleitems` contém cerca de 84 itens e permanece específico para carregar o cardápio completo.
2. Expandir `makesampleitems` para também criar usuários, pedidos e liquidações. Isso acopla dados transacionais a um importador de cardápio.
3. Adicionar fixtures JSON. Isso representa mal relações com UUIDs e a liquidação, cujo `save()` altera quantidades e o status do ticket.

**Escolha:** abordagem 1. Ela atende ao pedido de poucos registros e mantém o comando existente com seu comportamento atual.

## Dados semeados

- Um usuário superusuário de desenvolvimento para login no app e admin.
- NCM existente, uma categoria e tradução, dois acompanhamentos, uma opção de acompanhamento, prato e tradução, e prato customizado.
- Um ticket encerrado com um pedido contendo prato e prato customizado, seleção de acompanhamento e liquidação com itens correspondentes.
- A liquidação terá valores simulados e os campos de NFC-e vazios.

## Segurança e repetição

- O comando só pode rodar com `DEBUG=True`.
- Os registros de demonstração têm identificadores naturais estáveis e são obtidos/atualizados; nenhuma tabela é limpa.
- Credenciais locais são apenas para desenvolvimento, ficam documentadas junto ao comando e podem ser fornecidas por opções CLI.
- A criação do conjunto ocorre em uma transação para não deixar seed parcial em caso de erro.

## Verificação

- Não adicionar nem executar testes automatizados nesta alteração.
- Verificar a sintaxe do comando, executá-lo uma vez contra o banco local e confirmar que uma segunda execução não duplica registros.
- Conferir migrations e contagens dos modelos de domínio após a execução.

## Decisões do implementador

- Usar o mecanismo padrão de Django management commands em `core` ou em app já instalado.
- Proteger a criação de usuários e registros com operações idempotentes e transação atômica.
- Confirmar as credenciais e o caminho de execução no README do projeto.
