-- Etapa 2, parte 1 (26/12/2026): chamada do professor, visão da coordenação, faltas e acompanhamento.
-- Regras: atraso a partir de 1 minuto (8h01 e 16h31). A chamada só fecha quando o professor fecha, e pode ser reaberta.
-- Falta só vale com a chamada fechada. Vir em qualquer horário do domingo conta uma presença só. Domingo sem programação não conta.
create table app.ajustes(so boolean primary key default true check (so), inicio_chamadas date not null check (extract(dow from inicio_chamadas)=0));
insert into app.ajustes values(true, (date_trunc('week', (now() at time zone 'America/Manaus'))::date + 6));

alter table public.criancas add column professor_desde date;
update public.criancas set professor_desde=(criado_em at time zone 'America/Manaus')::date where professor_id is not null;
create function app.professor_desde() returns trigger language plpgsql set search_path='' as $$ begin
  if tg_op='INSERT' then new.professor_desde := coalesce(new.professor_desde, case when new.professor_id is not null then app.hoje() end);
  elsif new.professor_id is distinct from old.professor_id then new.professor_desde := case when new.professor_id is not null then app.hoje() end; end if;
  return new; end $$;
create trigger professor_desde before insert or update of professor_id on public.criancas for each row execute function app.professor_desde();

create table public.sem_programacao(dia date not null check (extract(dow from dia)=0), turno text not null check (turno in ('manha','tarde')), motivo text not null default '' check (length(motivo)<=200),
  por uuid references public.equipe(id) on delete set null, em timestamptz not null default now(), primary key(dia,turno));
create table public.chamadas(dia date not null check (extract(dow from dia)=0), turno text not null check (turno in ('manha','tarde')), professor_id uuid not null references public.equipe(id) on delete cascade,
  fechada_em timestamptz, fechada_por uuid references public.equipe(id) on delete set null, reaberta smallint not null default 0, primary key(dia,turno,professor_id));
create index on public.chamadas(professor_id);

create function app.atraso(turno text, chegou time) returns int language sql immutable set search_path='' as
$$ select case when chegou is null then 0 else greatest(0, floor(extract(epoch from (chegou - case turno when 'manha' then time '08:00' else time '16:30' end))/60)::int) end $$;
create table public.presencas(crianca_id uuid not null references public.criancas(id) on delete cascade, dia date not null, turno text not null, professor_id uuid not null,
  situacao text not null check (situacao in ('presente','faltou')), chegou time, atraso int generated always as (app.atraso(turno,chegou)) stored,
  motivo text not null default '' check (motivo in ('','doenca','viagem','familia','outro')), obs text not null default '' check (length(obs)<=300),
  por uuid references public.equipe(id) on delete set null, em timestamptz not null default now(),
  primary key(crianca_id,dia,turno), foreign key(dia,turno,professor_id) references public.chamadas on delete cascade);
create index on public.presencas(dia,turno,professor_id);
create table public.acompanhamentos(id uuid primary key default gen_random_uuid(), crianca_id uuid not null references public.criancas(id) on delete cascade, autor_id uuid references public.equipe(id) on delete set null,
  texto text not null check (length(trim(texto)) between 2 and 1000), em timestamptz not null default now(), mudado_em timestamptz);
create index on public.acompanhamentos(crianca_id, em desc);
do $$ declare t text; begin foreach t in array array['sem_programacao','chamadas','presencas','acompanhamentos'] loop
  execute format('alter table public.%I enable row level security', t); execute format('revoke all on public.%I from anon, authenticated', t); end loop; end $$;
alter table app.ajustes enable row level security;

-- um resultado por criança e domingo
create view app.dias as select p.crianca_id, p.dia, bool_or(p.situacao='presente') veio, coalesce(min(p.atraso) filter (where p.situacao='presente'),0) atraso,
    coalesce(max(p.motivo) filter (where p.situacao='faltou'),'') motivo, coalesce(string_agg(nullif(p.obs,''),'. ' order by p.turno),'') obs,
    coalesce(bool_or(p.situacao='presente' and p.turno<>c.turno),false) outro
  from public.presencas p join public.chamadas k using(dia,turno,professor_id) join public.criancas c on c.id=p.crianca_id
  where (p.situacao='presente' or k.fechada_em is not null) and not exists(select 1 from public.sem_programacao s where s.dia=p.dia and s.turno=p.turno) group by p.crianca_id,p.dia;

