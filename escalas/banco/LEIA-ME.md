# Escalas NIBGC

Site estático (pasta `escalas/`) e banco no Supabase (conta da igreja, projeto Escalas NIBGC).

- `001_base.sql`: tabelas, permissões e funções. Nenhuma tabela é aberta: tudo passa pelas funções, que conferem quem está pedindo.
- `002_ministerio.sql`: ministério e funções iniciais.
- `convite.ts`: função de servidor `convite` (sem exigir JWT; ela mesma confere o convite). Cria a senha de quem foi convidado.

Nunca colocar aqui lista de pessoas, telefones, senhas ou a chave secreta.
