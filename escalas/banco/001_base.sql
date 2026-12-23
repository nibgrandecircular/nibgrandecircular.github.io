-- Escalas NIBGC: Etapa 1
create schema if not exists app;
revoke all on schema app from public;

create table public.ministerios(
  id uuid primary key default gen_random_uuid(), nome text not null, criado_em timestamptz not null default now());

create table public.pessoas(
  id uuid primary key default gen_random_uuid(),
  nome text not null check (length(trim(nome)) between 2 and 80),
  whatsapp text check (whatsapp ~ '^[0-9]{10,13}$'),
  aniv_dia smallint check (aniv_dia between 1 and 31), aniv_mes smallint check (aniv_mes between 1 and 12),
  user_id uuid unique references auth.users(id) on delete set null,
  termo_em timestamptz, exclusao_pedida_em timestamptz, criado_em timestamptz not null default now());

create table public.membros(
  ministerio_id uuid not null references public.ministerios(id) on delete cascade,
  pessoa_id uuid not null references public.pessoas(id) on delete cascade,
  perfil text not null default 'membro' check (perfil in ('lider','coordenador','membro')),
  p_escala boolean not null default false, p_registrar boolean not null default false,
  p_membros boolean not null default false, p_permissoes boolean not null default false,
  ativo boolean not null default true,
  primary key (ministerio_id, pessoa_id));
create index on public.membros(pessoa_id);

create table public.funcoes(
  id uuid primary key default gen_random_uuid(),
  ministerio_id uuid not null references public.ministerios(id) on delete cascade,
  nome text not null check (length(trim(nome)) between 1 and 60), ordem int not null default 0, ativo boolean not null default true);
create index on public.funcoes(ministerio_id);

create table public.membro_funcoes(
  pessoa_id uuid not null references public.pessoas(id) on delete cascade,
  funcao_id uuid not null references public.funcoes(id) on delete cascade,
  primary key (pessoa_id, funcao_id));
create index on public.membro_funcoes(funcao_id);

-- data e hora são sempre o relógio de Manaus, sem conversão de fuso
create table public.escalas(
  id uuid primary key default gen_random_uuid(),
  ministerio_id uuid not null references public.ministerios(id) on delete cascade,
  titulo text not null check (length(trim(titulo)) between 1 and 80),
  tipo text not null default 'culto' check (tipo in ('culto','semanal')),
  data date not null, data_fim date, hora time, chegada time,
  obs text not null default '' check (length(obs) <= 1000),
  status text not null default 'rascunho' check (status in ('rascunho','publicada')),
  versao int not null default 1, excluida_em timestamptz, criado_em timestamptz not null default now(),
  check (tipo = 'semanal' or hora is not null), check (data_fim is null or data_fim >= data));
create index on public.escalas(ministerio_id, data);

create table public.escala_itens(
  id uuid primary key default gen_random_uuid(),
  escala_id uuid not null references public.escalas(id) on delete cascade,
  funcao_id uuid not null references public.funcoes(id),
  pessoa_id uuid references public.pessoas(id) on delete set null,
  ordem int not null default 0,
  situacao text check (situacao in ('presente','faltou','substituido')),
  substituto_id uuid references public.pessoas(id) on delete set null,
  funcao_real_id uuid references public.funcoes(id),
  nota text not null default '' check (length(nota) <= 300));
create index on public.escala_itens(escala_id);
create index on public.escala_itens(pessoa_id);
create index on public.escala_itens(substituto_id);
create index on public.escala_itens(funcao_id);
create index on public.escala_itens(funcao_real_id);

create table public.indisponibilidades(
  id uuid primary key default gen_random_uuid(),
  pessoa_id uuid not null references public.pessoas(id) on delete cascade,
  inicio date not null, fim date not null, periodo text not null default 'dia' check (periodo in ('dia','manha','tarde','noite')),
  toda_semana boolean not null default false, motivo text not null default '' check (length(motivo) <= 200),
  check (fim >= inicio and fim <= inicio + 400));
create index on public.indisponibilidades(pessoa_id);

create table public.historico(
  id bigint generated always as identity primary key,
  ministerio_id uuid not null references public.ministerios(id) on delete cascade,
  escala_id uuid references public.escalas(id) on delete cascade,
  autor_id uuid references public.pessoas(id) on delete set null, texto text not null, em timestamptz not null default now());
