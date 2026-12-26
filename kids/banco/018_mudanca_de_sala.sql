-- Mudança de sala com aprovação (pedido em 26/12/2026): a sala fica guardada. Quando a idade pede outra, um administrador aprova, e os professores são avisados.
-- Visitante que vem três semanas seguidas gera aviso para virar aluno.
alter table public.criancas add column sala_id text references public.salas(id); update public.criancas c set sala_id=app.sala(c) where c.id is not null;
create or replace function app.sala(c public.criancas) returns text language sql stable set search_path='' as
$$ select case when c.excecao_ano = date_part('year', app.hoje()) then c.sala_excecao else coalesce(c.sala_id, app.sala_idade(c.nascimento, app.hoje())) end $$;
create function app.guarda_sala() returns trigger language plpgsql security definer set search_path='' as $$ begin
  if tg_op='INSERT' or new.nascimento is distinct from old.nascimento then new.sala_id := app.sala_idade(new.nascimento,app.hoje()); end if; return new; end $$;
create trigger guarda_sala before insert or update of nascimento on public.criancas for each row execute function app.guarda_sala();
create table public.trocas_sala(id uuid primary key default gen_random_uuid(), crianca_id uuid not null references public.criancas(id) on delete cascade, de text references public.salas(id), para text references public.salas(id), prof_de uuid references public.equipe(id) on delete set null, prof_para uuid references public.equipe(id) on delete set null, por uuid references public.equipe(id) on delete set null, em timestamptz not null default now());
create index on public.trocas_sala(crianca_id); create index on public.trocas_sala(em desc); alter table public.trocas_sala enable row level security; revoke all on public.trocas_sala from anon, authenticated;
alter table public.equipe add column viu_trocas timestamptz;
create function app.anota_troca() returns trigger language plpgsql security definer set search_path='' as $$ declare a text := app.sala(old); b text := app.sala(new); begin
  if a is distinct from b and a is not null then insert into public.trocas_sala(crianca_id,de,para,prof_de,prof_para,por) values(new.id,a,b,old.professor_id,new.professor_id,(select q.id from public.equipe q where q.user_id=auth.uid())); end if; return null; end $$;
create trigger anota_troca after update of sala_id,sala_excecao,excecao_ano,nascimento on public.criancas for each row execute function app.anota_troca();

create function app.mudancas() returns table(id uuid, de text, para text) language sql stable security definer set search_path='' as $$ select c.id,app.sala(c),app.sala_idade(c.nascimento,app.hoje()) from public.criancas c where c.ativa and c.sala_id is not null and c.excecao_ano is distinct from date_part('year',app.hoje())::int and app.sala_idade(c.nascimento,app.hoje()) is distinct from c.sala_id $$;
-- professor só fica sabendo de quem saiu dele, de quem chegou para ele e de quem entrou ou saiu das salas dele
create function app.trocas_de(e public.equipe) returns setof public.trocas_sala language sql stable security definer set search_path='' as $$ select t.* from public.trocas_sala t join public.criancas c on c.id=t.crianca_id where c.ativa and t.em>now()-interval '90 days' and (e.papel in ('admin','secretaria') or t.prof_de=e.id or t.prof_para=e.id or t.de in (select app.salas_do_prof(e.id)) or t.para in (select app.salas_do_prof(e.id))) $$;
create function app.visita_seguida(v uuid) returns int language sql stable security definer set search_path='' as $$
  with d as (select distinct x.dia from public.visitas x where x.visitante_id=v), l as (select min(dia) a,max(dia) b from d),
  f as (select max(g::date) u from l, generate_series(l.a,l.b,interval '7 days') g where not exists(select 1 from d where d.dia=g::date) and (select count(*) from public.sem_programacao s where s.dia=g::date)<2)
  select count(*)::int from d,f where d.dia>coalesce(f.u,date '2000-01-01') $$;

