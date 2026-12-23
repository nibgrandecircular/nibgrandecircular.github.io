-- Etapa 2: reuniões, equipes, falta justificada/avisada e quem já viu. Só acrescenta; não apaga nada.
alter table public.escalas drop constraint escalas_tipo_check;
alter table public.escalas add constraint escalas_tipo_check check (tipo in ('culto','semanal','reuniao'));
alter table public.escala_itens alter column funcao_id drop not null, add column justificada boolean, add column avisou boolean;

create table public.vistos(escala_id uuid not null references public.escalas(id) on delete cascade, pessoa_id uuid not null references public.pessoas(id) on delete cascade,
  em timestamptz not null default now(), primary key(escala_id,pessoa_id));
create index on public.vistos(pessoa_id);
create table public.equipes(id uuid primary key default gen_random_uuid(), ministerio_id uuid not null references public.ministerios(id) on delete cascade,
  nome text not null check (length(trim(nome)) between 1 and 60), ordem int not null default 0);
create index on public.equipes(ministerio_id);
create table public.equipe_membros(equipe_id uuid not null references public.equipes(id) on delete cascade, pessoa_id uuid not null references public.pessoas(id) on delete cascade,
  funcao_id uuid references public.funcoes(id) on delete set null, primary key(equipe_id,pessoa_id));
create index on public.equipe_membros(pessoa_id); create index on public.equipe_membros(funcao_id);
do $$ declare t text; begin foreach t in array array['vistos','equipes','equipe_membros'] loop
  execute format('alter table public.%I enable row level security', t); execute format('revoke all on public.%I from anon, authenticated', t); end loop; end $$;

drop function public.registrar(uuid,text,uuid,uuid,text);
create or replace function public.estado(t text default null, m uuid default null) returns jsonb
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
    'equipes', case when lid or reg or mem then coalesce((select jsonb_agg(jsonb_build_object('id',q.id,'nome',q.nome,'pessoas',coalesce((select jsonb_agg(jsonb_build_object('id',z.pessoa_id,'funcao',z.funcao_id) order by zf.ordem nulls last, zp.nome) from public.equipe_membros z join public.pessoas zp on zp.id=z.pessoa_id left join public.funcoes zf on zf.id=z.funcao_id where z.equipe_id=q.id),'[]')) order by q.ordem,q.nome) from public.equipes q where q.ministerio_id=mm),'[]') else '[]'::jsonb end,
    'pessoas', coalesce((select jsonb_agg(jsonb_build_object('id',p.id,'nome',p.nome,'dia',p.aniv_dia,'mes',p.aniv_mes,'ativo',x.ativo)
        || case when lid or mem then jsonb_build_object('whatsapp',p.whatsapp,'perfil',x.perfil,'login',p.user_id is not null,'exclusao',p.exclusao_pedida_em is not null,
             'perms',jsonb_build_object('escala',x.p_escala,'registrar',x.p_registrar,'membros',x.p_membros,'permissoes',x.p_permissoes),
             'funcoes',coalesce((select jsonb_agg(mf.funcao_id) from public.membro_funcoes mf join public.funcoes f on f.id=mf.funcao_id where mf.pessoa_id=p.id and f.ministerio_id=mm),'[]')) else '{}' end
        order by p.nome) from public.pessoas p join public.membros x on x.pessoa_id = p.id where x.ministerio_id = mm),'[]'),
    'escalas', coalesce((select jsonb_agg(jsonb_build_object('id',e.id,'titulo',e.titulo,'tipo',e.tipo,'data',e.data,'data_fim',e.data_fim,'hora',to_char(e.hora,'HH24:MI'),'chegada',to_char(e.chegada,'HH24:MI'),
          'obs',e.obs,'status',e.status,'versao',e.versao,'itens',coalesce((select jsonb_agg(jsonb_build_object('id',i.id,'funcao',i.funcao_id,'pessoa',i.pessoa_id,'substituto',i.substituto_id,'funcao_real',i.funcao_real_id)
              || case when lid or reg or i.pessoa_id=eu then jsonb_build_object('situacao',i.situacao,'justificada',i.justificada,'avisou',i.avisou) else '{}' end
              || case when lid or reg then jsonb_build_object('nota',i.nota) else '{}' end order by i.ordem) from public.escala_itens i where i.escala_id=e.id),'[]'),
          'vistos',coalesce((select jsonb_object_agg(w.pessoa_id,to_char(w.em at time zone 'America/Manaus','DD/MM HH24:MI')) from public.vistos w where w.escala_id=e.id and (lid or reg or w.pessoa_id=eu)),'{}')) order by e.data, e.hora nulls first, e.titulo)
        from public.escalas e where e.ministerio_id = mm and e.excluida_em is null and (lid or e.status='publicada') and e.data between app.hoje()-400 and app.hoje()+370),'[]'),
    'indisponibilidades', coalesce((select jsonb_agg(jsonb_build_object('id',d.id,'pessoa',d.pessoa_id,'inicio',d.inicio,'fim',d.fim,'periodo',d.periodo,'toda_semana',d.toda_semana,'motivo',d.motivo) order by d.inicio)
        from public.indisponibilidades d where d.fim >= app.hoje()-60 and (d.pessoa_id = eu or (lid and exists(select 1 from public.membros x where x.pessoa_id=d.pessoa_id and x.ministerio_id=mm)))),'[]')
  ) into r;
  return r;
