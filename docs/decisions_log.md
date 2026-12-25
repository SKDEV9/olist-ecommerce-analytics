# Decisions Log — Olist E-Commerce Analytics

Registro cronológico das principais decisões técnicas, de arquitetura e de regras de negócio tomadas ao longo do projeto, documentando o contexto, a escolha feita e o impacto esperado.

---

## DEC-001 — Não versionar dados brutos (`.csv`) no GitHub
- **Fase:** Fase 0 — Setup Profissional
- **Status:** Aprovada
- **Decisão:** Ignorar todos os arquivos `.csv` e compactados dentro de `data/raw/` via `.gitignore`, mantendo apenas a estrutura da pasta versionada com `.gitkeep`.
- **Justificativa:** O Git é otimizado para versionamento de código, não para arquivos de dados volumosos (~100 mil pedidos divididos em 9 CSVs), que inflam permanentemente o histórico do repositório e dificultam clones futuros. Manter os dados fora do controle de versão separa código de dados e segue boas práticas de engenharia, preservando a reprodutibilidade por meio do link oficial do dataset no Kaggle.
- **Impacto / Trade-off:** Quem clonar o repositório precisará baixar os 9 CSVs do Kaggle e colocá-los em `data/raw/` antes de executar o pipeline de ingestão. Esse passo será documentado claramente no `README.md`.

---

## DEC-002 — Separação em schemas `raw` e `analytics` no PostgreSQL
- **Fase:** Fase 0 — Setup Profissional
- **Status:** Aprovada
- **Decisão:** Criar um banco dedicado (`olist_ecommerce`) estruturado em dois schemas distintos — `raw` e `analytics` — em vez de concentrar todas as tabelas no schema padrão `public`.
- **Justificativa:** Adotar a separação por camadas (arquitetura ELT) garante que o schema `raw` funcione como zona imutável com os dados exatos da origem, permitindo auditoria de qualidade e reprocessamento completo caso uma regra de negócio mude. Já o schema `analytics` isola a camada limpa e modelada em Star Schema que será consumida pelo Power BI, evitando que visualizações dependam de tabelas brutas ou intermediárias.
- **Impacto / Trade-off:** Exige manter scripts separados por camada (`/sql/01_raw` e `/sql/03_analytics`), aumentando um pouco a disciplina inicial em troca de rastreabilidade, manutenção mais segura e governança de dados.

---

## DEC-003 — Tabelas `raw` sem constraints, tipagem segura e carga via `\copy`
- **Fase:** Fase 1A — Ingestão Raw
- **Status:** Aprovada
- **Decisão:** Criar as 9 tabelas do schema `raw` sem constraints (`PRIMARY KEY`, `FOREIGN KEY` ou `NOT NULL`), adotar `TEXT` para IDs, textos livres e prefixos de CEP (`*_zip_code_prefix`), `NUMERIC(10, 2)` para valores monetários e preservar exatamente os nomes de colunas dos CSVs de origem (incluindo grafias originais como `product_name_lenght` e `product_description_lenght`). Para `raw.order_reviews`, realizar a carga com o comando nativo `\copy` do `psql`.
- **Justificativa:** Na arquitetura ELT, a camada `raw` precisa refletir fielmente a origem para que anomalias reais (duplicatas, nulos, chaves órfãs e datas inconsistentes) sejam descobertas e quantificadas via SQL na auditoria (Fase 1B), em vez de quebrarem a ingestão. Tipar CEPs como `TEXT` preserva zeros à esquerda (ex.: `09790`), `NUMERIC(10, 2)` evita imprecisão decimal de ponto flutuante em valores financeiros e o uso de `TEXT` no PostgreSQL oferece o mesmo desempenho de `VARCHAR(n)` sem risco de truncamento. Durante a validação volumétrica pós-carga (`COUNT(*)`), identificou-se que o importador gráfico do DBeaver interrompeu silenciosamente `raw.order_reviews` em `70.000` linhas devido a quebras de linha e escapes nos comentários; o reprocessamento via `\copy` (`FORMAT csv, HEADER true, ENCODING 'UTF8'`) garantiu a carga integral das `99.224` avaliações.
- **Impacto / Trade-off:** A camada `raw` não garante integridade referencial nem unicidade por si só e não deve ser consumida diretamente pelo Power BI. Todas as regras de limpeza, padronização de nomes, deduplicação e chaves serão aplicadas e validadas formalmente na construção do Star Schema na camada `analytics` (Fase 3).