create function public.k_visitas_seguidas() returns json language plpgsql stable security definer set search_path='' as $$ declare e public.equipe := app.eu(); begin
  return (select coalesce(json_agg(json_build_object('id',v.id,'nome',v.nome,'idade',v.idade,'sala',v.sala_id,'responsavel',v.responsavel,'whatsapp',v.whatsapp,'seguidas',app.visita_seguida(v.id)) order by lower(v.nome)),'[]') from public.visitantes v where app.pode_visita(e,case when e.papel='professor' then e.id end,v.sala_id) and app.visita_seguida(v.id)>=3 and (select max(x.dia) from public.visitas x where x.visitante_id=v.id)>=app.hoje()-13); end $$;
create function public.k_mudancas() returns json language plpgsql stable security definer set search_path='' as $$ declare e public.equipe := app.eu(); begin
  return json_build_object('aprovar',case when e.papel='professor' then '[]'::json else (select coalesce(json_agg(json_build_object('id',c.id,'nome',c.nome,'nascimento',c.nascimento,'turno',c.turno,'de',m.de,'para',m.para,'professor',(select q.nome from public.equipe q where q.id=c.professor_id)) order by (select s.ordem from public.salas s where s.id=m.de),lower(c.nome)),'[]') from app.mudancas() m join public.criancas c on c.id=m.id) end,
    'trocas',(select coalesce(json_agg(json_build_object('crianca',c.id,'nome',c.nome,'turno',c.turno,'de',t.de,'para',t.para,'prof_de',(select q.nome from public.equipe q where q.id=t.prof_de),'prof_para',(select q.nome from public.equipe q where q.id=c.professor_id),'por',(select q.nome from public.equipe q where q.id=t.por),'em',t.em,'nova',t.em>coalesce(e.viu_trocas,e.criado_em) and t.por is distinct from e.id) order by t.em desc),'[]') from app.trocas_de(e) t join public.criancas c on c.id=t.crianca_id)); end $$;
create function public.k_vi_mudancas() returns void language plpgsql security definer set search_path='' as $$ declare e public.equipe := app.eu(); begin update public.equipe q set viu_trocas=now() where q.id=e.id; end $$;
create function public.k_aprovar_mudanca(ids uuid[], prof uuid default null) returns int language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.exige('admin'); m record; k public.criancas; p uuid; n int := 0; begin
  for m in select * from app.mudancas() x where x.id=any(ids) loop
    if m.para is null then raise exception 'Esta criança já passou da idade das salas. Use "Não faz mais parte".'; end if;
    select * into k from public.criancas c where c.id=m.id for update; p := k.professor_id;
    if prof is not null then if not exists(select 1 from public.equipe q where q.id=prof and q.situacao='aprovado' and q.sala_id=m.para) then raise exception 'Escolha um professor da sala nova.'; end if; p := prof;
    elsif not exists(select 1 from public.equipe q where q.id=p and q.sala_id=m.para) then p := null; end if;
    perform app.anota(k.id,'crianca',e.id,'Sala',(select nome from public.salas where salas.id=m.de),(select nome from public.salas where salas.id=m.para)||' (mudança aprovada)');
    perform app.anota(k.id,'crianca',e.id,'Professor',(select nome from public.equipe q where q.id=k.professor_id),(select nome from public.equipe q where q.id=p));
    update public.criancas c set sala_id=m.para,sala_excecao=null,excecao_ano=null,excecao_motivo=null,professor_id=p where c.id=k.id; n := n+1; end loop;
  return n; end $$;