create index on public.historico(escala_id);
create index on public.historico(ministerio_id);
create index on public.historico(autor_id);

create table app.links(pessoa_id uuid primary key references public.pessoas(id) on delete cascade, token text not null unique, criado_em timestamptz not null default now());
create table app.convites(hash bytea primary key, pessoa_id uuid not null references public.pessoas(id) on delete cascade, expira_em timestamptz not null, usado_em timestamptz);
create index on app.convites(pessoa_id);

-- Ninguém lê nem grava direto nas tabelas: tudo passa pelas funções abaixo, que conferem a permissão.
do $$ declare t text; begin
  foreach t in array array['ministerios','pessoas','membros','funcoes','membro_funcoes','escalas','escala_itens','indisponibilidades','historico'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
  end loop; end $$;
alter table app.links enable row level security;
alter table app.convites enable row level security;

create function app.token() returns text language sql volatile set search_path='' as
$$ select replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '') $$;

create function app.hoje() returns date language sql stable set search_path='' as
$$ select (now() at time zone 'America/Manaus')::date $$;

-- quem está pedindo: login com senha, ou link pessoal
create function app.quem(t text) returns uuid language sql stable security definer set search_path='' as
$$ select coalesce((select p.id from public.pessoas p where p.user_id = auth.uid()),
   (select l.pessoa_id from app.links l where t is not null and length(t) = 64 and l.token = t)) $$;

-- permissão só vale com login e senha; o link pessoal nunca dá permissão de líder
create function app.pode(m uuid, o text) returns boolean language sql stable security definer set search_path='' as
$$ select exists(select 1 from public.membros x join public.pessoas p on p.id = x.pessoa_id
   where p.user_id = auth.uid() and x.ministerio_id = m and x.ativo and case o
     when 'escala' then x.p_escala when 'registrar' then x.p_registrar when 'membros' then x.p_membros
     when 'permissoes' then x.p_permissoes when 'algum' then x.p_escala or x.p_registrar or x.p_membros or x.p_permissoes else false end) $$;

create function app.exige(m uuid, o text) returns void language plpgsql stable security definer set search_path='' as
$$ begin if not coalesce(app.pode(m, o), false) then raise exception 'sem_permissao' using errcode = '42501'; end if; end $$;

create function app.log(m uuid, e uuid, x text) returns void language sql volatile security definer set search_path='' as
$$ insert into public.historico(ministerio_id, escala_id, autor_id, texto) values (m, e, app.quem(null), x) $$;

create function app.nome(p uuid) returns text language sql stable security definer set search_path='' as
$$ select coalesce((select nome from public.pessoas where id = p), 'vaga aberta') $$;

