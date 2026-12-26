-- Meditações como a secretaria faz (26/12/2026): a sala verde tem uma para 2 anos e outra para 3, e cada uma tem um tema.
-- A idade da turma segue a mesma regra da sala: anos completos em 31 de março. A entrega é no domingo seguinte.
alter table public.meditacoes add column idade smallint not null default 0;
alter table public.meditacoes drop constraint meditacoes_semana_sala_id_key;
update public.meditacoes set idade=2 where sala_id='verde';
insert into public.meditacoes(semana,sala_id,idade,titulo,arquivo,link,publicada_em,por,em) select semana,sala_id,3,titulo,arquivo,link,publicada_em,por,em from public.meditacoes where sala_id='verde';
alter table public.meditacoes add constraint meditacoes_lugar unique(semana,sala_id,idade), add constraint meditacoes_idade check ((sala_id='verde' and idade in (2,3)) or (sala_id<>'verde' and idade=0));
create function app.turma(k public.criancas) returns int language sql stable security definer set search_path='' as
$$ select case when app.sala(k)='verde' then greatest(2,least(3,date_part('year',age(make_date(date_part('year',app.hoje())::int,3,31),k.nascimento))::int)) else 0 end $$;
create function app.familia_med(u uuid, s text, i int) returns boolean language sql stable security definer set search_path='' as
$$ select exists(select 1 from public.criancas k where app.sala(k)=s and app.turma(k)=i and app.meu_filho(u,k.id)) $$;

create or replace function public.k_meditacoes(semana date) returns json language plpgsql stable security definer set search_path='' as $$
declare e public.equipe := app.eu(); g boolean := e.papel in ('admin','secretaria'); begin
  if $1 is null or extract(dow from $1)<>0 then raise exception 'Escolha um domingo.'; end if;
  return (select coalesce(json_agg(json_build_object('sala',s.id,'idade',t.i,'id',m.id,'titulo',m.titulo,'arquivo',m.arquivo,'link',m.link,'publicada_em',m.publicada_em,
      'criancas',case when g then (select count(*) from public.criancas k where k.ativa and app.sala(k)=s.id and app.turma(k)=t.i) end,'baixaram',case when g then (select count(*) from public.meditacao_baixas b where b.meditacao_id=m.id) end) order by s.ordem,t.i),'[]'::json)
    from public.salas s cross join lateral unnest(case when s.id='verde' then array[2,3] else array[0] end) t(i) left join public.meditacoes m on m.sala_id=s.id and m.idade=t.i and m.semana=$1 and (g or m.publicada_em is not null) where g or s.id in (select app.salas_do_prof(e.id))); end $$;
drop function public.k_por_meditacao(date,text,text,text,text);
create function public.k_por_meditacao(semana date, sala text, idade int, titulo text, arquivo text, link text) returns text language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.exige('admin','secretaria'); v text; begin
  if $1 is null or extract(dow from $1)<>0 or $1>app.hoje()+60 or $1<app.hoje()-60 then raise exception 'Escolha um domingo perto de hoje.'; end if;
  if nullif(trim($6),'') is not null and trim($6) !~ '^https://(drive|docs)\.google\.com/' then raise exception 'Cole um link do Google Drive.'; end if;
  if nullif($5,'') is null and nullif(trim($6),'') is null then raise exception 'Escolha o arquivo ou cole o link.'; end if;
  select m.arquivo into v from public.meditacoes m where m.semana=$1 and m.sala_id=$2 and m.idade=$3;
  insert into public.meditacoes(semana,sala_id,idade,titulo,arquivo,link,por) values($1,$2,$3,left(trim(coalesce($4,'')),120),nullif($5,''),case when nullif($5,'') is null then trim($6) end,e.id)
    on conflict on constraint meditacoes_lugar do update set titulo=excluded.titulo,arquivo=excluded.arquivo,link=excluded.link,por=excluded.por,em=now();
  return case when v is distinct from nullif($5,'') and not exists(select 1 from public.meditacoes m where m.arquivo=v) then v end; end $$;
