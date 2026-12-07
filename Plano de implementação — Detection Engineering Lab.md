# Plano de implementação — Detection Engineering Lab

Projeto prático do PDI de Engenharia de Detecção · Prazo final: 20/12 (13 dias) · Marco intermediário: 15/12 (normalização)

## Visão geral por fase

| Fase | Datas | Entregável | Critério de pronto |
| --- | --- | --- | --- |
| 1. Infra | 07–08/12 | `docker-compose.yml` com OpenSearch e Vector (Dashboards opcional) | Sobem com `docker compose up`; índice recebe um evento de teste |
| 2. Coleta | 09–10/12 | Geradores de log + `vector.yaml` | Logs de sshd e auditd chegando ao OpenSearch (formato bruto) |
| 3. Normalização | 11–12/12 | 3 normalizadores OCSF | Eventos válidos para as classes 3002, 1007, 3001 |
| 4. Testes + docs | 13–14/12 | `test_normalization.py` + `event_mapping.md` | Testes passando; mapeamento documentado |
| 5. Entrega 1 | 15/12 | Atividade de normalização | Repositório + documentação enviados |
| 6. Detecção | 16–17/12 | 3 regras Sigma + motor | Regras convertidas e executando |
| 7. Validação | 18/12 | Dataset benigno/suspeito + `test_detections.py` | Matriz de confusão calculada |
| 8. Análise FP/FN | 19/12 | Ajuste das regras | Métricas documentadas |
| 9. Entrega final | 20/12 | README + `detection_validation.md` | PDI entregue |

## Fase 1 — Infra (07–08/12)

- Criar o repositório `detection-engineering-lab` com a estrutura proposta
- Compose: OpenSearch (single-node, security off em loopback) e Vector; Dashboards opcional
- Executar o [teste de ingestão por arquivo](Docker/README.md#conferir-a-ingestão-pelo-vector) e guardar a resposta da busca com o marcador da execução
- Atenção: `vm.max_map_count=262144` no host, senão o OpenSearch não sobe

## Fase 2 — Coleta (09–10/12)

- Escrever `simulation/` em Python para gerar logs sintéticos:
  - sshd (`Failed password`, `Accepted password`), benigno e brute force
  - auditd (`EXECVE`, `ADD_USER`/`useradd`), benigno e suspeito
- Vector: source `file`, depois `remap` (VRL) mínimo, depois sink OpenSearch (índice `raw-*`)
- Rascunhar em `reports/event_mapping.md` os campos de cada tipo de log

## Fase 3 — Normalização OCSF (11–12/12)

- Usar o schema OCSF 1.4.0 e registrar origem, checksum e classes resolvidas no repositório
- Um módulo por classe:

| Módulo | Classe | Campos mínimos |
| --- | --- | --- |
| `authentication.py` | 3002 | `status_id`, `user.name`, `src_endpoint.ip`, `time` |
| `process_activity.py` | 1007 | `process.cmd_line`, `process.file.path`, `actor.user.name` |
| `account_change.py` | 3001 | `activity_id`, `user.name`, `actor.user.name` |

- Parsing por regex/grok; incluir `metadata`, `category_uid` e `type_uid` para o evento ficar completo
- Saída para o índice `ocsf-*`

## Fase 4 — Testes e documentação (13–14/12)

- `test_normalization.py`: log bruto para evento esperado (parametrizado, cobrindo logs malformados)
- Validar os eventos contra o schema OCSF
- Fechar `event_mapping.md` com a tabela campo original → campo OCSF

## Marco de 15/12 e integração contínua

O aceite da entrega exige ingestão comprovada, exemplos válidos das três classes, rejeição explicada de entradas inválidas e replay do lote com os mesmos IDs e contagens. Guardar o commit testado, o resultado da CI e o mapeamento campo a campo. Uma configuração validada estaticamente cobre apenas a primeira verificação.

Em PR e push na branch principal, executar primeiro a validação de Compose e VRL e depois o teste arquivo → Vector → OpenSearch em ambiente descartável. Incluir os testes Python quando os normalizadores entrarem. Na tag de cada marco, entregar os artefatos do commit aprovado conforme a [arquitetura e os critérios de CI/CD](reports/arquitetura.md). Os jobs validate e integration estão implementados em .github/workflows/ci.yml. Os testes de normalização e detecção entram com os respectivos módulos.

## Fase 6 — Detecção (16–17/12)

- Regras Sigma em `rules/` usando campos OCSF (não os do log bruto)
- `converter.py`: pySigma + backend OpenSearch + pipeline customizado de mapeamento de campos Sigma → OCSF
- `detector.py`: executa as queries convertidas e emite alertas com tag ATT&CK
- `correlation.py`: brute force = N falhas do mesmo IP em uma janela de tempo (regra de correlação Sigma ou agregação no OpenSearch)

| Regra | ATT&CK | Lógica |
| --- | --- | --- |
| `ssh_brute_force` | T1110 | ≥ 5 falhas por IP em 5 minutos (valor inicial do laboratório) |
| `suspicious_shell` | T1059.004 | cmdline suspeita + contexto de usuário/processo |
| `account_creation` | T1136.001 | criação de conta fora do contexto esperado |

## Fases 7–8 — Validação (18–19/12)

- Dataset rotulado em `simulation/benign/` e `simulation/suspicious/` (≥ 50 eventos por classe, com rótulo esperado)
- `test_detections.py`: roda as regras, compara com os rótulos e calcula TP, FP, FN, TN, precisão, recall e F1
- Incluir casos de borda (usuário legítimo errando a senha 2 vezes; admin criando usuário em manutenção)
- Ajustar thresholds e filtros, registrando o antes e o depois

## Fase 9 — Fechamento (20/12)

- `detection_validation.md` com métricas reais (não os números fictícios do exemplo)
- README: arquitetura, como rodar, versão OCSF e limitações
- Revisar que nenhum conteúdo interno da Zerum entrou no repositório

## Riscos e plano de corte

| Risco | Mitigação |
| --- | --- |
| Mapeamento Sigma → OCSF no pySigma consumir tempo | Começar o pipeline de campos já na fase 6, com 1 regra; replicar nas outras |
| Correlação complicar | Fallback: agregação direta no OpenSearch em vez de correlação Sigma |
| Atraso até 15/12 | Cortar o Dashboards (não é obrigatório) e focar nos 3 normalizadores |
| Dados sintéticos pouco realistas | Basear os logs em exemplos reais de sshd/auditd, sanitizados |

## Aceite de 20/12

Executar as consultas sobre o índice com os tipos de campo previstos e comparar os alertas com rótulos reservados para avaliação. Registrar os resultados por regra, a versão do dataset e a tag da entrega. Aplicar os critérios de janela, deduplicação e cálculo de métricas da [arquitetura](reports/arquitetura.md#contratos-para-implementação).

## Primeiro dia (07/12)

1. Criar o repositório e a estrutura de pastas
2. Compose com OpenSearch + Vector
3. Fazer um evento passar pelo Vector e registrar o resultado. Para executar o Compose do repositório, usar `docker compose -f Docker/Docker-compose.yml up -d` na raiz.