create function public.estado(t text default null, m uuid default null) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare eu uuid := app.quem(t); mm uuid; lid boolean; reg boolean; mem boolean; r jsonb;
begin
  if eu is null then raise exception 'sem_acesso' using errcode = '28000'; end if;
  select x.ministerio_id into mm from public.membros x join public.ministerios i on i.id = x.ministerio_id
    where x.pessoa_id = eu and x.ativo and (m is null or x.ministerio_id = m) order by i.criado_em limit 1;
  if mm is null then raise exception 'sem_acesso' using errcode = '28000'; end if;
  lid := app.pode(mm,'escala'); reg := app.pode(mm,'registrar'); mem := app.pode(mm,'membros');
  select jsonb_build_object(
    'hoje', app.hoje(), 'com_login', auth.uid() is not null,
    'eu', (select jsonb_build_object('id',p.id,'nome',p.nome,'termo',p.termo_em is not null,'exclusao',p.exclusao_pedida_em is not null) from public.pessoas p where p.id = eu),
    'pode', jsonb_build_object('escala',lid,'registrar',reg,'membros',mem,'permissoes',app.pode(mm,'permissoes')),
    'ministerio', (select jsonb_build_object('id',i.id,'nome',i.nome) from public.ministerios i where i.id = mm),
    'ministerios', (select jsonb_agg(jsonb_build_object('id',i.id,'nome',i.nome) order by i.criado_em) from public.ministerios i join public.membros x on x.ministerio_id=i.id where x.pessoa_id = eu and x.ativo),
    'funcoes', coalesce((select jsonb_agg(jsonb_build_object('id',f.id,'nome',f.nome,'ativo',f.ativo) order by f.ordem, f.nome) from public.funcoes f where f.ministerio_id = mm),'[]'),
    'pessoas', coalesce((select jsonb_agg(jsonb_build_object('id',p.id,'nome',p.nome,'dia',p.aniv_dia,'mes',p.aniv_mes,'ativo',x.ativo)
        || case when lid or mem then jsonb_build_object('whatsapp',p.whatsapp,'perfil',x.perfil,'login',p.user_id is not null,'exclusao',p.exclusao_pedida_em is not null,
             'perms',jsonb_build_object('escala',x.p_escala,'registrar',x.p_registrar,'membros',x.p_membros,'permissoes',x.p_permissoes),
             'funcoes',coalesce((select jsonb_agg(mf.funcao_id) from public.membro_funcoes mf join public.funcoes f on f.id=mf.funcao_id where mf.pessoa_id=p.id and f.ministerio_id=mm),'[]')) else '{}' end
        order by p.nome) from public.pessoas p join public.membros x on x.pessoa_id = p.id where x.ministerio_id = mm),'[]'),
    'escalas', coalesce((select jsonb_agg(jsonb_build_object('id',e.id,'titulo',e.titulo,'tipo',e.tipo,'data',e.data,'data_fim',e.data_fim,'hora',to_char(e.hora,'HH24:MI'),'chegada',to_char(e.chegada,'HH24:MI'),
          'obs',e.obs,'status',e.status,'versao',e.versao,'itens',coalesce((select jsonb_agg(jsonb_build_object('id',i.id,'funcao',i.funcao_id,'pessoa',i.pessoa_id,'substituto',i.substituto_id,'funcao_real',i.funcao_real_id)
              || case when lid or reg then jsonb_build_object('situacao',i.situacao,'nota',i.nota) else '{}' end order by i.ordem) from public.escala_itens i where i.escala_id=e.id),'[]')) order by e.data, e.hora nulls first, e.titulo)
        from public.escalas e where e.ministerio_id = mm and e.excluida_em is null and (lid or e.status='publicada') and e.data between app.hoje()-400 and app.hoje()+370),'[]'),
    'indisponibilidades', coalesce((select jsonb_agg(jsonb_build_object('id',d.id,'pessoa',d.pessoa_id,'inicio',d.inicio,'fim',d.fim,'periodo',d.periodo,'toda_semana',d.toda_semana,'motivo',d.motivo) order by d.inicio)
        from public.indisponibilidades d where d.fim >= app.hoje()-60 and (d.pessoa_id = eu or (lid and exists(select 1 from public.membros x where x.pessoa_id=d.pessoa_id and x.ministerio_id=mm)))),'[]')
  ) into r;
  return r;
end $$;

