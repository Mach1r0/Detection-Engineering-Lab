# Arquitetura e critérios de entrega do Detection Engineering Lab

## Escopo e estado atual

O laboratório precisa transformar logs sintéticos de Linux em eventos pesquisáveis, reproduzir a transformação e medir três detecções até 20/12. O marco de 15/12 cobre normalização. O arquivo agents.md está vazio. O Compose define Vector 0.49.0 e OpenSearch 2.19.4 com volumes persistentes e API em loopback. O remap apenas acrescenta o campo lab. O workflow .github/workflows/ci.yml implementa os jobs validate e integration, com teste compartilhado em scripts/check_ingestion.sh. O Compose e a configuração/VRL passaram na validação. O teste local arquivo → Vector → OpenSearch passou com as imagens fixadas e conferiu a mensagem original e o campo lab. A execução hospedada do workflow no GitHub ainda precisa ocorrer após o push. O Dockerfile está vazio e o Compose usa imagens prontas.

## Fluxo proposto

```mermaid
flowchart LR
  G[Gerador com semente fixa] --> F[Arquivos sshd e auditd]
  F --> V[Vector file e remap]
  V --> R[(OpenSearch raw-*)]
  R --> P[Lote Python com validação OCSF]
  P --> O[(OpenSearch ocsf-*)]
  P --> Q[Rejeitados com motivo e referência ao bruto]
  S[Regras Sigma] --> C[Conversor pySigma]
  C --> D[Executor de consultas e correlação]
  O --> D
  D --> A[Alertas por regra e janela]
  A --> M[Avaliação por cenário]
  L[Rótulos esperados] --> M
```

Apenas o trecho Vector → raw está configurado. Para o volume do PDI, executar o normalizador sob demanda sobre um lote identificado permite repetir os testes sem operar outro serviço contínuo. Cada saída deve carregar referência às entradas. A avaliação recebe os rótulos separadamente para impedir que o detector use o nome da pasta benign/suspicious como sinal.

## Decisões tecnológicas