create function public.k_tema(id uuid, titulo text) returns void language plpgsql security definer set search_path='' as $$
begin perform app.exige('admin','secretaria'); update public.meditacoes m set titulo=left(trim(coalesce($2,'')),120) where m.id=$1; end $$;
create or replace function public.k_tirar_meditacao(id uuid) returns text language plpgsql security definer set search_path='' as $$
declare a text; begin perform app.exige('admin','secretaria'); delete from public.meditacoes m where m.id=$1 returning m.arquivo into a; return case when not exists(select 1 from public.meditacoes m where m.arquivo=a) then a end; end $$;
create or replace function public.k_minhas_meditacoes() returns json language plpgsql stable security definer set search_path='' as $$
declare f public.contas_familia := app.fam(); begin
  return (select coalesce(json_agg(json_build_object('id',m.id,'sala',m.sala_id,'idade',m.idade,'semana',m.semana,'entrega',m.semana+7,'titulo',m.titulo,'arquivo',m.arquivo,'link',m.link,'baixou',exists(select 1 from public.meditacao_baixas b where b.meditacao_id=m.id and b.conta=f.user_id),
      'filhos',(select json_agg(k.id) from public.criancas k where app.sala(k)=m.sala_id and app.turma(k)=m.idade and app.meu_filho(f.user_id,k.id))) order by m.semana desc),'[]'::json)
    from public.meditacoes m where m.publicada_em is not null and m.semana>=app.hoje()-14 and app.familia_med(f.user_id,m.sala_id,m.idade)); end $$;
create or replace function public.k_baixei(id uuid) returns void language plpgsql security definer set search_path='' as $$
declare f public.contas_familia := app.fam(); begin
  insert into public.meditacao_baixas(meditacao_id,conta) select m.id,f.user_id from public.meditacoes m where m.id=$1 and m.publicada_em is not null and app.familia_med(f.user_id,m.sala_id,m.idade) on conflict on constraint meditacao_baixas_pkey do nothing; end $$;
create or replace function public.arquivo_ver(n text) returns boolean language sql stable security definer set search_path='' as $$
  select exists(select 1 from public.equipe e where e.user_id=auth.uid() and e.situacao='aprovado' and (e.papel in ('admin','secretaria') or exists(select 1 from public.meditacoes m where m.arquivo=n and m.publicada_em is not null and m.sala_id in (select app.salas_do_prof(e.id)))))
      or exists(select 1 from public.meditacoes m where m.arquivo=n and m.publicada_em is not null and app.familia_med(auth.uid(),m.sala_id,m.idade)) $$;
create or replace function public.srv_meditacoes_novas() returns json language sql stable security definer set search_path='' as $$
  select coalesce(json_agg(json_build_object('id',m.id,'semana',m.semana,'sala',s.nome,'nome',regexp_replace(m.semana||' '||s.nome||case when m.idade>0 then ' '||m.idade||' anos' else '' end||case when m.titulo<>'' then ', '||m.titulo else '' end,'[\\/:*?"<>|]',' ','g'),'arquivo',m.arquivo) order by m.semana),'[]')
  from (select * from public.meditacoes where arquivo is not null and copiada_em is null and apagada_em is null order by semana limit 12) m join public.salas s on s.id=m.sala_id $$;
drop function app.familia_sala(uuid,text);

-- quem pode chamar o quê
revoke all on all functions in schema app from public;
do $$ declare f record; begin
  for f in select p.oid::regprocedure s, p.proname n from pg_proc p where p.pronamespace='public'::regnamespace and (p.proname like 'k\_%' or p.proname like 'srv\_%') loop
    execute format('revoke all on function %s from public, anon, authenticated', f.s);
    if f.n like 'k\_%' then execute format('grant execute on function %s to authenticated', f.s); else execute format('grant execute on function %s to service_role', f.s); end if;
  end loop; end $$;
