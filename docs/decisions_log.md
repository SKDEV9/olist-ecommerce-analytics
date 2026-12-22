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