| Decisão | Adequação ao laboratório e limite |
|---|---|
| Vector para coleta e enriquecimento leve | O source file mantém checkpoints e o remap permite acrescentar origem e hora de coleta. VRL também consegue fazer parsing. Como auditd pode exigir várias linhas e o plano prevê módulos por classe, concentrar a normalização em Python mantém uma única implementação testável. O sink Elasticsearch oferece compatibilidade com OpenSearch. Validar o par de imagens fixado com um documento real. [File](https://vector.dev/docs/reference/configuration/sources/file/) · [Remap](https://vector.dev/docs/reference/configuration/transforms/remap/) · [Sink](https://vector.dev/docs/reference/configuration/sinks/elasticsearch/) |
| OpenSearch para brutos, eventos e consultas | A mesma instância atende busca por campo e agregação por IP e tempo. Arquivos locais bastariam para testes unitários, mas deixariam sem cobertura o comportamento real das consultas. Definir templates antes da ingestão, com IP do tipo ip, identificadores agregáveis, tempo compatível com epoch_millis e estratégia de busca para cmd_line. Um nó com heap de 512 MB é ponto de partida local. Medir com o dataset antes de assumir capacidade. [Mappings](https://docs.opensearch.org/latest/mappings/) |
| OCSF como contrato versionado | A versão adotada para o laboratório é 1.4.0. As três classes representam os comportamentos do plano e permitem testar regras sobre campos comuns. A lista de campos no plano é parcial. Gerar ou obter schema resolvido por classe, incluindo atributos herdados, guardar versão e checksum e validar offline na CI. [Schema versionado](https://github.com/ocsf/ocsf-schema/tree/1.4.0) |
| Sigma e pySigma para as consultas | Existe backend OpenSearch. Fixar as versões de pySigma e do backend e testar o formato de saída com a API que o executor chama. Escrever regras com nomes OCSF e traduzir apenas diferenças físicas documentadas no índice. Validar uma regra simples antes da correlação, cuja alternativa é uma agregação explícita. [Backend oficial](https://github.com/SigmaHQ/pySigma-backend-opensearch) |

## Critérios de aceite pendentes de execução

| Prioridade | Lacuna no plano | Evidência exigida |
|---|---|---|
| Até 15/12 | Contrato de origem e tempo | Preservar linha, host simulado, fonte e hora de ingestão. Fixar ano e fuso para syslog sem esses campos. Uma fixture com hora conhecida deve produzir o mesmo instante UTC em qualquer runner. |
| Até 15/12 | Semântica das três classes | sshd Accepted e Failed devem produzir Authentication 3002 com atividade Logon e resultados distintos. Um lançamento deve produzir Process Activity 1007. Uma criação confirmada deve produzir Account Change 3001 com ator e conta alvo distintos. Executar useradd por si só não comprova criação. Testar campos obrigatórios, enums e type_uid = class_uid × 100 + activity_id. |
| Até 15/12 | Composição dos registros auditd | Agrupar SYSCALL, EXECVE e PATH quando aplicável por host e identificador de evento audit. Testar registros intercalados, argumentos com espaços e grupo incompleto. Guardar motivo se não houver dados para um evento válido. |
| Até 15/12 | Replay, rejeição e perdas | Definir ID estável a partir da identidade da ocorrência e classe. Reexecutar o lote duas vezes deve preservar a contagem e manter eventos legítimos idênticos de ocorrências distintas. Conciliar entradas processadas e rejeitadas considerando grupos multilinha. |
| Até 15/12 | Identidade dos arquivos no Vector | A impressão digital atual usa uma linha. Criar dois arquivos com primeira linha igual e conteúdo subsequente distinto, reiniciar Vector e conferir ambos no índice. Ajustar a estratégia de identificação se houver perda. |
| Até 15/12 | Aceite de infraestrutura | Testar escrita por arquivo e leitura no índice, reinício com volumes e consulta por tipos. Dashboards é opcional pelo plano de corte. Definir retenção dos brutos pelo menos até o fim da avaliação e registrar tamanho do lote, disco usado e tempo de ingestão. Manter security off restrito ao ambiente local isolado. |
| Até 20/12 | Contrato de correlação e alertas | Fixar N, janela, campo de tempo do evento, chave de agrupamento e deduplicação. Cobrir N−1, N, IPs diferentes, borda temporal e execução repetida. Persistir regra, versão, IDs dos eventos e janela que produziram o alerta. |
| Até 20/12 | Métricas reproduzíveis | Manter os ≥50 eventos por classe do plano, incluir cenários positivos e negativos por regra e separar ajuste de avaliação. Para brute force, contar por cenário/janela, pois várias falhas produzem um alerta. Publicar TP/FP/FN/TN por regra, precisão, recall e F1 com política explícita para denominador zero. |

## Contratos para implementação

- **Tempo e proveniência.** Cada lote sintético terá um manifesto com ID, semente, host, arquivo, fonte, ano e fuso. Usar 2026 e UTC nas fixtures iniciais de sshd. Converter o instante do evento para milissegundos Unix em `time` e guardar o horário de ingestão no bruto. Usar a identidade do host simulado do manifesto ao correlacionar registros.
- **Identidade e replay.** Para arquivos imutáveis do lote, identificar cada linha por lote, caminho relativo e offset em bytes. Agrupar auditd por lote, host e identificador completo de audit (instante e serial). Ao terminar o lote, enviar grupos incompletos para rejeição com motivo e referências. Gerar o ID da saída por hash da classe e das referências de entrada ordenadas, usando uma serialização JSON estável. Gravar pelo mesmo ID no mesmo índice de destino em cada replay. O teste compara IDs, contagens e referências, inclusive para linhas iguais em offsets distintos.
- **Armazenamento.** Aplicar o template antes da primeira escrita OCSF. Mapear `time` como date com epoch_millis, `src_endpoint.ip` como ip, IDs OCSF como inteiros e nomes de usuário como keyword. Indexar `process.cmd_line` para busca textual e testar o padrão de correspondência da regra contra a consulta convertida. Manter os brutos até o aceite final e o teste de replay.
- **Correlação inicial.** Avaliar por IP de origem e tempo do evento. Na quinta falha em (t − 5 minutos, t], abrir um alerta com as referências das falhas. Suprimir novas emissões para o mesmo IP enquanto a contagem permanecer acima ou igual ao limiar. Reprocessar em ordem de tempo com desempate pelo ID. Deduplicar pelo ID da regra, versão, IP e evento que cruzou o limiar. Cinco falhas em IPs distintos devem produzir zero alertas.
- **Avaliação.** A unidade é o par regra/cenário isolado. Uma ou mais emissões contam como uma previsão positiva; medir duplicatas separadamente. Um cenário positivo sem alerta é FN, um negativo com alerta é FP. Ajustar regras em uma partição e medir na outra, com sementes e IDs registrados. Para precisão, recall ou F1 com denominador zero, publicar “indefinido” e os contadores. Bloquear a entrega se um caso de regressão com resultado esperado falhar.

## Esteira de CI/CD

Usar GitHub Actions se o repositório for hospedado no GitHub. O runner Linux precisa de Docker com Compose, espaço para as imagens, memória para o OpenSearch, vm.max_map_count de pelo menos 262144 e acesso às dependências versionadas. Adicionar Python e dependências travadas quando os módulos entrarem. Usar dados sintéticos e token somente de leitura nos testes.

| Gatilho | Etapa | Condição de aprovação |
|---|---|---|
| PR e push na branch principal | Configuração | Rodar docker compose config com Docker/Docker-compose.yml e vector validate --no-environment dentro da imagem fixada. |
| Mesmo gatilho | Testes unitários | Assim que houver normalizadores, validar fixtures positivas e malformadas contra o schema fixado. Após implementar as regras, testar conversão e resultados esperados. |
| Após validação | Integração | Em ambiente descartável, subir o Compose, escrever evento com marcador único, consultar raw-* com prazo limite e comparar mensagem e origem. Estender o teste até ocsf-* e alertas conforme as etapas existirem. Coletar logs na falha e sempre encerrar o ambiente de teste. |
| Tag de entrega aprovada | Entrega contínua do laboratório | Reexecutar os testes do commit da tag e empacotar configurações, versões, mapeamentos, instruções e relatório correspondente ao marco. Verificar reprodução em ambiente limpo e ausência de conteúdo interno antes de publicar. O destino proposto é uma release do repositório. Um deploy em servidor exigiria definir ambiente e credenciais. |
| Nova versão com regressão | Recuperação | Selecionar a tag aprovada anterior e reprocessar os brutos em índice separado. Comparar contagens, schema e resultados de detecção antes de trocar o índice de leitura. |

A primeira entrega executável da esteira contém validação de configuração e teste arquivo → raw. Os jobs de normalização, detecção e entrega serão adicionados conforme os módulos forem implementados. O primeiro corte vertical de normalização usa uma falha SSH e verifica o mesmo evento desde a linha original até a classe 3002. Só então repetir para os registros compostos do auditd. [Validação do Vector](https://vector.dev/docs/administration/validating/) · [GitHub Actions](https://docs.github.com/en/actions)
