-- Simulação das sextas-feiras, 19h30 (pedido em 26/12/2026): mesmo QR semanal, só para quem estiver na lista de participantes.

-- Quem não está na lista também pode registrar. O QR vale das 18h30 às 20h30.

alter table public.equipe add column simulacao boolean not null default false;

do $$ declare t text; c text; begin foreach t in array array['app.qr_reuniao','public.reunioes','public.presencas_equipe'] loop

  for c in select conname from pg_constraint where conrelid=t::regclass and contype='c' and (pg_get_constraintdef(oid) ilike '%turno%' or pg_get_constraintdef(oid) ilike '%dow%') loop execute format('alter table %s drop constraint %I',t,c); end loop;

  execute format('alter table %s add constraint dia_e_turno check (turno in (''manha'',''tarde'',''simulacao'') and extract(dow from dia)=case turno when ''simulacao'' then 5 else 0 end)',t); end loop; end $$;

create or replace function app.txt(d date, t text) returns text language sql immutable set search_path='' as $$ select to_char(d,'DD/MM/YYYY')||case t when 'manha' then ', manhã' when 'tarde' then ', tarde' else ', simulação' end $$;

create or replace function app.atraso_reuniao(turno text, chegou time) returns int language sql immutable set search_path='' as
$$ select case when chegou is null then 0 else greatest(0, floor(extract(epoch from (chegou - case turno when 'manha' then time '07:00' when 'tarde' then time '15:30' else time '19:30' end))/60)::int) end $$;

create or replace function app.confere_reuniao(d date, t text, futuro boolean) returns void language plpgsql stable security definer set search_path='' as $$ begin
  if t is null or t not in ('manha','tarde','simulacao') or d is null then raise exception 'Escolha o dia da reunião.'; end if;
  if extract(dow from d)<>(case t when 'simulacao' then 5 else 0 end) then raise exception '%', case t when 'simulacao' then 'Escolha uma sexta-feira.' else 'Escolha um domingo.' end; end if;
  if d>app.hoje()+(case when futuro then 28 else 0 end) then raise exception 'Este dia ainda não chegou.'; end if;
  if d<(select inicio_chamadas-2 from app.ajustes) then raise exception 'Os registros começaram depois desta data.'; end if; end $$;

create or replace function public.k_qr_reuniao(dia date, turno text) returns text language plpgsql security definer set search_path='' as $$
declare c text; begin perform app.exige('admin','secretaria'); perform app.confere_reuniao($1,$2,true);
  if $1<app.hoje() then raise exception 'Este dia já passou.'; end if;
  insert into app.qr_reuniao values($1,$2,replace(gen_random_uuid()::text,'-','')) on conflict on constraint qr_reuniao_pkey do nothing;
  select q.codigo into c from app.qr_reuniao q where q.dia=$1 and q.turno=$2; return c; end $$;

create or replace function public.k_chegada(codigo text) returns json language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.eu(); q app.qr_reuniao; ag timestamp := now() at time zone 'America/Manaus'; p public.presencas_equipe; begin
  select * into q from app.qr_reuniao x where x.codigo=$1;
  if q.dia is null then raise exception 'Este QR não vale. Leia o QR desta semana.'; end if;
  select * into p from public.presencas_equipe x where x.equipe_id=e.id and x.dia=q.dia and x.turno=q.turno;
  if p.situacao is distinct from 'presente' then
    if q.dia<>ag::date then raise exception '%', case when q.dia>ag::date then 'Este QR é do dia '||to_char(q.dia,'DD/MM')||'. Leia no dia da reunião.' else 'Este QR é do dia '||to_char(q.dia,'DD/MM')||' e não vale mais. Leia o QR de hoje.' end; end if;
    if ag::time < (case q.turno when 'manha' then time '06:00' when 'tarde' then time '14:30' else time '18:30' end) then raise exception 'Ainda é cedo. O registro abre às %.', case q.turno when 'manha' then '6h' when 'tarde' then '14h30' else '18h30' end; end if;
    if ag::time > (case q.turno when 'manha' then time '08:00' when 'tarde' then time '16:30' else time '20:30' end) then raise exception 'O horário da reunião já passou. Fale com a secretaria.'; end if;
    if exists(select 1 from public.sem_programacao s where s.dia=q.dia and s.turno=q.turno) then raise exception 'Hoje não há programação neste horário.'; end if;
    insert into public.presencas_equipe(equipe_id,dia,turno,situacao,chegou,pelo_qr,por) values(e.id,q.dia,q.turno,'presente',date_trunc('minute',ag)::time,true,e.id)
      on conflict on constraint presencas_equipe_pkey do update set situacao='presente',chegou=excluded.chegou,motivo='',obs='',pelo_qr=true,por=excluded.por,em=now() returning * into p;
  end if;
  return json_build_object('dia',p.dia,'turno',p.turno,'chegou',to_char(p.chegou,'HH24:MI'),'atraso',p.atraso); end $$;