create function public.salvar_escala(p jsonb) returns uuid language plpgsql volatile security definer set search_path='' as $$
declare m uuid; e public.escalas; v_id uuid := (p->>'id')::uuid; it jsonb; n int := 0; ant public.escala_itens; ate date; d date; nova uuid; k int := 0;
begin
  if v_id is not null then
    select * into e from public.escalas where id = v_id and excluida_em is null for update;
    if not found then raise exception 'nao_encontrada'; end if;
    m := e.ministerio_id; perform app.exige(m,'escala');
    if e.versao <> (p->>'versao')::int then raise exception 'mudou'; end if;
  else m := (p->>'ministerio')::uuid; perform app.exige(m,'escala'); end if;
  if jsonb_array_length(coalesce(p->'itens','[]')) > 80 then raise exception 'muitos_itens'; end if;
  for it in select * from jsonb_array_elements(coalesce(p->'itens','[]')) loop
    if not exists(select 1 from public.funcoes f where f.id=(it->>'funcao')::uuid and f.ministerio_id=m) then raise exception 'funcao_invalida'; end if;
    if it->>'pessoa' is not null and not exists(select 1 from public.membros x where x.pessoa_id=(it->>'pessoa')::uuid and x.ministerio_id=m) then raise exception 'pessoa_invalida'; end if;
  end loop;
  if v_id is null then
    insert into public.escalas(ministerio_id,titulo,tipo,data,data_fim,hora,chegada,obs,status)
    values (m,trim(p->>'titulo'),coalesce(p->>'tipo','culto'),(p->>'data')::date,nullif(p->>'data_fim','')::date,nullif(p->>'hora','')::time,nullif(p->>'chegada','')::time,coalesce(p->>'obs',''),coalesce(p->>'status','rascunho')) returning id into v_id;
    perform app.log(m,v_id,'criou a escala');
  else
    update public.escalas set titulo=trim(p->>'titulo'),tipo=coalesce(p->>'tipo','culto'),data=(p->>'data')::date,data_fim=nullif(p->>'data_fim','')::date,hora=nullif(p->>'hora','')::time,
      chegada=nullif(p->>'chegada','')::time,obs=coalesce(p->>'obs',''),status=coalesce(p->>'status','rascunho'),versao=versao+1 where id=v_id;
    if e.status <> p->>'status' then perform app.log(m,v_id,case p->>'status' when 'publicada' then 'publicou a escala' else 'voltou para rascunho' end); end if;
    if (e.data,e.hora,e.titulo) is distinct from ((p->>'data')::date,nullif(p->>'hora','')::time,trim(p->>'titulo')) then perform app.log(m,v_id,'mudou o título, a data ou a hora'); end if;
    delete from public.escala_itens i where i.escala_id=v_id and not exists(select 1 from jsonb_array_elements(coalesce(p->'itens','[]')) x where (x->>'id')::uuid = i.id);
  end if;
  for it in select * from jsonb_array_elements(coalesce(p->'itens','[]')) loop
    n := n+1; ant := null;
    if it->>'id' is not null then select * into ant from public.escala_itens where id=(it->>'id')::uuid and escala_id=v_id; end if;
    if ant.id is null then
      insert into public.escala_itens(escala_id,funcao_id,pessoa_id,ordem) values (v_id,(it->>'funcao')::uuid,(it->>'pessoa')::uuid,n);
    elsif ant.pessoa_id is distinct from (it->>'pessoa')::uuid then
      perform app.log(m,v_id,'trocou '||app.nome(ant.pessoa_id)||' por '||app.nome((it->>'pessoa')::uuid));
      update public.escala_itens set funcao_id=(it->>'funcao')::uuid,pessoa_id=(it->>'pessoa')::uuid,ordem=n,situacao=null,substituto_id=null,funcao_real_id=null,nota='' where id=ant.id;
    else update public.escala_itens set funcao_id=(it->>'funcao')::uuid,ordem=n where id=ant.id; end if;
  end loop;
  ate := nullif(p->>'repetir_ate','')::date;
  if p->>'id' is null and ate is not null then
    d := (p->>'data')::date + 7;
    while d <= ate and k < 52 loop
      insert into public.escalas(ministerio_id,titulo,tipo,data,data_fim,hora,chegada,obs,status)
        select ministerio_id,titulo,tipo,d,data_fim+(d-data),hora,chegada,obs,'rascunho' from public.escalas where id=v_id returning id into nova;
      insert into public.escala_itens(escala_id,funcao_id,pessoa_id,ordem)
        select nova,funcao_id,case when (p->>'repetir_pessoas')::boolean then pessoa_id end,ordem from public.escala_itens where escala_id=v_id;
      perform app.log(m,nova,'criou a escala por repetição'); d := d+7; k := k+1;
    end loop;
  end if;
  return v_id;
end $$;

create function public.escalar(e uuid, f uuid, item uuid, quem uuid) returns void language plpgsql volatile security definer set search_path='' as $$
declare m uuid; a uuid; begin
  select ministerio_id into m from public.escalas where id=e and excluida_em is null; perform app.exige(m,'escala');
  if not exists(select 1 from public.funcoes where id=f and ministerio_id=m) then raise exception 'funcao_invalida'; end if;
  if quem is not null and not exists(select 1 from public.membros where pessoa_id=quem and ministerio_id=m) then raise exception 'pessoa_invalida'; end if;
  if item is null then insert into public.escala_itens(escala_id,funcao_id,pessoa_id,ordem) values (e,f,quem,(select coalesce(max(ordem),0)+1 from public.escala_itens where escala_id=e));
    perform app.log(m,e,'escalou '||app.nome(quem));
  else
    select pessoa_id into a from public.escala_itens where id=item and escala_id=e; if not found then raise exception 'mudou'; end if;
    update public.escala_itens set pessoa_id=quem,situacao=null,substituto_id=null,funcao_real_id=null,nota='' where id=item;
    perform app.log(m,e,'trocou '||app.nome(a)||' por '||app.nome(quem));
  end if;
  update public.escalas set versao=versao+1 where id=e;
