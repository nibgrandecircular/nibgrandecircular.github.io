-- Meditação da semana, por sala (26/12/2026). A secretaria envia o arquivo (ou cola um link do Drive) e publica. A família baixa a da sala de cada criança.
-- O arquivo fica numa área fechada. Quem é da equipe vê; a família só vê a publicada, da sala das crianças dela.
create table public.meditacoes(id uuid primary key default gen_random_uuid(), semana date not null check (extract(dow from semana)=0), sala_id text not null references public.salas(id), titulo text not null default '' check (length(titulo)<=120),
  arquivo text check (arquivo ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}/[a-z]+-[0-9a-f]{12}\.(pdf|jpg|png)$'), link text check (link ~ '^https://(drive|docs)\.google\.com/' and length(link)<=500), publicada_em timestamptz,
  por uuid references public.equipe(id) on delete set null, em timestamptz not null default now(), unique(semana,sala_id), check (num_nonnulls(arquivo,link)=1));
create index on public.meditacoes(sala_id,semana desc);
create table public.meditacao_baixas(meditacao_id uuid not null references public.meditacoes(id) on delete cascade, conta uuid not null references public.contas_familia(user_id) on delete cascade, em timestamptz not null default now(), primary key(meditacao_id,conta));
do $$ declare t text; begin foreach t in array array['meditacoes','meditacao_baixas'] loop
  execute format('alter table public.%I enable row level security', t); execute format('revoke all on public.%I from anon, authenticated', t); end loop; end $$;

create function app.salas_do_prof(p uuid) returns setof text language sql stable security definer set search_path='' as
$$ select q.sala_id from public.equipe q where q.id=p and q.sala_id is not null union select app.sala(c) from public.criancas c where c.professor_id=p and c.ativa and app.sala(c) is not null $$;
create function app.familia_sala(u uuid, s text) returns boolean language sql stable security definer set search_path='' as
$$ select exists(select 1 from public.criancas k where app.sala(k)=s and app.meu_filho(u,k.id)) $$;

create function public.k_meditacoes(semana date) returns json language plpgsql stable security definer set search_path='' as $$
declare e public.equipe := app.eu(); g boolean := e.papel in ('admin','secretaria'); begin
  if $1 is null or extract(dow from $1)<>0 then raise exception 'Escolha um domingo.'; end if;
  return (select coalesce(json_agg(json_build_object('sala',s.id,'id',m.id,'titulo',m.titulo,'arquivo',m.arquivo,'link',m.link,'publicada_em',m.publicada_em,'em',m.em,'por',(select nome from public.equipe where id=m.por),
      'baixaram',case when g then (select count(*) from public.meditacao_baixas b where b.meditacao_id=m.id) end) order by s.ordem),'[]'::json)
    from public.salas s left join public.meditacoes m on m.sala_id=s.id and m.semana=$1 and (g or m.publicada_em is not null) where g or s.id in (select app.salas_do_prof(e.id))); end $$;
create function public.k_por_meditacao(semana date, sala text, titulo text, arquivo text, link text) returns text language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.exige('admin','secretaria'); v text; begin
  if $1 is null or extract(dow from $1)<>0 or $1>app.hoje()+60 or $1<app.hoje()-60 then raise exception 'Escolha um domingo perto de hoje.'; end if;
  if nullif(trim($5),'') is not null and trim($5) !~ '^https://(drive|docs)\.google\.com/' then raise exception 'Cole um link do Google Drive.'; end if;
  if nullif($4,'') is null and nullif(trim($5),'') is null then raise exception 'Escolha o arquivo ou cole o link.'; end if;
  select m.arquivo into v from public.meditacoes m where m.semana=$1 and m.sala_id=$2;
  insert into public.meditacoes(semana,sala_id,titulo,arquivo,link,por) values($1,$2,trim(coalesce($3,'')),nullif($4,''),case when nullif($4,'') is null then trim($5) end,e.id)
    on conflict on constraint meditacoes_semana_sala_id_key do update set titulo=excluded.titulo,arquivo=excluded.arquivo,link=excluded.link,por=excluded.por,em=now();
  return case when v is distinct from nullif($4,'') then v end; end $$; -- devolve o arquivo antigo, para apagar
create function public.k_publicar(id uuid, sim boolean) returns void language plpgsql security definer set search_path='' as $$
begin perform app.exige('admin','secretaria'); update public.meditacoes m set publicada_em=case when $2 then coalesce(m.publicada_em,now()) end where m.id=$1; if not found then raise exception 'Meditação não encontrada.'; end if; end $$;
create function public.k_tirar_meditacao(id uuid) returns text language plpgsql security definer set search_path='' as $$
declare a text; begin perform app.exige('admin','secretaria'); delete from public.meditacoes m where m.id=$1 returning m.arquivo into a; return a; end $$;
create function public.k_minhas_meditacoes() returns json language plpgsql stable security definer set search_path='' as $$
declare f public.contas_familia := app.fam(); begin
  return (select coalesce(json_agg(json_build_object('id',m.id,'sala',m.sala_id,'semana',m.semana,'titulo',m.titulo,'arquivo',m.arquivo,'link',m.link,'baixou',exists(select 1 from public.meditacao_baixas b where b.meditacao_id=m.id and b.conta=f.user_id)) order by m.semana desc),'[]'::json)
    from public.meditacoes m where m.publicada_em is not null and m.semana>=app.hoje()-90 and app.familia_sala(f.user_id,m.sala_id)); end $$;