create function app.domingos() returns setof date language sql stable security definer set search_path='' as
$$ select d::date from app.ajustes a, generate_series(a.inicio_chamadas::timestamp, app.hoje()::timestamp, interval '7 days') d $$;
create function app.txt(d date, t text) returns text language sql immutable set search_path='' as $$ select to_char(d,'DD/MM/YYYY')||case t when 'manha' then ', manhã' else ', tarde' end $$;

-- quem entra na chamada: quem já foi marcado nela e as crianças que hoje são do professor
create function app.lista(d date, t text, p uuid) returns table(crianca_id uuid, extra boolean) language sql stable security definer set search_path='' as $$
  select x.crianca_id, c.turno<>t or c.professor_id is distinct from p from public.presencas x join public.criancas c on c.id=x.crianca_id where x.dia=d and x.turno=t and x.professor_id=p
  union select c.id, false from public.criancas c where c.professor_id=p and c.turno=t and c.ativa and c.professor_desde<=d
    and not exists(select 1 from public.presencas x where x.crianca_id=c.id and x.dia=d and x.turno=t) $$;

-- chamadas esperadas, de todos os domingos
create function app.esperadas() returns table(dia date, turno text, professor_id uuid, fechada_em timestamptz) language sql stable security definer set search_path='' as $$
  select e.dia,e.turno,e.professor_id,k.fechada_em from (
    select distinct d.d dia, c.turno, c.professor_id from app.domingos() d(d) join public.criancas c on c.ativa and c.professor_id is not null and c.professor_desde<=d.d
    union select k.dia,k.turno,k.professor_id from public.chamadas k where exists(select 1 from public.presencas x where x.dia=k.dia and x.turno=k.turno and x.professor_id=k.professor_id)) e
  left join public.chamadas k using(dia,turno,professor_id)
  where not exists(select 1 from public.sem_programacao s where s.dia=e.dia and s.turno=e.turno) and (e.dia<app.hoje() or (now() at time zone 'America/Manaus')::time >= case e.turno when 'manha' then time '07:00' else time '15:30' end) $$;

-- confere a pessoa e o domingo; professor só mexe na própria chamada
create function app.chamada_de(d date, t text, p uuid) returns uuid language plpgsql stable security definer set search_path='' as $$
declare e public.equipe := app.eu(); a uuid := coalesce(p,e.id); begin
  if e.papel='professor' and a<>e.id then raise exception 'Você não tem permissão para isso.' using errcode='42501'; end if;
  if t is null or t not in ('manha','tarde') or d is null or extract(dow from d)<>0 then raise exception 'Escolha um domingo.'; end if;
  if d>app.hoje() then raise exception 'Este domingo ainda não chegou.'; end if;
  if d<(select inicio_chamadas from app.ajustes) then raise exception 'As chamadas começaram depois desta data.'; end if;
  if not exists(select 1 from public.equipe where id=a) then raise exception 'Professor não encontrado.'; end if;
  return a; end $$;

create function public.k_minhas_chamadas() returns json language plpgsql stable security definer set search_path='' as $$
declare e public.equipe := app.eu(); begin
  return (select coalesce(json_agg(json_build_object('dia',x.dia,'turno',x.turno,'fechada',x.fechada_em is not null,'total',(select count(*) from app.lista(x.dia,x.turno,e.id)),
      'marcadas',(select count(*) from public.presencas p where p.dia=x.dia and p.turno=x.turno and p.professor_id=e.id)) order by x.dia desc,x.turno),'[]'::json)
    from (select * from app.esperadas() where professor_id=e.id order by dia desc,turno limit 110) x); end $$;

