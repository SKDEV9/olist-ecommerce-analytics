# Olist E-Commerce Analytics (PostgreSQL + Power BI)

Projeto end-to-end de **Analytics Engineering & Business Intelligence** analisando ~100 mil pedidos do marketplace brasileiro **Olist** (`2016–2018`). O pipeline segue arquitetura ELT em duas camadas no **PostgreSQL 17** (`raw` → `analytics`), com auditoria de qualidade documentada, modelagem **Star Schema** anti-*fan-out*, reconciliação numérica zerada entre SQL e DAX e um dashboard executivo de **3 páginas** no **Power BI**.

---

## Principais Insights de Negócio (Números Validados)

> Escopo financeiro oficial (**DEC-004**): apenas pedidos com status **`delivered`** (**96.478** pedidos; **97,02%** da base), totalizando **R$ 15,42 Mi** de GMV (**R$ 13,22 Mi** em produtos + **R$ 2,20 Mi** em frete), **ticket médio de R$ 159,83** e **frete representando 14,26% do GMV**.

1. **Atraso destrói a satisfação do cliente:** embora apenas **6,66%** dos pedidos avaliados tenham atrasado (`6.381` de `95.824`), o atraso derruba a nota média em **2,02 pontos** (**4,29 → 2,27**) e multiplica as avaliações negativas (notas 1 e 2) em cerca de **6,7×** (**9,27% → 62,42%**), enquanto as notas 5 despencam de **62,27%** para **16,53%**.
2. **O maior gargalo logístico de escala é o RJ:** São Paulo concentra **~42%** dos pedidos entregues (`40.506`) com apenas **4,49%** de atraso (prazo médio de **8,7 dias** e frete médio de **R$ 17,34**). Já o **Rio de Janeiro** — 2º maior mercado (`12.351` pedidos) — registra **12,11%** de atraso (**1.496 pedidos atrasados**, quase 3× a taxa de SP e MG). No Nordeste, as maiores taxas aparecem em **AL (21,41%)**, **MA (17,36%)** e **SE (15,18%)**, enquanto estados do Norte como **AM (2,76%)** e **RO (2,87%)** têm atraso baixo *apesar* do prazo longo (19–26 dias), indicando prazos estimados mais conservadores.
3. **Crescimento altamente dependente de aquisição:** entre **93.358** clientes únicos com pedidos entregues, apenas **2.801** voltaram a comprar (**taxa de recompra de 3,00%**), gerando **3.120 pedidos recorrentes** e **R$ 455,26 mil** (**2,95%** do GMV). Aproximadamente 97% da receita vem de primeira compra.
4. **Pareto clássico nos vendedores (concentração 80/20):** dos **2.970** sellers ativos, **551 (18,55%)** concentram **80% de todo o GMV**. Apenas os **Top 10 sellers** já respondem por **12,93%** da receita total.
5. **Escala comercial e mix de categorias:** na janela operacional completa (`2017-01` a `2018-08`), o GMV escalou de **R$ 127,5 mil** (`2017-01`) ao pico histórico na Black Friday (`2017-11`: **R$ 1,15 Mi**, salto de **+53,55% MoM**), estabilizando entre **R$ 1,0 Mi e R$ 1,13 Mi/mês** em 2018. As **Top 10 categorias** respondem por **62,40%** do GMV — com `beleza_saude` liderando em receita (**9,16%**) e `cama_mesa_banho` em volume (`9.272` pedidos) — e revelam fortes contrastes de frete (`relogios_presentes`: **7,76%** vs. `moveis_decoracao`: **19,13%**).

*(Nota metodológica: a taxa global de atraso exibida na Página 2 é **6,77%** — `6.534` atrasos sobre `96.470` pedidos entregues com data válida. Na Página 3, o recorte considera apenas pedidos entregues **com avaliação**, resultando em **6,66%** — `6.381` sobre `95.824`.)*

---

## Dashboard Executivo (Power BI)

### 1. Visão Executiva Comercial
KPIs globais, evolução mensal do GMV com crescimento MoM% (destaque Black Friday), Top 10 categorias com tooltip de peso de frete e participação por meio de pagamento principal (`credit_card` 78,5%, `boleto` 18,0%, `voucher` 2,2%).

![Visão Executiva Comercial](docs/assets/01_visao_executiva.png)

### 2. Eficiência Logística e SLA
Taxa de atraso, prazo médio de entrega (`12,5 dias`), frete médio (`R$ 22,79` vs. SP `R$ 17,34`), destaque do gargalo de escala no RJ (`12,11%`), ranking dos Top 10 estados em atraso, dispersão prazo × SLA e tabela detalhada das 27 UFs.