drop function app.reuniao_ano(uuid);

create function app.reuniao_ano(p uuid, simul boolean) returns json language sql stable security definer set search_path='' as $$
  with d as (select x.dia, bool_or(x.situacao='presente') veio, coalesce(max(x.atraso),0)>0 atrasou, coalesce(max(x.motivo),'')<>'' com_motivo from public.presencas_equipe x
    where x.equipe_id=p and (x.turno='simulacao')=simul and not exists(select 1 from public.sem_programacao s where s.dia=x.dia and s.turno=x.turno) group by x.dia), a as (select * from d where dia>=make_date(date_part('year',app.hoje())::int,1,1))
  select json_build_object('faltas',count(*) filter (where not veio),'justificadas',count(*) filter (where not veio and com_motivo),'atrasos',count(*) filter (where atrasou),'presentes',count(*) filter (where veio),
    'seguidas',(select count(*) from d where not veio and dia>coalesce((select max(z.dia) from d z where z.veio),'2000-01-01'))) from a $$;

create or replace function public.k_reuniao(dia date, turno text) returns json language plpgsql stable security definer set search_path='' as $$
begin perform app.exige('admin','secretaria');
  return json_build_object('inicio',(select inicio_chamadas from app.ajustes),'sem',exists(select 1 from public.sem_programacao s where s.dia=$1 and s.turno=$2),'encerrada_em',(select r.encerrada_em from public.reunioes r where r.dia=$1 and r.turno=$2),
    'pessoas',(select coalesce(json_agg(json_build_object('id',q.id,'nome',q.nome,'sala',q.sala_id,'situacao',x.situacao,'chegou',to_char(x.chegou,'HH24:MI'),'atraso',coalesce(x.atraso,0),'motivo',coalesce(x.motivo,''),'obs',coalesce(x.obs,''),'qr',coalesce(x.pelo_qr,false),'outra',exists(select 1 from public.presencas_equipe y where y.equipe_id=q.id and y.dia=$1 and y.turno<>$2 and y.situacao='presente'),'ano',app.reuniao_ano(q.id,$2='simulacao')) order by lower(q.nome)),'[]'::json)
      from public.equipe q left join public.presencas_equipe x on x.equipe_id=q.id and x.dia=$1 and x.turno=$2
      where x.equipe_id is not null or (q.situacao='aprovado' and case $2 when 'manha' then q.manha when 'tarde' then q.tarde else q.simulacao end and not exists(select 1 from public.reunioes r where r.dia=$1 and r.turno=$2)))); end $$;

create or replace function public.k_marcar_reuniao(dia date, turno text, p uuid, situacao text, chegou text default '', motivo text default '', obs text default '') returns void language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.exige('admin','secretaria'); o public.presencas_equipe; n public.presencas_equipe; h time; begin
  perform app.confere_reuniao($1,$2,false);
  if exists(select 1 from public.sem_programacao s where s.dia=$1 and s.turno=$2) then raise exception 'Neste horário não houve programação.'; end if;
  if not exists(select 1 from public.equipe q where q.id=$3) then raise exception 'Pessoa não encontrada.'; end if;
  select * into o from public.presencas_equipe x where x.equipe_id=$3 and x.dia=$1 and x.turno=$2;
  if coalesce($4,'')='' then delete from public.presencas_equipe x where x.equipe_id=$3 and x.dia=$1 and x.turno=$2;
  else
    if $4 not in ('presente','faltou') then raise exception 'Marque presente ou faltou.'; end if;
    if $4='presente' and coalesce($5,'')<>'' then
      begin h := $5::time; exception when others then raise exception 'Confira a hora.'; end;
      if h not between (case $2 when 'manha' then time '05:00' when 'tarde' then time '13:30' else time '17:30' end) and (case $2 when 'manha' then time '09:50' when 'tarde' then time '18:20' else time '23:00' end) then raise exception 'A hora precisa ser perto da reunião.'; end if; end if;
    insert into public.presencas_equipe(equipe_id,dia,turno,situacao,chegou,motivo,obs,por) values($3,$1,$2,$4,h,case when $4='faltou' then coalesce($6,'') else '' end,trim(coalesce($7,'')),e.id)
      on conflict on constraint presencas_equipe_pkey do update set situacao=excluded.situacao,chegou=excluded.chegou,motivo=excluded.motivo,obs=excluded.obs,por=excluded.por,em=now(),pelo_qr=public.presencas_equipe.pelo_qr and excluded.situacao='presente' and excluded.chegou is not distinct from public.presencas_equipe.chegou returning * into n;
  end if;
  if o.equipe_id is not null then perform app.anota($3,'equipe',e.id,'Reunião '||app.txt($1,$2),app.sit_reuniao(o),app.sit_reuniao(n)); end if; end $$;

