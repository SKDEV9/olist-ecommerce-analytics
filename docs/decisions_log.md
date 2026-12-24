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