create function public.k_chamada(dia date, turno text, prof uuid default null) returns json language plpgsql stable security definer set search_path='' as $$
declare a uuid := app.chamada_de(dia,turno,prof); begin
  return json_build_object('dia',dia,'turno',turno,'professor',a,'nome',(select e.nome from public.equipe e where e.id=a),'sala',(select e.sala_id from public.equipe e where e.id=a),
    'sem',exists(select 1 from public.sem_programacao s where s.dia=$1 and s.turno=$2),
    'fechada_em',(select k.fechada_em from public.chamadas k where k.dia=$1 and k.turno=$2 and k.professor_id=a),
    'linhas',(select coalesce(json_agg(json_build_object('id',c.id,'nome',c.nome,'sala',app.sala(c),'saude',c.saude,'de',c.turno,'extra',l.extra,'situacao',x.situacao,'chegou',to_char(x.chegou,'HH24:MI'),'atraso',coalesce(x.atraso,0),'motivo',coalesce(x.motivo,''),'obs',coalesce(x.obs,'')) order by l.extra, lower(c.nome)),'[]'::json)
      from app.lista($1,$2,a) l join public.criancas c on c.id=l.crianca_id left join public.presencas x on x.crianca_id=c.id and x.dia=$1 and x.turno=$2)); end $$;

-- chegou: null guarda a hora do toque (só no dia e durante a programação); '' = chegou na hora; 'HH:MM' = corrigido
create function public.k_marcar(dia date, turno text, prof uuid, c uuid, situacao text, chegou text default null, motivo text default '', obs text default '') returns void language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.eu(); a uuid := app.chamada_de(dia,turno,prof); o public.presencas; h time; ag timestamp := now() at time zone 'America/Manaus'; k public.criancas; antes text; depois text; begin
  if exists(select 1 from public.sem_programacao s where s.dia=$1 and s.turno=$2) then raise exception 'Neste horário não houve programação.'; end if;
  insert into public.chamadas(dia,turno,professor_id) values($1,$2,a) on conflict do nothing;
  perform 1 from public.chamadas q where q.dia=$1 and q.turno=$2 and q.professor_id=a and q.fechada_em is null for update;
  if not found then raise exception 'Esta chamada está fechada. Reabra para corrigir.'; end if;
  select * into k from public.criancas x where x.id=c; select * into o from public.presencas x where x.crianca_id=c and x.dia=$1 and x.turno=$2;
  if o.crianca_id is not null and o.professor_id<>a then raise exception 'Esta criança já está na chamada de outro professor.'; end if;
  if k.id is null or (o.crianca_id is null and not exists(select 1 from app.lista($1,$2,a) l where l.crianca_id=c)
      and not (k.ativa and (e.papel<>'professor' or app.sala(k) in (select app.sala(y) from public.criancas y where y.professor_id=a and y.ativa union select q.sala_id from public.equipe q where q.id=a)))) then raise exception 'Criança não encontrada.'; end if;
  antes := case o.situacao when 'presente' then 'Presente'||case when o.atraso>0 then ', atraso de '||o.atraso||' min' else '' end when 'faltou' then 'Faltou'||case when o.motivo<>'' then ', com motivo' else '' end end;
  if coalesce($5,'')='' then delete from public.presencas x where x.crianca_id=c and x.dia=$1 and x.turno=$2;
  else
    if $5 not in ('presente','faltou') then raise exception 'Marque presente ou faltou.'; end if;
    if $5='presente' then
      if $6 is null then h := case when o.situacao='presente' then o.chegou when $1=ag::date and ag::time between (case $2 when 'manha' then time '06:00' else time '14:30' end) and (case $2 when 'manha' then time '09:50' else time '18:20' end) then date_trunc('minute',ag)::time end;
      elsif $6<>'' then
        begin h := $6::time; exception when others then raise exception 'Confira a hora.'; end;
        if h not between (case $2 when 'manha' then time '06:00' else time '14:30' end) and (case $2 when 'manha' then time '09:50' else time '18:20' end) then raise exception 'A hora precisa ser dentro da programação.'; end if;
      end if; end if;
    insert into public.presencas(crianca_id,dia,turno,professor_id,situacao,chegou,motivo,obs,por) values(c,$1,$2,a,$5,h,case when $5='faltou' then coalesce($7,'') else '' end,trim(coalesce($8,'')),e.id)
      on conflict on constraint presencas_pkey do update set situacao=excluded.situacao,chegou=excluded.chegou,motivo=excluded.motivo,obs=excluded.obs,por=excluded.por,em=now();
  end if;
  if o.crianca_id is not null then
    select case x.situacao when 'presente' then 'Presente'||case when x.atraso>0 then ', atraso de '||x.atraso||' min' else '' end else 'Faltou'||case when x.motivo<>'' then ', com motivo' else '' end end into depois from public.presencas x where x.crianca_id=c and x.dia=$1 and x.turno=$2;
    perform app.anota(c,'crianca',e.id,'Presença '||app.txt($1,$2),antes,coalesce(depois,'Sem marcação')); end if; end $$;