---

## DEC-004 — Critério de Receita Válida (GMV) e Fonte Financeira Oficial
- **Fase:** Fase 2 — Regras de Negócio e Granularidade
- **Status:** Aprovada
- **Decisão:** Considerar como receita válida (GMV) exclusivamente os pedidos com `order_status = 'delivered'` (96.478 pedidos; 97,02% da base) e adotar `raw.order_items` (`price + freight_value`) como fonte oficial de receita na camada `analytics`. Os dados de `raw.order_payments` (`payment_value`) serão mantidos pré-agregados em `fct_orders` apenas para análises de meios de pagamento e parcelamento.
- **Justificativa:** Restringir a receita a pedidos efetivamente entregues evita inflar o faturamento com pedidos cancelados (`625`), indisponíveis (`609`) ou ainda sem confirmação de entrega. Utilizar `order_items` como fonte oficial permite decompor o GMV entre receita de produtos (`price`) e frete (`freight_value`), além de viabilizar análises por categoria e vendedor. A auditoria (Bloco 5) identificou uma divergência residual de R$ 2.870,39 entre o total de itens (R$ 15.843.409,78) e o total de pagamentos (R$ 15.846.280,17) para os mesmos pedidos, tornando indispensável cravar uma única fonte de verdade financeira.
- **Impacto / Trade-off:** Pedidos em trânsito (`shipped`, `invoiced`, `processing`) não entram no GMV oficial, mas continuam disponíveis em `fct_orders` para acompanhamento operacional de funil. Relatórios financeiros baseados em itens apresentarão uma diferença residual conhecida (~0,02%) frente ao volume transacionado nos meios de pagamento.

---

## DEC-005 — Janela Temporal Oficial de Análise (`is_complete_period`)
- **Fase:** Fase 2 — Regras de Negócio e Granularidade
- **Status:** Aprovada
- **Decisão:** Preservar todos os 99.441 pedidos na camada `analytics` sem exclusão física de linhas, criando uma coluna booleana `is_complete_period` em `fct_orders` marcada como `TRUE` para o intervalo contínuo de `2017-01-01` a `2018-08-31` (20 meses operacionais completos) e `FALSE` para os períodos fragmentados das extremidades (2016 e Set–Out/2018).
- **Justificativa:** A auditoria temporal (Bloco 4) revelou que 2016 possui apenas 329 pedidos esparsos (com novembro/2016 zerado) e que o fim de 2018 despenca artificialmente de 6.512 pedidos em agosto para 16 em setembro e 4 em outubro. Exibir esses meses incompletos em séries mensais geraria uma falsa queda de -99,8% em comparações MoM/YoY. Manter os registros com uma flag, em vez de deletá-los, garante reconciliação exata de volumetria entre `raw` e `analytics`.
- **Impacto / Trade-off:** Os gráficos de tendência temporal e variações mensais no Power BI deverão aplicar explicitamente o filtro `is_complete_period = TRUE`, exigindo disciplina na camada semântica em troca de rastreabilidade total da base.

---

## DEC-006 — Definição de SLA (Atraso de Entrega) e Tratamento de Datas Anômalas
- **Fase:** Fase 2 — Regras de Negócio e Granularidade
- **Status:** Aprovada
- **Decisão:** Definir atraso de entrega (`is_late`) comparando apenas as datas sem componente horário: `order_delivered_customer_date::DATE > order_estimated_delivery_date::DATE`. Para os 8 pedidos `delivered` sem `order_delivered_customer_date`, manter `is_late = NULL`. Para as inversões cronológicas intermediárias (1.359 pedidos postados antes da aprovação e 23 entregues antes da postagem), preservar os timestamps originais, criar a flag `has_date_anomaly` e tratar durações intermediárias negativas como `NULL`.
- **Justificativa:** No dataset da Olist, `order_estimated_delivery_date` vem sempre zerado às `00:00:00`; comparar timestamps completos classificaria erroneamente como atrasados todos os pedidos entregues no próprio dia previsto. Deixar `is_late` como `NULL` nos 8 pedidos sem data de entrega impede distorções no numerador e no denominador do `% de atraso SLA`. Já a sinalização das inversões intermediárias evita que erros de sincronização de ERP ou bipagem de transportadora gerem tempos negativos em médias por etapa, enquanto o prazo total de ponta a ponta (`entrega - compra`) permanece íntegro (0 casos negativos).
- **Impacto / Trade-off:** O cálculo de `% de atraso SLA` considerará como denominador apenas pedidos entregues com data de entrega válida (96.470 de 96.478). Análises de lead time intermediário (aprovação → postagem e postagem → entrega) excluirão os registros sinalizados com anomalia cronológica.