end $$;

create function public.excluir_escala(e uuid, voltar boolean default false) returns void language plpgsql volatile security definer set search_path='' as $$
declare m uuid; begin select ministerio_id into m from public.escalas where id=e; perform app.exige(m,'escala');
  update public.escalas set excluida_em = case when voltar then null else now() end, versao=versao+1 where id=e;
  perform app.log(m,e,case when voltar then 'recuperou a escala' else 'apagou a escala' end); end $$;

create function public.registrar(item uuid, sit text, subst uuid, freal uuid, obs text) returns void language plpgsql volatile security definer set search_path='' as $$
declare m uuid; e uuid; i public.escala_itens; x text; begin
  select * into i from public.escala_itens where id=item for update; select id,ministerio_id into e,m from public.escalas where id=i.escala_id and excluida_em is null;
  perform app.exige(m,'registrar');
  if i.pessoa_id is null then raise exception 'vaga_aberta'; end if;
  if sit = 'substituido' and subst is null then raise exception 'falta_substituto'; end if;
  if subst is not null and (subst = i.pessoa_id or not exists(select 1 from public.membros where pessoa_id=subst and ministerio_id=m)) then raise exception 'pessoa_invalida'; end if;
  if freal is not null and not exists(select 1 from public.funcoes where id=freal and ministerio_id=m) then raise exception 'funcao_invalida'; end if;
  update public.escala_itens set situacao=sit, substituto_id=case when sit in ('faltou','substituido') then subst end, funcao_real_id=nullif(freal,i.funcao_id), nota=coalesce(obs,'') where id=item;
  x := app.nome(i.pessoa_id)||case sit when 'presente' then ': presente' when 'faltou' then ': faltou' when 'substituido' then ': trocou' else ': registro limpo' end;
  if subst is not null and sit in ('faltou','substituido') then x := x||', no lugar entrou '||app.nome(subst); end if;
  if freal is not null and freal <> i.funcao_id then x := x||', serviu em '||(select nome from public.funcoes where id=freal); end if;
  perform app.log(m,e,x); update public.escalas set versao=versao+1 where id=e; end $$;

create function public.historico_escala(e uuid) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare m uuid; begin select ministerio_id into m from public.escalas where id=e; perform app.exige(m,'algum');
  return coalesce((select jsonb_agg(j) from (select jsonb_build_object('quem',app.nome(h.autor_id),'texto',h.texto,'em',to_char(h.em at time zone 'America/Manaus','DD/MM HH24:MI')) j from public.historico h where h.escala_id=e order by h.id desc limit 60) z),'[]'); end $$;

create function public.salvar_pessoa(m uuid, p jsonb) returns uuid language plpgsql volatile security definer set search_path='' as $$
declare v uuid := (p->>'id')::uuid; begin
  perform app.exige(m,'membros');
  if v is null then
    insert into public.pessoas(nome,whatsapp,aniv_dia,aniv_mes) values (trim(p->>'nome'),nullif(p->>'whatsapp',''),nullif(p->>'dia','')::smallint,nullif(p->>'mes','')::smallint) returning id into v;
    insert into public.membros(ministerio_id,pessoa_id) values (m,v);
    -- quem entra já nasce com todas as funções; depois é só desmarcar
    if jsonb_array_length(coalesce(p->'funcoes','[]')) = 0 then insert into public.membro_funcoes select v,f.id from public.funcoes f where f.ministerio_id=m; end if;
  else
    if not exists(select 1 from public.membros where ministerio_id=m and pessoa_id=v) then raise exception 'sem_permissao' using errcode='42501'; end if;
    update public.pessoas set nome=trim(p->>'nome'),whatsapp=nullif(p->>'whatsapp',''),aniv_dia=nullif(p->>'dia','')::smallint,aniv_mes=nullif(p->>'mes','')::smallint where id=v;
  end if;
  if p ? 'funcoes' and (p->>'id' is not null or jsonb_array_length(p->'funcoes') > 0) then
    delete from public.membro_funcoes mf using public.funcoes f where f.id=mf.funcao_id and f.ministerio_id=m and mf.pessoa_id=v;
    insert into public.membro_funcoes(pessoa_id,funcao_id) select distinct v,f.id from jsonb_array_elements_text(p->'funcoes') q join public.funcoes f on f.id=q::uuid and f.ministerio_id=m;
  end if;
  return v; end $$;

