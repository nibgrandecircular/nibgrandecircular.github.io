# Kids NIBGC

Sistema provisório das programações infantis, feito para migrar depois ao sistema geral da igreja.

- Site estático (HTML, CSS e JavaScript, sem framework): pasta `kids/`. Publicado em https://kids-nibgc.pages.dev (Cloudflare Pages, envio manual de um zip com os arquivos da pasta, sem `banco/`). O endereço é próprio para não dividir o navegador com os outros sites da igreja.
- Banco: PostgreSQL (Supabase). `001_base.sql` cria tabelas, regras e funções.
- Nenhuma tabela é aberta. O site só chama as funções `k_*`, e cada uma confere quem está pedindo (`app.eu`, `app.exige`).
- `convite.ts`: função de servidor `convite`, que cria a senha de quem foi convidado.
- Migração: `k_exportar()` devolve todos os dados em JSON (botão "Baixar cópia" do administrador).
- Regra de sala: idade em 31 de março do ano (`app.sala_idade`). A exceção do administrador vale até o fim do ano.
- Testes em `testes/`, com PostgreSQL local e um servidor que imita o Supabase.

Antes de usar com crianças reais: termo revisado por advogado (`app.versao_termo`), plano com cópia diária, tirar crianças de teste e ter cópia diária testada.

Nunca colocar aqui nomes, telefones, senhas ou a chave secreta.
