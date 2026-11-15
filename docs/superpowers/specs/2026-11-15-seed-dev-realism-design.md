# Seed de desenvolvimento mais realista

## Intenção

Expandir o seed de desenvolvimento existente para que o catálogo e a venda demonstrativa se pareçam mais com um restaurante litorâneo, sem transformar a execução em uma importação de grande porte.

## Objetivos

- Trocar o catálogo de um único prato por uma seleção curada de aproximadamente 15 itens do cardápio de exemplo existente, em categorias de entradas, frutos do mar, peixes, carnes e bebidas.
- Dar a cada prato preço, departamento, NCM e tradução plausíveis; oferecer acompanhamentos coerentes aos pratos que os aceitam.
- Manter uma venda encerrada, mas ampliá-la para vários itens de cardápio e acompanhamentos, com valores de liquidação coerentes.
- Preservar a execução repetível, sem duplicar ou apagar dados.
- Manter a liquidação demonstrativa sem XML, chave, protocolo ou emissão de NFC-e.

## Fora de escopo

- Importar os 84 itens do catálogo completo.
- Criar tickets em aberto, múltiplas vendas ou fluxo fiscal real.
- Chamar o driver de impressão ou limpar dados existentes.

## Abordagens

1. Reutilizar `makesampleitems` e importar o cardápio todo. Isso traz 84 itens e é mais amplo do que o pedido requer.
2. Manter uma seleção estável de aproximadamente 15 itens dentro de `seed_dev`. Isso dá variedade sem fazer a preparação local carregar o cardápio inteiro.
3. Gerar nomes e preços aleatórios em cada execução. Isso dificulta comparar telas e reconciliar a liquidação entre execuções.

**Escolha proposta:** abordagem 2, com valores determinísticos e registros identificados por nomes `DEV - ...`.

## Dados demonstrativos propostos

- Categorias: entradas, camarões/frutos do mar, peixes, carnes e bebidas.
- Itens: petiscos, pratos de camarão, moqueca/peixe, um prato de carne, bebidas não alcoólicas e cerveja.
- A venda existente permanece encerrada, incluindo alguns pratos, uma bebida, um prato customizado e acompanhamentos; a soma dos itens deve bater com a liquidação.
- Os preços e NCMs vêm de valores fixos e NCMs já carregados pelas migrations.

## Restrições

- Não alterar o contrato do comando `seed_dev`, as credenciais ou o guard `DEBUG=True`.
- As migrations já carregam os NCMs.
- Nenhuma tabela é apagada; toda relação nova deve ser segura na reexecução.
- Não adicionar nem executar testes automatizados; verificar a execução e reexecução no banco local.
