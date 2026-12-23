# Escalas NIBGC

Site estático (pasta `escalas/`) e banco no Supabase (conta da igreja, projeto Escalas NIBGC).

- `001_base.sql`: tabelas, permissões e funções. Nenhuma tabela é aberta: tudo passa pelas funções, que conferem quem está pedindo.
- `002_ministerio.sql`: ministério e funções iniciais.
- `convite.ts`: função de servidor `convite` (sem exigir JWT; ela mesma confere o convite). Cria a senha de quem foi convidado.
- `005_etapa2.sql`: equipes, reuniões, falta justificada e quem já viu.
- `006_avisos.sql`: notificações: aparelhos, regras de quando avisar.
- `avisos.ts` e `push.js`: função de servidor `avisos` (sem exigir JWT; ela mesma confere um segredo que só o banco tem).
- `007_agenda.sql`: chama a função a cada 5 minutos.
- `008_lembretes.sql`: lembretes 7 e 3 dias antes.
- `009_caixa.sql`: área de notificações dentro do app.

Nunca colocar aqui lista de pessoas, telefones, senhas ou a chave secreta.