end $$;

create or replace function public.salvar_escala(p jsonb) returns uuid language plpgsql volatile security definer set search_path='' as $$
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
    if it->>'funcao' is null and it->>'pessoa' is null then raise exception 'funcao_invalida'; end if;
    if it->>'funcao' is not null and not exists(select 1 from public.funcoes f where f.id=(it->>'funcao')::uuid and f.ministerio_id=m) then raise exception 'funcao_invalida'; end if;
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
    if (e.data,e.hora,e.titulo) is distinct from ((p->>'data')::date,nullif(p->>'hora','')::time,trim(p->>'titulo')) then perform app.log(m,v_id,'mudou o título, a data ou a hora'); delete from public.vistos where escala_id=v_id; end if;
    delete from public.escala_itens i where i.escala_id=v_id and not exists(select 1 from jsonb_array_elements(coalesce(p->'itens','[]')) x where (x->>'id')::uuid = i.id);
  end if;
  for it in select * from jsonb_array_elements(coalesce(p->'itens','[]')) loop
    n := n+1; ant := null;
    if it->>'id' is not null then select * into ant from public.escala_itens where id=(it->>'id')::uuid and escala_id=v_id; end if;
    if ant.id is null then
      insert into public.escala_itens(escala_id,funcao_id,pessoa_id,ordem) values (v_id,(it->>'funcao')::uuid,(it->>'pessoa')::uuid,n);
    elsif ant.pessoa_id is distinct from (it->>'pessoa')::uuid then
      perform app.log(m,v_id,'trocou '||app.nome(ant.pessoa_id)||' por '||app.nome((it->>'pessoa')::uuid));
      update public.escala_itens set funcao_id=(it->>'funcao')::uuid,pessoa_id=(it->>'pessoa')::uuid,ordem=n,situacao=null,substituto_id=null,funcao_real_id=null,nota='',justificada=null,avisou=null where id=ant.id;
    else update public.escala_itens set funcao_id=(it->>'funcao')::uuid,ordem=n where id=ant.id; end if;
  end loop;
  ate := nullif(p->>'repetir_ate','')::date;
  if p->>'id' is null and ate is not null then
    d := (p->>'data')::date + 7;
    while d <= ate and k < 52 loop
      insert into public.escalas(ministerio_id,titulo,tipo,data,data_fim,hora,chegada,obs,status)
        select ministerio_id,titulo,tipo,d,data_fim+(d-data),hora,chegada,obs,'rascunho' from public.escalas where id=v_id returning id into nova;
      insert into public.escala_itens(escala_id,funcao_id,pessoa_id,ordem)
        select nova,funcao_id,case when (p->>'repetir_pessoas')::boolean or funcao_id is null then pessoa_id end,ordem from public.escala_itens where escala_id=v_id;
      perform app.log(m,nova,'criou a escala por repetição'); d := d+7; k := k+1;
    end loop;
  end if;
  return v_id;
end $$;

create or replace function public.escalar(e uuid, f uuid, item uuid, quem uuid) returns void language plpgsql volatile security definer set search_path='' as $$
declare m uuid; a uuid; begin
  select ministerio_id into m from public.escalas where id=e and excluida_em is null; perform app.exige(m,'escala');
  if (f is not null or (item is null and quem is null)) and not exists(select 1 from public.funcoes where id=f and ministerio_id=m) then raise exception 'funcao_invalida'; end if;
  if quem is not null and not exists(select 1 from public.membros where pessoa_id=quem and ministerio_id=m) then raise exception 'pessoa_invalida'; end if;
  if item is null then insert into public.escala_itens(escala_id,funcao_id,pessoa_id,ordem) values (e,f,quem,(select coalesce(max(ordem),0)+1 from public.escala_itens where escala_id=e));
    perform app.log(m,e,'escalou '||app.nome(quem));
  else
    select pessoa_id into a from public.escala_itens where id=item and escala_id=e; if not found then raise exception 'mudou'; end if;
    update public.escala_itens set pessoa_id=quem,situacao=null,substituto_id=null,funcao_real_id=null,nota='',justificada=null,avisou=null where id=item;
    perform app.log(m,e,'trocou '||app.nome(a)||' por '||app.nome(quem));
  end if;
  update public.escalas set versao=versao+1 where id=e;
end $$;