create function public.k_fechar(dia date, turno text, prof uuid, fechar boolean) returns void language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.eu(); a uuid := app.chamada_de(dia,turno,prof); f int; begin
  if fechar then
    select count(*) into f from app.lista($1,$2,a) l where not exists(select 1 from public.presencas x where x.crianca_id=l.crianca_id and x.dia=$1 and x.turno=$2);
    if f>0 then raise exception '%', case when f=1 then 'Falta marcar 1 criança.' else 'Falta marcar '||f||' crianças.' end; end if;
    if not exists(select 1 from app.lista($1,$2,a)) then raise exception 'Não há crianças nesta chamada.'; end if;
    update public.chamadas k set fechada_em=now(),fechada_por=e.id where k.dia=$1 and k.turno=$2 and k.professor_id=a and k.fechada_em is null;
    if found then perform app.anota(a,'equipe',e.id,'Chamada '||app.txt($1,$2),'Aberta','Registrada'); end if;
  else
    update public.chamadas k set fechada_em=null,fechada_por=null,reaberta=least(k.reaberta+1,30000) where k.dia=$1 and k.turno=$2 and k.professor_id=a and k.fechada_em is not null;
    if found then perform app.anota(a,'equipe',e.id,'Chamada '||app.txt($1,$2),'Registrada','Reaberta'); end if; end if; end $$;

-- crianças da mesma sala que podem ter vindo em outro horário: só o nome
create function public.k_outras(dia date, turno text, prof uuid) returns json language plpgsql stable security definer set search_path='' as $$
declare a uuid := app.chamada_de(dia,turno,prof); begin
  return (select coalesce(json_agg(json_build_object('id',c.id,'nome',c.nome,'turno',c.turno,'sala',app.sala(c)) order by lower(c.nome)),'[]'::json) from public.criancas c
    where c.ativa and app.sala(c) in (select app.sala(y) from public.criancas y where y.professor_id=a and y.ativa union select q.sala_id from public.equipe q where q.id=a)
      and not exists(select 1 from public.presencas x where x.crianca_id=c.id and x.dia=$1 and x.turno=$2) and not exists(select 1 from app.lista($1,$2,a) l where l.crianca_id=c.id)); end $$;

create function public.k_sem_programacao(dia date, turno text, sem boolean, motivo text default '') returns void language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.exige('admin','secretaria'); begin
  if dia is null or extract(dow from dia)<>0 or turno not in ('manha','tarde') then raise exception 'Escolha um domingo.'; end if;
  if sem then insert into public.sem_programacao values($1,$2,trim(coalesce($4,'')),e.id) on conflict on constraint sem_programacao_pkey do update set motivo=excluded.motivo,por=excluded.por,em=now();
  else delete from public.sem_programacao s where s.dia=$1 and s.turno=$2; end if; end $$;