create function public.importar_pessoas(m uuid, lista jsonb) returns int language plpgsql volatile security definer set search_path='' as $$
declare x jsonb; n int := 0; begin perform app.exige(m,'membros');
  if jsonb_array_length(lista) > 300 then raise exception 'muitos_itens'; end if;
  for x in select * from jsonb_array_elements(lista) loop perform public.salvar_pessoa(m, x - 'id'); n := n+1; end loop; return n; end $$;

-- tira do ministério e apaga os dados pessoais; o histórico das escalas fica sem nome
create function public.remover_pessoa(m uuid, v uuid) returns void language plpgsql volatile security definer set search_path='' as $$
declare u uuid; begin perform app.exige(m,'membros');
  if v = app.quem(null) then raise exception 'voce_mesmo'; end if;
  if exists(select 1 from public.membros where ministerio_id=m and pessoa_id=v and (p_escala or p_registrar or p_membros or p_permissoes)) then perform app.exige(m,'permissoes'); end if;
  delete from public.membros where ministerio_id=m and pessoa_id=v; if not found then raise exception 'sem_permissao' using errcode='42501'; end if;
  if not exists(select 1 from public.membros where pessoa_id=v) then
    select user_id into u from public.pessoas where id=v;
    update public.historico set texto = replace(texto,(select nome from public.pessoas where id=v),'pessoa removida') where ministerio_id=m;
    delete from public.pessoas where id=v; if u is not null then delete from auth.users where id=u; end if;
  end if; end $$;

create function public.salvar_perfil(m uuid, v uuid, perfil_ text, perms jsonb) returns void language plpgsql volatile security definer set search_path='' as $$
begin perform app.exige(m,'permissoes'); perform pg_advisory_xact_lock(hashtext(m::text));
  update public.membros set perfil=perfil_,p_escala=(perms->>'escala')::boolean,p_registrar=(perms->>'registrar')::boolean,p_membros=(perms->>'membros')::boolean,p_permissoes=(perms->>'permissoes')::boolean where ministerio_id=m and pessoa_id=v;
  if not exists(select 1 from public.membros x join public.pessoas p on p.id=x.pessoa_id where x.ministerio_id=m and x.ativo and x.p_permissoes and p.user_id is not null) then raise exception 'ultimo_lider'; end if; end $$;

create function public.salvar_funcao(m uuid, f uuid, nome_ text, ativo_ boolean default true) returns uuid language plpgsql volatile security definer set search_path='' as $$
declare v uuid := f; begin perform app.exige(m,'membros');
  if f is null then insert into public.funcoes(ministerio_id,nome,ordem) values (m,trim(nome_),(select coalesce(max(ordem),0)+1 from public.funcoes where ministerio_id=m)) returning id into v;
    insert into public.membro_funcoes select x.pessoa_id,v from public.membros x where x.ministerio_id=m;
  else update public.funcoes set nome=trim(nome_),ativo=ativo_ where id=f and ministerio_id=m; end if; return v; end $$;

create function public.ordenar_funcoes(m uuid, ids uuid[]) returns void language plpgsql volatile security definer set search_path='' as $$
begin perform app.exige(m,'membros'); update public.funcoes f set ordem=array_position(ids,f.id) where f.ministerio_id=m and f.id=any(ids); end $$;

create function public.link_pessoal(m uuid, v uuid, novo boolean default false) returns text language plpgsql volatile security definer set search_path='' as $$
declare r text; begin
  if not (app.pode(m,'escala') or app.pode(m,'membros')) then raise exception 'sem_permissao' using errcode='42501'; end if;
  if not exists(select 1 from public.membros where ministerio_id=m and pessoa_id=v) then raise exception 'sem_permissao' using errcode='42501'; end if;
  if novo then delete from app.links where pessoa_id=v; end if;
  insert into app.links(pessoa_id,token) values (v,app.token()) on conflict (pessoa_id) do nothing;
  select token into r from app.links where pessoa_id=v; return r; end $$;