create or replace function public.registrar(item uuid, sit text, subst uuid, freal uuid, obs text, just boolean default null, avis boolean default null) returns void language plpgsql volatile security definer set search_path='' as $$
declare m uuid; e uuid; i public.escala_itens; x text; begin
  select * into i from public.escala_itens where id=item for update; select id,ministerio_id into e,m from public.escalas where id=i.escala_id and excluida_em is null;
  perform app.exige(m,'registrar');
  if i.pessoa_id is null then raise exception 'vaga_aberta'; end if;
  if sit = 'substituido' and subst is null then raise exception 'falta_substituto'; end if;
  if subst is not null and (subst = i.pessoa_id or not exists(select 1 from public.membros where pessoa_id=subst and ministerio_id=m)) then raise exception 'pessoa_invalida'; end if;
  if freal is not null and not exists(select 1 from public.funcoes where id=freal and ministerio_id=m) then raise exception 'funcao_invalida'; end if;
  update public.escala_itens set situacao=sit, substituto_id=case when sit in ('faltou','substituido') then subst end, funcao_real_id=nullif(freal,i.funcao_id), nota=coalesce(obs,''), justificada=case when sit='faltou' then coalesce(just,false) end, avisou=case when sit in ('faltou','substituido') then coalesce(avis,false) end where id=item;
  x := app.nome(i.pessoa_id)||case sit when 'presente' then ': presente' when 'faltou' then ': faltou' when 'substituido' then ': trocou' else ': registro limpo' end;
  if sit='faltou' then x := x||case when coalesce(just,false) then ' (justificada' else ' (sem justificativa' end||case when coalesce(avis,false) then ', avisou)' else ', não avisou)' end; end if;
  if subst is not null and sit in ('faltou','substituido') then x := x||', no lugar entrou '||app.nome(subst); end if;
  if freal is not null and freal is distinct from i.funcao_id then x := x||', serviu em '||(select nome from public.funcoes where id=freal); end if;
  perform app.log(m,e,x); update public.escalas set versao=versao+1 where id=e; end $$;

create function public.registrar_todos(e uuid) returns int language plpgsql volatile security definer set search_path='' as $$
declare m uuid; n int; begin select ministerio_id into m from public.escalas where id=e and excluida_em is null; perform app.exige(m,'registrar');
  update public.escala_itens set situacao='presente' where escala_id=e and pessoa_id is not null and situacao is null; get diagnostics n = row_count;
  if n > 0 then perform app.log(m,e,'marcou '||n||' como presente'); update public.escalas set versao=versao+1 where id=e; end if; return n; end $$;

create function public.marcar_visto(t text, ids uuid[]) returns void language plpgsql volatile security definer set search_path='' as $$
declare eu uuid := app.quem(t); begin if eu is null then raise exception 'sem_acesso' using errcode='28000'; end if;
  insert into public.vistos(escala_id,pessoa_id) select e.id,eu from public.escalas e where e.id=any(ids[1:50]) and e.status='publicada' and e.excluida_em is null
    and exists(select 1 from public.escala_itens i where i.escala_id=e.id and coalesce(i.substituto_id,i.pessoa_id)=eu) on conflict do nothing; end $$;

create function public.salvar_equipe(m uuid, q uuid, nome_ text, lista jsonb) returns uuid language plpgsql volatile security definer set search_path='' as $$
declare v uuid := q; begin
  if not coalesce(app.pode(m,'escala') or app.pode(m,'membros'),false) then raise exception 'sem_permissao' using errcode='42501'; end if;
  if q is null then insert into public.equipes(ministerio_id,nome,ordem) values (m,trim(nome_),(select coalesce(max(ordem),0)+1 from public.equipes where ministerio_id=m)) returning id into v;
  else update public.equipes set nome=trim(nome_) where id=q and ministerio_id=m; if not found then raise exception 'sem_permissao' using errcode='42501'; end if; end if;
  delete from public.equipe_membros where equipe_id=v;
  insert into public.equipe_membros select distinct on (x.pessoa_id) v,x.pessoa_id,(select f.id from public.funcoes f where f.id=(g->>'funcao')::uuid and f.ministerio_id=m)
    from jsonb_array_elements(lista) g join public.membros x on x.ministerio_id=m and x.pessoa_id=(g->>'id')::uuid; return v; end $$;

create function public.apagar_equipe(m uuid, q uuid) returns void language plpgsql volatile security definer set search_path='' as $$
begin if not coalesce(app.pode(m,'escala') or app.pode(m,'membros'),false) then raise exception 'sem_permissao' using errcode='42501'; end if;
  delete from public.equipes where id=q and ministerio_id=m; end $$;

do $$ declare f record; begin
  for f in select p.oid::regprocedure s, p.proname n from pg_proc p where p.pronamespace='public'::regnamespace and p.proname in ('estado','salvar_escala','escalar','registrar','registrar_todos','marcar_visto','salvar_equipe','apagar_equipe') loop
    execute format('revoke all on function %s from public, anon, authenticated', f.s); execute format('grant execute on function %s to authenticated', f.s);
    if f.n in ('estado','marcar_visto') then execute format('grant execute on function %s to anon', f.s); end if; end loop; end $$;
notify pgrst, 'reload schema';