create or replace function public.k_mudar_sala(c uuid, s text, motivo text) returns void language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.exige('admin'); k public.criancas; n text; begin
  select * into k from public.criancas where id=c for update;
  if k.id is null then raise exception 'Cadastro não encontrado.'; end if;
  s := nullif(s,'');
  if s is not null and length(trim(coalesce(motivo,''))) < 3 then raise exception 'Escreva o motivo da mudança.'; end if;
  n := coalesce(s, app.sala_idade(k.nascimento,app.hoje()));
  perform app.anota(c,'crianca',e.id,'Sala',coalesce((select nome from public.salas where id=app.sala(k)),'Sem sala'),coalesce((select nome from public.salas where id=n),'Sem sala')||case when s is null then ' (pela idade)' when s=app.sala(k) then ' (fica nesta sala: '||trim(motivo)||')' else ' (exceção: '||trim(motivo)||')' end);
  update public.criancas set sala_id=coalesce(n,sala_id), sala_excecao=s, excecao_ano=case when s is null then null else date_part('year',app.hoje()) end, excecao_motivo=case when s is null then null else trim(motivo) end where id=c; end $$;

create or replace function public.k_visitas(dia date, turno text, prof uuid default null) returns json language plpgsql stable security definer set search_path='' as $$
declare e public.equipe := app.eu(); a uuid := app.chamada_de($1,$2,$3); p uuid := case when e.papel='professor' then e.id else $3 end; begin
  return json_build_object('salas',(select coalesce(json_agg(s.id order by s.ordem),'[]') from public.salas s where app.pode_visita(e,p,s.id)),
    'vieram',(select coalesce(json_agg(json_build_object('id',v.id,'nome',v.nome,'idade',v.idade,'sala',v.sala_id,'saude',v.saude,'imagem',v.imagem,'responsavel',v.responsavel,'whatsapp',v.whatsapp,'seguidas',app.visita_seguida(v.id),'vezes',(select count(*) from public.visitas y where y.visitante_id=v.id and y.dia<=$1)) order by lower(v.nome)),'[]') from public.visitas x join public.visitantes v on v.id=x.visitante_id where x.dia=$1 and x.turno=$2 and app.pode_visita(e,p,v.sala_id)),
    'antes',(select coalesce(json_agg(json_build_object('id',v.id,'nome',v.nome,'sala',v.sala_id,'responsavel',v.responsavel) order by lower(v.nome)),'[]') from public.visitantes v where app.pode_visita(e,p,v.sala_id) and not exists(select 1 from public.visitas x where x.visitante_id=v.id and x.dia=$1 and x.turno=$2))); end $$;
create or replace function public.k_visitantes() returns json language plpgsql stable security definer set search_path='' as $$ begin perform app.exige('admin','secretaria');
  return (select coalesce(json_agg(json_build_object('id',v.id,'nome',v.nome,'idade',v.idade,'sala',v.sala_id,'saude',v.saude,'imagem',v.imagem,'responsavel',v.responsavel,'whatsapp',v.whatsapp,'seguidas',app.visita_seguida(v.id),'dias',z.dias,'ultima',z.ultima,'turno',z.turno) order by z.ultima desc,lower(v.nome)),'[]') from public.visitantes v
    join lateral (select json_agg(json_build_object('dia',x.dia,'turno',x.turno) order by x.dia desc,x.turno desc) dias,max(x.dia) ultima,(array_agg(x.turno order by x.dia desc))[1] turno from public.visitas x where x.visitante_id=v.id) z on true); end $$;
create or replace function public.k_avisos() returns json language plpgsql stable security definer set search_path='' as $$
declare e public.equipe := app.eu(); begin
  return json_build_object('mudar',case when e.papel='professor' then 0 else (select count(*) from app.mudancas()) end,'trocas',(select count(*) from app.trocas_de(e) x where x.em>coalesce(e.viu_trocas,e.criado_em) and x.por is distinct from e.id),
    'visitas3',(select count(*) from public.visitantes v where app.pode_visita(e,case when e.papel='professor' then e.id end,v.sala_id) and app.visita_seguida(v.id)>=3 and (select max(x.dia) from public.visitas x where x.visitante_id=v.id)>=app.hoje()-13),'familias',(select count(*) from public.cadastros_familia p where p.situacao='pendente' and e.papel<>'professor'),'chamadas',(select count(*) from app.esperadas() x where x.fechada_em is null and (e.papel<>'professor' or x.professor_id=e.id)),
    'atencao',(select count(*) from json_array_elements(public.k_faltas()) j where (j->>'seguidas')::int>=2)); end $$;