create function public.k_presenca(dia date, turno text) returns json language plpgsql stable security definer set search_path='' as $$
begin perform app.exige('admin','secretaria');
  return json_build_object('inicio',(select inicio_chamadas from app.ajustes),'sem',(select json_build_object('motivo',s.motivo) from public.sem_programacao s where s.dia=$1 and s.turno=$2),
    'sem_professor',(select count(*) from public.criancas c where c.ativa and c.professor_id is null),
    'professores',(select coalesce(json_agg(json_build_object('id',q.id,'nome',q.nome,'whatsapp',q.whatsapp,'sala',q.sala_id,'fechada_em',x.fechada_em,'total',(select count(*) from app.lista($1,$2,q.id)),
        'presentes',(select count(*) from public.presencas p where p.dia=$1 and p.turno=$2 and p.professor_id=q.id and p.situacao='presente'),'faltas',(select count(*) from public.presencas p where p.dia=$1 and p.turno=$2 and p.professor_id=q.id and p.situacao='faltou'),
        'atrasos',(select count(*) from public.presencas p where p.dia=$1 and p.turno=$2 and p.professor_id=q.id and p.atraso>0)) order by x.fechada_em is not null, lower(q.nome)),'[]'::json)
      from app.esperadas() x join public.equipe q on q.id=x.professor_id where x.dia=$1 and x.turno=$2),
    'pendentes',(select coalesce(json_agg(json_build_object('dia',x.dia,'turno',x.turno,'id',q.id,'nome',q.nome,'sala',q.sala_id,'whatsapp',q.whatsapp) order by x.dia desc,x.turno,lower(q.nome)),'[]'::json) from app.esperadas() x join public.equipe q on q.id=x.professor_id where x.fechada_em is null)); end $$;

create function public.k_faltas() returns json language plpgsql stable security definer set search_path='' as $$
declare e public.equipe := app.eu(); ini date := make_date(date_part('year',app.hoje())::int,1,1); begin
  return (select coalesce(json_agg(json_build_object('id',c.id,'nome',c.nome,'sala',app.sala(c),'turno',c.turno,'professor',(select nome from public.equipe where id=c.professor_id),'professor_id',c.professor_id,
      'seguidas',f.seguidas,'ano',f.ano,'justificadas',f.justificadas,'atrasos',f.atrasos,'ultima',f.ultima,'motivo',f.motivo,'obs',f.obs,'anotado',(select max(em) from public.acompanhamentos m where m.crianca_id=c.id)) order by f.seguidas desc,f.ano desc,lower(c.nome)),'[]'::json)
    from public.criancas c join lateral (select u.ultima, count(*) filter (where not d.veio and (u.ultima is null or d.dia>u.ultima)) seguidas, count(*) filter (where not d.veio and d.dia>=ini) ano,
        count(*) filter (where not d.veio and d.dia>=ini and d.motivo<>'') justificadas, count(*) filter (where d.veio and d.atraso>0 and d.dia>=ini) atrasos,
        (array_agg(d.motivo order by d.dia desc) filter (where not d.veio))[1] motivo, (array_agg(d.obs order by d.dia desc) filter (where not d.veio))[1] obs
      from app.dias d, (select max(z.dia) filter (where z.veio) ultima from app.dias z where z.crianca_id=c.id) u where d.crianca_id=c.id group by u.ultima) f on true
    where c.ativa and (e.papel in ('admin','secretaria') or c.professor_id=e.id) and (f.ano>0 or f.seguidas>0 or f.atrasos>0)); end $$;

create function app.pode_ver(e public.equipe, c uuid) returns void language plpgsql stable security definer set search_path='' as $$ begin
  if not exists(select 1 from public.criancas x where x.id=c and (e.papel in ('admin','secretaria') or (x.professor_id=e.id and x.ativa))) then raise exception 'Você não tem permissão para isso.' using errcode='42501'; end if; end $$;