![Eficiência Logística e SLA](docs/assets/02_logistica_sla.png)

### 3. Satisfação, Retenção & Pareto
Impacto direto do atraso nas notas 1–2 vs. nota 5, análise de retenção e receita recorrente e **Curva de Pareto de Vendedores** agrupada em decis (`Top 10%` a `90%–100%`) com linha de corte em 80% do GMV.

![Satisfação, Retenção e Pareto](docs/assets/03_satisfacao_pareto.png)

---

## Arquitetura de Dados & Star Schema

Pipeline ELT estruturado no **PostgreSQL 17**:

```text
9 CSVs (Kaggle Olist)
        │  (\copy / carga fiel)
        ▼
  Schema: raw         ──►  Auditoria SQL (5 blocos: unicidade, chaves órfãs, nulos,
  (9 tabelas s/ PK/FK)     anomalias temporais, pagamentos e teste de fan-out)
        │
        │  (CTEs + Window Functions | DEC-004 a DEC-008)
        ▼
  Schema: analytics   ──►  Validação SQL (6 perguntas de negócio / números-verdade)
  (Star Schema)
        │  (Import Mode)
        ▼
  Power BI Desktop    ──►  Camada semântica DAX (_Medidas) + 3 páginas executivas
```

### Modelagem Dimensional (`analytics`)

As duas tabelas fato possuem **granularidades distintas** e **não se relacionam diretamente** entre si, eliminando risco de *fan-out* e caminhos ambíguos de filtro (**DEC-007**):

* **`fct_orders`** (1 linha por `order_id` — `99.441` linhas): status, datas, métricas de SLA, sequência de compra do cliente, itens/pagamentos pré-agregados e review deduplicado.
* **`fct_order_items`** (1 linha por `(order_id, order_item_id)` — `112.650` linhas): granularidade de produto e vendedor para análise de categorias, frete por item e Pareto de sellers.
* **Dimensões compartilhadas:** `dim_date` (`1.096` dias, `2016–2018`, marcada como Tabela de Datas) e `dim_customers` (`96.096` clientes únicos por `customer_unique_id`, com centroide de CEP).
* **Dimensões exclusivas de item:** `dim_products` (`32.951` produtos) e `dim_sellers` (`3.095` vendedores, com centroide de CEP).
* **Tabelas desconectadas (suporte DAX):** `_Medidas`, `Aux_Retencao` e `Aux_Pareto_Decil`.

![Star Schema no Power BI](docs/assets/04_star_schema.png)

---

## Reconciliação `raw` vs. `analytics` (Prova Real)

Todas as transformações da camada `analytics` foram auditadas contra a camada `raw` com divergência zerada:

| Check de Reconciliação | `raw` | `analytics` | Diferença |
| :--- | ---: | ---: | ---: |
| Contagem de Pedidos | 99.441 | 99.441 | **0** |
| Contagem de Itens | 112.650 | 112.650 | **0** |
| GMV Total (`fct_orders` vs. `raw`) | R$ 15.843.553,24 | R$ 15.843.553,24 | **0,00** |
| GMV Total (`fct_order_items` vs. `raw`) | R$ 15.843.553,24 | R$ 15.843.553,24 | **0,00** |
| Total Pagamentos (`fct_orders` vs. `raw`) | R$ 16.008.872,12 | R$ 16.008.872,12 | **0,00** |

---

## Decisões Técnicas e Regras de Negócio (ADR)

O histórico completo está em [`docs/decisions_log.md`](docs/decisions_log.md). Principais pontos:

| ID | Decisão | Problema resolvido / Impacto |
| :--- | :--- | :--- |
| **DEC-001** | CSVs brutos fora do Git (`.gitignore`) | Separa código de dados pesados, mantendo apenas `data/raw/.gitkeep`. |
| **DEC-002** | Separação em schemas `raw` e `analytics` | Preserva dados brutos imutáveis e isola o modelo analítico consumido pelo BI. |
| **DEC-003** | `raw` sem constraints, CEPs como `TEXT` e carga via `\copy` | Preserva zeros à esquerda (ex.: `09790`) e evita truncamentos; corrigiu parada silenciosa do importador gráfico do DBeaver em `70.000` linhas de `order_reviews` (recarregado integralmente com `99.224` linhas). |
| **DEC-004** | Receita válida = `delivered` (`order_items` oficial) | Exclui cancelados/indisponíveis e documenta divergência residual de `R$ 2.870,39` entre itens e pagamentos nos mesmos pedidos. |
| **DEC-005** | Flag `is_complete_period` (`2017-01` a `2018-08`) | Evita quedas artificiais em séries MoM causadas por 2016 (`329` pedidos) e Set–Out/2018 (`20` pedidos), sem excluir linhas da base. |
| **DEC-006** | SLA via cast `::DATE` + flag `has_date_anomaly` | Corrige o erro de comparar data estimada zerada em `00:00:00`, trata `8` entregues sem data como `NULL` e sinaliza inversões intermediárias (`1.359` e `23` casos). |
| **DEC-007** | Arquitetura anti-*fan-out* (2 fatos + deduplicações) | Elimina inflação comprovada de **R$ 4,46 Mi (+28,16%)** em pagamentos e **R$ 723 mil (+4,56%)** em itens ao evitar `JOIN` direto; deduplica `551` reviews e agrega `1.000.163` linhas de `geolocation` em `19.015` CEPs. |
| **DEC-008** | Higienização de categorias e pagamentos anômalos | Converte `610` strings vazias (`''`) em `'nao_informado'`, preserva 2 categorias sem tradução (`portateis_cozinha_e_preparadores_de_alimentos` e `pc_gamer`), ignora `3` `'not_defined'` (`R$ 0,00`) e converte `2` cartões com `0` parcelas em `NULL`. |

---

## Stack e Estrutura do Repositório

* **Banco de Dados & SQL:** PostgreSQL 17, DBeaver, `psql` (`\copy`), CTEs e Window Functions (`ROW_NUMBER`, `LAG`, somas acumuladas)
* **Visualização & Modelagem:** Power BI Desktop, Star Schema, DAX (`CALCULATE`, `TIME INTELLIGENCE`, `TOPN`, `ALLSELECTED`, tabelas desconectadas para Pareto e Retenção)
* **Engenharia & Versionamento:** VS Code, Git/GitHub (Conventional Commits), ADR (`decisions_log.md`)

```text
olist-ecommerce-analytics/
├── data/raw/                     # 9 CSVs da Olist (ignorados no .gitignore)
├── docs/
│   ├── assets/                   # Capturas das 3 páginas e do Star Schema
│   └── decisions_log.md          # Registro ADR (DEC-001 a DEC-008)
├── powerbi/
│   └── olist_ecommerce_analytics.pbix
└── sql/
    ├── 00_setup/01_init_database.sql
    ├── 01_raw/01_create_raw_tables.sql
    ├── 02_audit/01_data_quality_audit.sql
    ├── 03_analytics/
    │   ├── 01_create_dimensions.sql
    │   └── 02_create_facts.sql
    └── 04_validation/01_business_questions.sql
```

---

## Como Reproduzir Localmente

1. **Clone o repositório:**
   ```bash
   git clone [https://github.com/SKDEV9/olist-ecommerce-analytics.git](https://github.com/SKDEV9/olist-ecommerce-analytics.git)
   cd olist-ecommerce-analytics
   ```
2. **Baixe o dataset** *Brazilian E-Commerce Public Dataset by Olist* no Kaggle e extraia os **9 arquivos CSV** intactos em `data/raw/`.
3. **Crie o banco e os schemas** executando `sql/00_setup/01_init_database.sql` no PostgreSQL (primeiro o `CREATE DATABASE` conectado em `postgres`, depois os `CREATE SCHEMA` conectado em `olist_ecommerce`).
4. **Execute os scripts SQL na ordem numerada:**
   1. `sql/01_raw/01_create_raw_tables.sql` e carregue os 9 CSVs (use `\copy` no `psql` especialmente para `raw.order_reviews`, evitando truncamento de comentários com quebras de linha).
   2. `sql/02_audit/01_data_quality_audit.sql` (opcional, para reproduzir os achados de qualidade).
   3. `sql/03_analytics/01_create_dimensions.sql` e `sql/03_analytics/02_create_facts.sql` (inclui validação de reconciliação).
   4. `sql/04_validation/01_business_questions.sql` (gera os números-verdade de negócio).
5. **Abra `powerbi/olist_ecommerce_analytics.pbix`** no Power BI Desktop, aponte a fonte PostgreSQL para `localhost:5432 / olist_ecommerce` e clique em **Atualizar**.

---

## Próximos Passos Possíveis

* **Análise de Cohort mensal** para investigar retenção nos primeiros 30, 60 e 90 dias após a 1ª compra.
* **Mapa coroplético por UF/CEP** usando as coordenadas `customer_lat/lng` e `seller_lat/lng` já preparadas em `dim_customers` e `dim_sellers`.
* **Automação de ingestão** em Python/SQL ou dbt com testes automatizados de qualidade de dados.