create or replace function app.exportar() returns json language plpgsql stable security definer set search_path='' as $$
begin
  return json_build_object('gerado_em',now(),'versao',1,'salas',(select json_agg(x) from public.salas x),'equipe',(select coalesce(json_agg(to_jsonb(x)-'user_id'),'[]') from public.equipe x),'criancas',(select coalesce(json_agg(x),'[]') from public.criancas x),
   'responsaveis',(select coalesce(json_agg(to_jsonb(x)-'user_id'),'[]') from public.responsaveis x),'vinculos',(select coalesce(json_agg(x),'[]') from public.vinculos x),'termos',(select coalesce(json_agg(x),'[]') from public.termos x),'fotos',(select coalesce(json_agg(x),'[]') from public.fotos x),'historico',(select coalesce(json_agg(x),'[]') from public.historico x),'ajustes',(select json_agg(x) from app.ajustes x),'sem_programacao',(select coalesce(json_agg(x),'[]') from public.sem_programacao x),'chamadas',(select coalesce(json_agg(x),'[]') from public.chamadas x),'presencas',(select coalesce(json_agg(x),'[]') from public.presencas x),'acompanhamentos',(select coalesce(json_agg(x),'[]') from public.acompanhamentos x),'reunioes',(select coalesce(json_agg(x),'[]') from public.reunioes x),'contas_familia',(select coalesce(json_agg(to_jsonb(x)-'user_id'),'[]') from public.contas_familia x),'cadastros_familia',(select coalesce(json_agg(to_jsonb(x)-'conta'),'[]') from public.cadastros_familia x),'chegadas',(select coalesce(json_agg(to_jsonb(x)-'conta'),'[]') from public.chegadas x),'fotos_boas',(select count(*) from public.fotos_grandes),'meditacoes',(select coalesce(json_agg(x),'[]') from public.meditacoes x),'saidas',(select coalesce(json_agg(x),'[]') from public.saidas x),'visitantes',(select coalesce(json_agg(x),'[]') from public.visitantes x),'visitas',(select coalesce(json_agg(x),'[]') from public.visitas x),'top_periodos',(select coalesce(json_agg(x),'[]') from public.top_periodos x),'crachas',(select coalesce(json_agg(x),'[]') from public.crachas x),'trocas_sala',(select coalesce(json_agg(x),'[]') from public.trocas_sala x),'registros',(select coalesce(json_agg(x),'[]') from public.registros x),'cultos',(select coalesce(json_agg(x),'[]') from public.cultos x),'top_regras',(select coalesce(json_agg(x),'[]') from public.top_regras x),'top_fechados',(select coalesce(json_agg(x),'[]') from public.top_fechados x),'top_resultados',(select coalesce(json_agg(x),'[]') from public.top_resultados x),'avisos_falta',(select coalesce(json_agg(to_jsonb(x)-'conta'),'[]') from public.avisos_falta x),'presencas_equipe',(select coalesce(json_agg(x),'[]') from public.presencas_equipe x)); end $$;

-- quem pode chamar o quê
revoke all on all functions in schema app from public;
do $$ declare f record; begin
  for f in select p.oid::regprocedure s, p.proname n from pg_proc p where p.pronamespace='public'::regnamespace and (p.proname like 'k\_%' or p.proname like 'srv\_%') loop
    execute format('revoke all on function %s from public, anon, authenticated', f.s);
    if f.n like 'k\_%' then execute format('grant execute on function %s to authenticated', f.s); else execute format('grant execute on function %s to service_role', f.s); end if;
  end loop; end $$;