create function public.k_frequencia(c uuid, ano int) returns json language plpgsql stable security definer set search_path='' as $$
declare e public.equipe := app.eu(); begin perform app.pode_ver(e,c);
  return (select json_build_object('id',k.id,'nome',k.nome,'nascimento',k.nascimento,'sala',app.sala(k),'turno',k.turno,'inicio',(select inicio_chamadas from app.ajustes),
    'dias',(select coalesce(json_agg(json_build_object('dia',d.dia,'veio',d.veio,'atraso',d.atraso,'motivo',d.motivo,'obs',d.obs,'outro',d.outro) order by d.dia),'[]'::json) from app.dias d where d.crianca_id=k.id and date_part('year',d.dia)=$2),
    'sem',(select coalesce(json_agg(s.dia),'[]'::json) from public.sem_programacao s where s.turno=k.turno and date_part('year',s.dia)=$2),
    'notas',(select coalesce(json_agg(json_build_object('id',m.id,'texto',m.texto,'em',m.em,'mudado_em',m.mudado_em,'autor',coalesce(q.nome,'Alguém que já saiu'),'minha',m.autor_id=e.id or e.papel='admin') order by m.em desc),'[]'::json) from public.acompanhamentos m left join public.equipe q on q.id=m.autor_id where m.crianca_id=k.id)) from public.criancas k where k.id=c); end $$;

-- texto vazio apaga a anotação
create function public.k_anotar(c uuid, nota uuid, texto text) returns void language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.eu(); begin perform app.pode_ver(e,c);
  if nota is null then
    if length(trim(coalesce(texto,'')))<2 then raise exception 'Escreva a anotação.'; end if;
    insert into public.acompanhamentos(crianca_id,autor_id,texto) values(c,e.id,trim($3)); return; end if;
  if not exists(select 1 from public.acompanhamentos m where m.id=nota and m.crianca_id=c and (m.autor_id=e.id or e.papel='admin')) then raise exception 'Só quem escreveu pode mudar esta anotação.'; end if;
  if trim(coalesce(texto,''))='' then delete from public.acompanhamentos m where m.id=nota; else update public.acompanhamentos m set texto=trim($3),mudado_em=now() where m.id=nota; end if; end $$;

create function public.k_avisos() returns json language plpgsql stable security definer set search_path='' as $$
declare e public.equipe := app.eu(); begin
  return json_build_object('chamadas',(select count(*) from app.esperadas() x where x.fechada_em is null and (e.papel<>'professor' or x.professor_id=e.id)),
    'atencao',(select count(*) from json_array_elements(public.k_faltas()) j where (j->>'seguidas')::int>=2)); end $$;

create or replace function public.k_exportar() returns json language plpgsql stable security definer set search_path='' as $$
begin perform app.exige('admin');
  return json_build_object('gerado_em',now(),'versao',1,'salas',(select json_agg(x) from public.salas x),'equipe',(select coalesce(json_agg(to_jsonb(x)-'user_id'),'[]') from public.equipe x),'criancas',(select coalesce(json_agg(x),'[]') from public.criancas x),
   'responsaveis',(select coalesce(json_agg(to_jsonb(x)-'user_id'),'[]') from public.responsaveis x),'vinculos',(select coalesce(json_agg(x),'[]') from public.vinculos x),'termos',(select coalesce(json_agg(x),'[]') from public.termos x),'fotos',(select coalesce(json_agg(x),'[]') from public.fotos x),'historico',(select coalesce(json_agg(x),'[]') from public.historico x),'ajustes',(select json_agg(x) from app.ajustes x),'sem_programacao',(select coalesce(json_agg(x),'[]') from public.sem_programacao x),'chamadas',(select coalesce(json_agg(x),'[]') from public.chamadas x),'presencas',(select coalesce(json_agg(x),'[]') from public.presencas x),'acompanhamentos',(select coalesce(json_agg(x),'[]') from public.acompanhamentos x)); end $$;

-- quem pode chamar o quê
revoke all on app.dias from public;
revoke all on all functions in schema app from public;
do $$ declare f record; begin
  for f in select p.oid::regprocedure s, p.proname n from pg_proc p where p.pronamespace='public'::regnamespace and (p.proname like 'k\_%' or p.proname like 'srv\_%') loop
    execute format('revoke all on function %s from public, anon, authenticated', f.s);
    if f.n like 'k\_%' then execute format('grant execute on function %s to authenticated', f.s); else execute format('grant execute on function %s to service_role', f.s); end if;
  end loop; end $$;