create or replace function public.k_encerrar_reuniao(dia date, turno text) returns int language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.exige('admin','secretaria'); n int; ag timestamp := now() at time zone 'America/Manaus'; begin
  perform app.confere_reuniao($1,$2,false);
  if $1=ag::date and ag::time < (case $2 when 'manha' then time '07:01' when 'tarde' then time '15:31' else time '19:31' end) then raise exception 'A reunião ainda não começou.'; end if;
  if exists(select 1 from public.sem_programacao s where s.dia=$1 and s.turno=$2) then raise exception 'Neste horário não houve programação.'; end if;
  insert into public.reunioes(dia,turno,por) values($1,$2,e.id) on conflict on constraint reunioes_pkey do nothing;
  if not found then raise exception 'Esta reunião já foi encerrada.'; end if;
  insert into public.presencas_equipe(equipe_id,dia,turno,situacao,por) select q.id,$1,$2,'faltou',e.id from public.equipe q where q.situacao='aprovado' and case $2 when 'manha' then q.manha when 'tarde' then q.tarde else q.simulacao end on conflict do nothing;
  get diagnostics n = row_count; return n; end $$;

create or replace function public.k_minhas_reunioes() returns json language plpgsql stable security definer set search_path='' as $$
declare e public.equipe := app.eu(); begin
  return json_build_object('ano',app.reuniao_ano(e.id,false),'simula',e.simulacao,'ano_simulacao',app.reuniao_ano(e.id,true),'dias',(select coalesce(json_agg(json_build_object('dia',x.dia,'turno',x.turno,'situacao',x.situacao,'chegou',to_char(x.chegou,'HH24:MI'),'atraso',x.atraso,'motivo',x.motivo,'obs',x.obs) order by x.dia desc,x.turno),'[]'::json)
    from (select * from public.presencas_equipe y where y.equipe_id=e.id order by y.dia desc limit 60) x)); end $$;

create function public.k_quem_simula() returns json language plpgsql stable security definer set search_path='' as $$
begin perform app.exige('admin','secretaria');
  return (select coalesce(json_agg(json_build_object('id',q.id,'nome',q.nome,'sala',q.sala_id,'papel',q.papel,'manha',q.manha,'tarde',q.tarde,'simulacao',q.simulacao) order by lower(q.nome)),'[]'::json) from public.equipe q where q.situacao='aprovado'); end $$;
create function public.k_simula(p uuid, sim boolean) returns void language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.exige('admin','secretaria'); a boolean; begin
  select q.simulacao into a from public.equipe q where q.id=$1 and q.situacao='aprovado' for update; if a is null then raise exception 'Pessoa não encontrada.'; end if;
  update public.equipe q set simulacao=coalesce(sim,false) where q.id=$1;
  perform app.anota($1,'equipe',e.id,'Simulação de sexta',case when a then 'Participa' else 'Não participa' end,case when sim then 'Participa' else 'Não participa' end); end $$;

-- quem pode chamar o quê
revoke all on all functions in schema app from public;
do $$ declare f record; begin
  for f in select p.oid::regprocedure s, p.proname n from pg_proc p where p.pronamespace='public'::regnamespace and (p.proname like 'k\_%' or p.proname like 'srv\_%') loop
    execute format('revoke all on function %s from public, anon, authenticated', f.s);
    if f.n like 'k\_%' then execute format('grant execute on function %s to authenticated', f.s); else execute format('grant execute on function %s to service_role', f.s); end if;
  end loop; end $$;