create function public.criar_convite(m uuid, v uuid) returns text language plpgsql volatile security definer set search_path='' as $$
declare r text := app.token(); begin perform app.exige(m,'permissoes');
  if not exists(select 1 from public.membros where ministerio_id=m and pessoa_id=v) then raise exception 'sem_permissao' using errcode='42501'; end if;
  delete from app.convites where pessoa_id=v and usado_em is null;
  insert into app.convites values (sha256(convert_to(r,'UTF8')),v,now()+interval '7 days',null); return r; end $$;

-- usadas só pelo servidor, ao criar a senha
create function public.srv_convite(t text) returns jsonb language sql stable security definer set search_path='' as
$$ select jsonb_build_object('pessoa',p.id,'nome',p.nome,'user',p.user_id) from app.convites c join public.pessoas p on p.id=c.pessoa_id where c.hash=sha256(convert_to(t,'UTF8')) and c.usado_em is null and c.expira_em>now() $$;
create function public.srv_usar_convite(t text, u uuid) returns boolean language plpgsql volatile security definer set search_path='' as $$
declare v uuid; begin update app.convites set usado_em=now() where hash=sha256(convert_to(t,'UTF8')) and usado_em is null and expira_em>now() returning pessoa_id into v;
  if v is null then return false; end if; update public.pessoas set user_id=u where id=v; return true; end $$;

create function public.salvar_indisponibilidade(t text, p jsonb) returns uuid language plpgsql volatile security definer set search_path='' as $$
declare eu uuid := app.quem(t); alvo uuid := coalesce((p->>'pessoa')::uuid, eu); v uuid; begin
  if eu is null then raise exception 'sem_acesso' using errcode='28000'; end if;
  if alvo <> eu and not exists(select 1 from public.membros x where x.pessoa_id=alvo and app.pode(x.ministerio_id,'escala')) then raise exception 'sem_permissao' using errcode='42501'; end if;
  if (select count(*) from public.indisponibilidades where pessoa_id=alvo) >= 200 then raise exception 'muitos_itens'; end if;
  insert into public.indisponibilidades(pessoa_id,inicio,fim,periodo,toda_semana,motivo) values (alvo,(p->>'inicio')::date,(p->>'fim')::date,coalesce(p->>'periodo','dia'),coalesce((p->>'toda_semana')::boolean,false),coalesce(p->>'motivo','')) returning id into v; return v; end $$;

create function public.apagar_indisponibilidade(t text, v uuid) returns void language plpgsql volatile security definer set search_path='' as $$
declare eu uuid := app.quem(t); begin
  delete from public.indisponibilidades d where d.id=v and (d.pessoa_id=eu or exists(select 1 from public.membros x where x.pessoa_id=d.pessoa_id and app.pode(x.ministerio_id,'escala')));
  if not found then raise exception 'sem_permissao' using errcode='42501'; end if; end $$;

create function public.meus_dados(t text, acao text) returns void language plpgsql volatile security definer set search_path='' as $$
declare eu uuid := app.quem(t); begin if eu is null then raise exception 'sem_acesso' using errcode='28000'; end if;
  if acao='termo' then update public.pessoas set termo_em=coalesce(termo_em,now()) where id=eu;
  elsif acao='excluir' then update public.pessoas set exclusao_pedida_em=now() where id=eu;
  elsif acao='cancelar_exclusao' then update public.pessoas set exclusao_pedida_em=null where id=eu; end if; end $$;

do $$ declare f record; begin
  for f in select p.oid::regprocedure s, p.proname n, ns.nspname e from pg_proc p join pg_namespace ns on ns.oid=p.pronamespace where ns.nspname='app' or (ns.nspname='public' and p.proname in
    ('estado','salvar_escala','escalar','excluir_escala','registrar','historico_escala','salvar_pessoa','importar_pessoas','remover_pessoa','salvar_perfil','salvar_funcao','ordenar_funcoes','link_pessoal','criar_convite','srv_convite','srv_usar_convite','salvar_indisponibilidade','apagar_indisponibilidade','meus_dados')) loop
    execute format('revoke all on function %s from public, anon, authenticated', f.s);
    if f.n like 'srv_%' then execute format('grant execute on function %s to service_role', f.s);
    elsif f.e='public' then execute format('grant execute on function %s to authenticated', f.s);
      if f.n in ('estado','salvar_indisponibilidade','apagar_indisponibilidade','meus_dados') then execute format('grant execute on function %s to anon', f.s); end if; end if;
  end loop; end $$;
