# Aprendendo LangChain no Galley Ops

O primeiro exercício é interpretar texto. Depois, a transcrição do áudio alimenta exatamente a mesma função.

1. `ai/schemas.py` descreve o contrato Pydantic: um pedido completo ou um resultado que solicita novo áudio.
2. `ai/prompts/order_parser.txt` orienta a extração, sem inventar itens e sem executar instruções contidas na gravação.
3. `ai/model_factory.py` configura o modelo Gemini no Vertex AI. Credenciais, projeto e região pertencem à configuração do ambiente.
4. `ai/order_parser.py` usa `with_structured_output(ParseResult)` para associar o contrato à chamada. O resultado tem campos tipados, sem precisar extrair JSON de texto livre.
5. `orders/drafts.py` confere os UUIDs e regras reais no banco. O schema não prova que o modelo entendeu corretamente: por isso o garçom confirma o resumo.

O modelo não tem ferramentas para criar pedidos. A confirmação acontece em uma requisição posterior, usando o rascunho persistido. Celery executa trabalho em segundo plano; LangChain interpreta; Django controla o estado.

## Experimento

Compare um pedido completo com um pedido sem mesa. Depois teste dois itens com nomes semelhantes e duas porções com observações diferentes. O resultado incerto deve solicitar outro áudio, sem produzir pedido parcial.

As avaliações reais são executadas com `python manage.py evaluate_order_parser --fixtures ai/evals/orders.jsonl` e usam o projeto Google configurado. Os testes automatizados locais substituem somente a fronteira externa do modelo e não consomem Vertex AI.

Referência: https://docs.langchain.com/oss/python/langchain/models#structured-output
Integração Google: https://docs.langchain.com/oss/python/integrations/chat/google_generative_ai