create function public.k_baixei(id uuid) returns void language plpgsql security definer set search_path='' as $$
declare f public.contas_familia := app.fam(); begin
  insert into public.meditacao_baixas(meditacao_id,conta) select m.id,f.user_id from public.meditacoes m where m.id=$1 and m.publicada_em is not null and app.familia_sala(f.user_id,m.sala_id) on conflict on constraint meditacao_baixas_pkey do nothing; end $$;

-- área dos arquivos: fechada, até 10 MB, só PDF e imagem
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values('meditacoes','meditacoes',false,10485760,array['application/pdf','image/jpeg','image/png']) on conflict (id) do nothing;
create function public.arquivo_ver(n text) returns boolean language sql stable security definer set search_path='' as $$
  select exists(select 1 from public.equipe e where e.user_id=auth.uid() and e.situacao='aprovado' and (e.papel in ('admin','secretaria') or exists(select 1 from public.meditacoes m where m.arquivo=n and m.publicada_em is not null and m.sala_id in (select app.salas_do_prof(e.id)))))
      or exists(select 1 from public.meditacoes m where m.arquivo=n and m.publicada_em is not null and app.familia_sala(auth.uid(),m.sala_id)) $$;
create function public.arquivo_mexer() returns boolean language sql stable security definer set search_path='' as $$ select exists(select 1 from public.equipe e where e.user_id=auth.uid() and e.situacao='aprovado' and e.papel in ('admin','secretaria')) $$;
create policy meditacoes_ver on storage.objects for select to authenticated using (bucket_id='meditacoes' and public.arquivo_ver(name));
create policy meditacoes_por on storage.objects for insert to authenticated with check (bucket_id='meditacoes' and public.arquivo_mexer() and name ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}/[a-z]+-[0-9a-f]{12}\.(pdf|jpg|png)$');
create policy meditacoes_apagar on storage.objects for delete to authenticated using (bucket_id='meditacoes' and public.arquivo_mexer());
revoke all on function public.arquivo_ver(text), public.arquivo_mexer() from public, anon; grant execute on function public.arquivo_ver(text), public.arquivo_mexer() to authenticated;

create or replace function public.k_exportar() returns json language plpgsql stable security definer set search_path='' as $$
begin perform app.exige('admin');
  return json_build_object('gerado_em',now(),'versao',1,'salas',(select json_agg(x) from public.salas x),'equipe',(select coalesce(json_agg(to_jsonb(x)-'user_id'),'[]') from public.equipe x),'criancas',(select coalesce(json_agg(x),'[]') from public.criancas x),
   'responsaveis',(select coalesce(json_agg(to_jsonb(x)-'user_id'),'[]') from public.responsaveis x),'vinculos',(select coalesce(json_agg(x),'[]') from public.vinculos x),'termos',(select coalesce(json_agg(x),'[]') from public.termos x),'fotos',(select coalesce(json_agg(x),'[]') from public.fotos x),'historico',(select coalesce(json_agg(x),'[]') from public.historico x),'ajustes',(select json_agg(x) from app.ajustes x),'sem_programacao',(select coalesce(json_agg(x),'[]') from public.sem_programacao x),'chamadas',(select coalesce(json_agg(x),'[]') from public.chamadas x),'presencas',(select coalesce(json_agg(x),'[]') from public.presencas x),'acompanhamentos',(select coalesce(json_agg(x),'[]') from public.acompanhamentos x),'reunioes',(select coalesce(json_agg(x),'[]') from public.reunioes x),'contas_familia',(select coalesce(json_agg(to_jsonb(x)-'user_id'),'[]') from public.contas_familia x),'cadastros_familia',(select coalesce(json_agg(to_jsonb(x)-'conta'),'[]') from public.cadastros_familia x),'chegadas',(select coalesce(json_agg(to_jsonb(x)-'conta'),'[]') from public.chegadas x),'fotos_boas',(select count(*) from public.fotos_grandes),'meditacoes',(select coalesce(json_agg(x),'[]') from public.meditacoes x),'avisos_falta',(select coalesce(json_agg(to_jsonb(x)-'conta'),'[]') from public.avisos_falta x),'presencas_equipe',(select coalesce(json_agg(x),'[]') from public.presencas_equipe x)); end $$;

-- quem pode chamar o quê
revoke all on all functions in schema app from public;
do $$ declare f record; begin
  for f in select p.oid::regprocedure s, p.proname n from pg_proc p where p.pronamespace='public'::regnamespace and (p.proname like 'k\_%' or p.proname like 'srv\_%') loop
    execute format('revoke all on function %s from public, anon, authenticated', f.s);
    if f.n like 'k\_%' then execute format('grant execute on function %s to authenticated', f.s); else execute format('grant execute on function %s to service_role', f.s); end if;
  end loop; end $$;
