# Infraestrutura do laboratório

Execute os comandos abaixo na raiz do repositório.

O Compose inicia OpenSearch 2.19.4 e Vector 0.49.0. A segurança do
OpenSearch está desativada para uso local e a porta 9200 fica vinculada
a `127.0.0.1`. O heap Java está configurado em 512 MB; o Docker precisa
de memória adicional para os demais componentes.

  ## Pré-requisitos

- Docker Engine com Docker Compose e acesso ao daemon.
- `vm.max_map_count` de pelo menos `262144`. Confira com:

```bash
sysctl vm.max_map_count
```

Se o valor for menor, ajuste no host:

```bash
sudo sysctl -w vm.max_map_count=262144
```

## Subir os serviços

```bash
docker compose -f Docker/Docker-compose.yml config --quiet
docker compose -f Docker/Docker-compose.yml up -d
docker compose -f Docker/Docker-compose.yml ps
curl --fail 'http://localhost:9200/_cluster/health?pretty'
```

O Vector inicia após o OpenSearch passar na verificação de saúde.
Ele lê arquivos `*.log` em `simulation/`, incluindo subpastas, preserva
a mensagem bruta e envia os eventos para índices `raw-AAAA.MM.DD`.
Os volumes persistem os dados do OpenSearch e os checkpoints de leitura
do Vector entre reinícios.

## Conferir a ingestão pelo Vector

Com os serviços ativos, execute em Bash na raiz do projeto. O teste cria um arquivo por execução, espera até 60 tentativas e verifica a mensagem completa e o campo adicionado pelo remap. Requer curl e jq.

```bash
(
  set -eu
  mkdir -p simulation
  marker="lab$(cat /proc/sys/kernel/random/uuid | tr -d '-')"
  message="Dec  7 12:00:00 lab sshd[1234]: Failed password for $marker from 192.0.2.10 port 50000 ssh2"
  printf '%s\n' "$message" > "simulation/$marker.log"
  for attempt in {1..60}; do
    if curl -fsS --max-time 3 "http://localhost:9200/raw-*/_search?q=message:$marker" |
      jq -e --arg msg "$message" 'any(.hits.hits[]; ._source.message == $msg and ._source.lab == "detection-engineering-lab")'; then
      exit 0
    fi
    sleep 1
  done
  docker compose -f Docker/Docker-compose.yml logs --tail=100 opensearch vector
  exit 1
)
```

Guardar o marcador (nome do arquivo gerado) e a resposta da consulta como evidência. Em ambiente de teste descartável, acrescentar dois arquivos com primeira linha igual e marcadores diferentes na segunda. Verificar ambos, reiniciar o Vector com o volume de checkpoints, acrescentar outra linha e comprovar que cada marcador aparece uma única vez. Este caso cobre o risco de colisão com a configuração atual de fingerprint.

## Diagnóstico e parada

```bash
docker compose -f Docker/Docker-compose.yml logs --tail=100 opensearch vector
docker compose -f Docker/Docker-compose.yml down
```

O comando de parada preserva os volumes.

## Referências

- [OpenSearch com Docker](https://docs.opensearch.org/latest/install-and-configure/install-opensearch/docker/)
- [Sink Elasticsearch do Vector e compatibilidade com OpenSearch](https://vector.dev/docs/reference/configuration/sinks/elasticsearch/)

## Integração contínua

O workflow `../.github/workflows/ci.yml` executa `validate` em pull requests,
push na `main` e acionamento manual. Após sua aprovação, `integration`
sobe os serviços e executa o teste de ingestão. Os jobs usam a mesma
configuração e imagem do laboratório, projetos Compose isolados e limpeza
dos volumes de teste ao terminar. Na falha, os diagnósticos ficam disponíveis
como artefatos por sete dias.

Com os serviços locais ativos, execute o mesmo teste na raiz do projeto.
Ele requer Bash, curl e jq e deixa o arquivo de log com marcador único
em `simulation/` e evidências em `artifacts/`.

```bash
bash scripts/check_ingestion.sh
```

O prazo de busca é de 60 segundos, com limite de três segundos por requisição.
O teste exige igualdade da mensagem e do campo `lab`. A ativação como
verificações obrigatórias de merge depende das regras da branch no GitHub.
