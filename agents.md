# Instruções para agentes

## Commits e pushes incrementais

- Ao realizar alterações solicitadas, criar commits incrementais por unidade lógica de trabalho, após executar as verificações pertinentes. Fazer push de cada incremento concluído para a branch de trabalho, respeitando instruções mais específicas do usuário na sessão.
- Usar Conventional Commits no formato `tipo(escopo opcional): descrição`, com tipos como `feat`, `fix`, `chore`, `docs`, `test`, `ci`, `refactor`, `perf`, `build` e `style`. Escolher o tipo que descreve a mudança e escrever uma descrição curta e clara.
- Usar a identidade Git configurada no ambiente. Não adicionar trailers `Co-authored-by`, assinaturas de assistentes ou atribuições automáticas a agentes nas mensagens de commit.
- Incluir no commit apenas os arquivos e trechos do incremento realizado. Preservar alterações preexistentes do usuário e evitar `git add .` quando houver mudanças de outras tarefas.
- Antes do push, conferir a branch, o remoto e o conteúdo dos commits. Se a branch ainda não tiver upstream, configurar o acompanhamento ao fazer o primeiro push.
- Não usar force push, reescrever commits publicados ou descartar alterações locais sem autorização explícita do usuário.
- Se verificações ou o push falharem, diagnosticar e corrigir o que estiver no escopo. Informar falhas de autenticação, permissão ou conflitos que impedirem a conclusão, sem declarar o push como realizado.