---

## DEC-007 — Arquitetura Anti-Fan-Out e Granularidade do Star Schema
- **Fase:** Fase 2 — Regras de Negócio e Granularidade
- **Status:** Aprovada
- **Decisão:** Modelar a camada `analytics` com duas tabelas fato de granularidades distintas — `fct_orders` (grão: 1 linha por `order_id`; 99.441 linhas) e `fct_order_items` (grão: 1 linha por `(order_id, order_item_id)`; 112.650 linhas) — evitando qualquer `JOIN` direto entre itens e pagamentos. Em `fct_orders`, itens e pagamentos serão pré-agregados por `order_id`, e os 551 pedidos com múltiplos reviews serão deduplicados mantendo a avaliação mais recente via `ROW_NUMBER()` ordenado por `review_answer_timestamp DESC NULLS LAST, review_creation_date DESC, review_id DESC`. A tabela `raw.geolocation` (1.000.163 linhas para 19.015 CEPs) será agregada para 1 linha por `geolocation_zip_code_prefix` utilizando a média de latitude e longitude (centroide).
- **Justificativa:** A auditoria (Blocos 1 e 5) comprovou que 9,94% dos pedidos possuem múltiplos itens, 2,98% possuem múltiplos pagamentos e 275 pedidos apresentam ambas as condições simultaneamente. Um `JOIN` direto entre `raw.order_items` e `raw.order_payments` inflaria a receita de itens em R$ 723.134,07 (+4,56%) e os pagamentos em R$ 4.461.854,54 (+28,16%). Da mesma forma, cruzar `orders` direto com `order_reviews` duplicaria 551 pedidos, e cruzar `customers` direto com `geolocation` multiplicaria a base por ~52x.
- **Impacto / Trade-off:** Exige manter duas tabelas fato no modelo dimensional do Power BI (conectadas por dimensões compartilhadas como `dim_date` e `dim_customers`), aumentando levemente a complexidade inicial de modelagem em troca de risco zero de duplicação de receita e métricas íntegras.

---

## DEC-008 — Higienização de Strings Vazias, Categorias sem Tradução e Pagamentos Anômalos
- **Fase:** Fase 2 — Regras de Negócio e Granularidade
- **Status:** Aprovada
- **Decisão:** Padronizar os 610 produtos com `product_category_name` armazenado como string vazia (`''`) utilizando `COALESCE(NULLIF(TRIM(product_category_name), ''), 'nao_informado')`. Preservar as duas categorias sem correspondência na tabela de tradução (`portateis_cozinha_e_preparadores_de_alimentos`, com 10 produtos, e `pc_gamer`, com 3 produtos), aplicando fallback para o nome original (ou tradução manual padronizada na coluna em inglês) para evitar valores nulos. Em `raw.order_payments`, desconsiderar os 3 registros com `payment_type = 'not_defined'` (todos com valor R$ 0,00) ao determinar o `primary_payment_type` de um pedido e converter os 2 registros de `credit_card` com `payment_installments = 0` para `NULL` via `NULLIF(payment_installments, 0)`.
- **Justificativa:** Os Blocos 2 e 3 mostraram que a importação via DBeaver gravou categorias ausentes como string vazia (`''`) em vez de `NULL`, o que faria um `COALESCE` simples falhar silenciosamente. Manter as duas categorias sem tradução com fallback evita perda de receita ou classificação incorreta de produtos válidos em análises por categoria. Tratar `'not_defined'` e `0` parcelas impede ruído em visuais de meios de pagamento e evita distorção artificial na média de parcelamento de cartão de crédito.
- **Impacto / Trade-off:** Os 610 produtos sem classificação ficarão concentrados em um grupo explícito (`nao_informado`) nos dashboards. Os 2 pedidos de cartão com parcelas zeradas permanecerão na soma de receita, mas ficarão fora do denominador da média de parcelas.