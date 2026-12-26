-- QR por sala, chegada pela família e aviso de falta (26/12/2026).
-- O QR é novo a cada domingo e só vale no dia. A família registra a chegada; quem confirma a presença é o professor.
-- A família avisa a falta antes ou explica depois, e pode dizer "ela veio" até 14 dias depois do domingo.
create table app.qr_sala(dia date not null check (extract(dow from dia)=0), sala_id text not null references public.salas(id), codigo text not null unique, primary key(dia,sala_id)); alter table app.qr_sala enable row level security;
create table public.chegadas(crianca_id uuid not null references public.criancas(id) on delete cascade, dia date not null, turno text not null check (turno in ('manha','tarde')), hora time not null, sala_id text, conta uuid references public.contas_familia(user_id) on delete set null, em timestamptz not null default now(), primary key(crianca_id,dia,turno));
create index on public.chegadas(dia,turno);
create table public.avisos_falta(crianca_id uuid not null references public.criancas(id) on delete cascade, dia date not null check (extract(dow from dia)=0), veio boolean not null default false, motivo text not null default '' check (motivo in ('','doenca','viagem','familia','outro')),
  obs text not null default '' check (length(obs)<=300), quem text not null, conta uuid references public.contas_familia(user_id) on delete set null, em timestamptz not null default now(), primary key(crianca_id,dia));
create index on public.avisos_falta(dia);
do $$ declare t text; begin foreach t in array array['chegadas','avisos_falta'] loop
  execute format('alter table public.%I enable row level security', t); execute format('revoke all on public.%I from anon, authenticated', t); end loop; end $$;

create function public.k_qr_salas(dia date) returns json language plpgsql security definer set search_path='' as $$ begin perform app.exige('admin','secretaria');
  if $1 is null or extract(dow from $1)<>0 or $1<app.hoje() or $1>app.hoje()+28 then raise exception 'Escolha um dos próximos domingos.'; end if;
  insert into app.qr_sala select $1,s.id,replace(gen_random_uuid()::text,'-','') from public.salas s on conflict on constraint qr_sala_pkey do nothing;
  return (select json_agg(json_build_object('sala',q.sala_id,'codigo',q.codigo) order by s.ordem) from app.qr_sala q join public.salas s on s.id=q.sala_id where q.dia=$1); end $$;

create function app.le_sala(codigo text, out q app.qr_sala, out turno text, out hora time) language plpgsql stable security definer set search_path='' as $$
declare ag timestamp := now() at time zone 'America/Manaus'; begin
  select * into q from app.qr_sala x where x.codigo=$1; hora := date_trunc('minute',ag)::time;
  if q.dia is null then raise exception 'Este QR não vale. Leia o QR que está na porta da sala.'; end if;
  if q.dia>ag::date then raise exception 'Este QR é do domingo %. Leia no dia.', to_char(q.dia,'DD/MM'); end if;
  if q.dia<ag::date then raise exception 'Este QR é do domingo % e não vale mais. Leia o QR de hoje.', to_char(q.dia,'DD/MM'); end if;
  turno := case when ag::time between time '06:00' and time '09:50' then 'manha' when ag::time between time '14:30' and time '18:20' then 'tarde' end;
  if turno is null then raise exception 'Fora do horário. O registro abre das 6h às 9h50 e das 14h30 às 18h20.'; end if;
  if exists(select 1 from public.sem_programacao s where s.dia=q.dia and s.turno=le_sala.turno) then raise exception 'Hoje não há programação neste horário.'; end if; end $$;

create function public.k_ler_sala(codigo text) returns json language plpgsql stable security definer set search_path='' as $$
declare f public.contas_familia := app.fam(); l record; begin select * into l from app.le_sala($1);
  return json_build_object('dia',(l.q).dia,'turno',l.turno,'sala',(l.q).sala_id,'filhos',(select coalesce(json_agg(json_build_object('id',k.id,'nome',k.nome,'sala',app.sala(k),'chegou',(select to_char(c.hora,'HH24:MI') from public.chegadas c where c.crianca_id=k.id and c.dia=(l.q).dia and c.turno=l.turno)) order by k.nascimento),'[]'::json) from public.criancas k where app.meu_filho(f.user_id,k.id)),
    'pedidos',(select count(*) from public.cadastros_familia p where p.conta=f.user_id and p.situacao in ('pendente','ajuste'))); end $$;
create function public.k_chegou(codigo text, filhos uuid[]) returns void language plpgsql security definer set search_path='' as $$
declare f public.contas_familia := app.fam(); l record; c uuid; begin select * into l from app.le_sala($1);
  if coalesce(array_length(filhos,1),0) not between 1 and 20 then raise exception 'Escolha quem veio.'; end if;
  foreach c in array filhos loop if not app.meu_filho(f.user_id,c) then raise exception 'Você não tem permissão para isso.' using errcode='42501'; end if;
    insert into public.chegadas(crianca_id,dia,turno,hora,sala_id,conta) values(c,(l.q).dia,l.turno,l.hora,(l.q).sala_id,f.user_id) on conflict on constraint chegadas_pkey do nothing;
    delete from public.avisos_falta a where a.crianca_id=c and a.dia=(l.q).dia; end loop; end $$;
-- tocou na criança errada
create function public.k_nao_chegou(codigo text, c uuid) returns void language plpgsql security definer set search_path='' as $$
declare f public.contas_familia := app.fam(); l record; begin select * into l from app.le_sala($1);
  if not app.meu_filho(f.user_id,c) then raise exception 'Você não tem permissão para isso.' using errcode='42501'; end if;
  if exists(select 1 from public.presencas p where p.crianca_id=c and p.dia=(l.q).dia and p.turno=l.turno and p.situacao='presente') then raise exception 'O professor já confirmou. Fale com ele.'; end if;
  delete from public.chegadas x where x.crianca_id=c and x.dia=(l.q).dia and x.turno=l.turno; end $$;

-- tipo: 'falta' (não vai ou não foi), 'veio' (acabou indo) ou '' (tirar o aviso)
create function public.k_avisar(c uuid, dia date, tipo text, motivo text default '', obs text default '') returns void language plpgsql security definer set search_path='' as $$
declare f public.contas_familia := app.fam(); p public.presencas; begin
  if not app.meu_filho(f.user_id,c) then raise exception 'Você não tem permissão para isso.' using errcode='42501'; end if;
  if $2 is null or extract(dow from $2)<>0 or $2>app.hoje()+60 then raise exception 'Escolha um domingo.'; end if;
  if $2<app.hoje()-14 then raise exception 'Este domingo já passou há mais de 14 dias. Fale com a secretaria.'; end if;
  if coalesce(tipo,'')='' then delete from public.avisos_falta a where a.crianca_id=c and a.dia=$2; return; end if;
  if tipo not in ('falta','veio') then raise exception 'Escolha uma opção.'; end if;
  if tipo='veio' and $2>app.hoje() then raise exception 'Este domingo ainda não chegou.'; end if;
  if tipo='falta' and exists(select 1 from app.dias d where d.crianca_id=c and d.dia=$2 and d.veio) then raise exception 'O professor registrou presença neste dia. Fale com a secretaria.'; end if;
  insert into public.avisos_falta(crianca_id,dia,veio,motivo,obs,quem,conta) values(c,$2,tipo='veio',case when tipo='falta' then coalesce($4,'') else '' end,trim(coalesce($5,'')),f.nome,f.user_id)
    on conflict on constraint avisos_falta_pkey do update set veio=excluded.veio,motivo=excluded.motivo,obs=excluded.obs,quem=excluded.quem,conta=excluded.conta,em=now();
  if tipo='falta' then for p in select * from public.presencas x where x.crianca_id=c and x.dia=$2 and x.situacao='faltou' and x.motivo='' loop
      update public.presencas x set motivo=coalesce($4,''),obs=case when x.obs='' then trim(coalesce($5,'')) else x.obs end where x.crianca_id=c and x.dia=$2 and x.turno=p.turno;
      if coalesce($4,'')<>'' then perform app.anota(c,'crianca',null,'Presença '||app.txt($2,p.turno)||', motivo dado por '||f.nome,'Faltou','Faltou, com motivo'); end if; end loop; end if; end $$;

-- a família diz que veio e a chamada diz que faltou
create function app.divergencias() returns table(crianca_id uuid, dia date, turno text, professor_id uuid) language sql stable security definer set search_path='' as $$
  select p.crianca_id,p.dia,p.turno,p.professor_id from public.presencas p join app.dias d on d.crianca_id=p.crianca_id and d.dia=p.dia and not d.veio where p.situacao='faltou' and p.dia>=app.hoje()-60
    and (exists(select 1 from public.avisos_falta a where a.crianca_id=p.crianca_id and a.dia=p.dia and a.veio) or exists(select 1 from public.chegadas c where c.crianca_id=p.crianca_id and c.dia=p.dia)) $$;
-- secretaria corrigiu o contato na ficha: a conta da família acompanha
create function app.conta_acompanha() returns trigger language plpgsql security definer set search_path='' as $$ begin
  if new.user_id is not null then update public.contas_familia x set nome=new.nome,whatsapp=coalesce(new.whatsapp,x.whatsapp) where x.user_id=new.user_id and (x.nome,x.whatsapp) is distinct from (new.nome,coalesce(new.whatsapp,x.whatsapp)); end if; return new; end $$;
create trigger conta_acompanha after update of nome,whatsapp on public.responsaveis for each row execute function app.conta_acompanha();
create function public.k_confirmar_chegadas(dia date, turno text, prof uuid default null) returns int language plpgsql security definer set search_path='' as $$
declare a uuid := app.chamada_de(dia,turno,prof); c uuid; n int := 0; begin
  for c in select l.crianca_id from app.lista($1,$2,a) l join public.chegadas x on x.crianca_id=l.crianca_id and x.dia=$1 and x.turno=$2 where not exists(select 1 from public.presencas p where p.crianca_id=l.crianca_id and p.dia=$1 and p.turno=$2) loop
    perform public.k_marcar($1,$2,a,c,'presente'); n := n+1; end loop; return n; end $$;

create or replace function public.k_marcar(dia date, turno text, prof uuid, c uuid, situacao text, chegou text default null, motivo text default '', obs text default '') returns void language plpgsql security definer set search_path='' as $$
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
  -- falta sem motivo escrito: usa o aviso da família
  if $5='faltou' and coalesce($7,'')='' and coalesce($8,'')='' and o.situacao is distinct from 'faltou' then select a1.motivo,a1.obs into $7,$8 from public.avisos_falta a1 where a1.crianca_id=c and a1.dia=$1 and not a1.veio; end if;
  if coalesce($5,'')='' then delete from public.presencas x where x.crianca_id=c and x.dia=$1 and x.turno=$2;
  else
    if $5 not in ('presente','faltou') then raise exception 'Marque presente ou faltou.'; end if;
    if $5='presente' then
      if $6 is null then h := case when o.situacao='presente' then o.chegou when exists(select 1 from public.chegadas z where z.crianca_id=c and z.dia=$1 and z.turno=$2) then (select z.hora from public.chegadas z where z.crianca_id=c and z.dia=$1 and z.turno=$2) when $1=ag::date and ag::time between (case $2 when 'manha' then time '06:00' else time '14:30' end) and (case $2 when 'manha' then time '09:50' else time '18:20' end) then date_trunc('minute',ag)::time end;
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

create or replace function public.k_chamada(dia date, turno text, prof uuid default null) returns json language plpgsql stable security definer set search_path='' as $$
declare a uuid := app.chamada_de(dia,turno,prof); begin
  return json_build_object('dia',dia,'turno',turno,'professor',a,'nome',(select e.nome from public.equipe e where e.id=a),'sala',(select e.sala_id from public.equipe e where e.id=a),
    'sem',exists(select 1 from public.sem_programacao s where s.dia=$1 and s.turno=$2),
    'fechada_em',(select k.fechada_em from public.chamadas k where k.dia=$1 and k.turno=$2 and k.professor_id=a),
    'chegaram',(select coalesce(json_agg(json_build_object('id',c.id,'nome',c.nome,'sala',app.sala(c),'de',c.turno,'hora',to_char(z.hora,'HH24:MI')) order by z.hora),'[]'::json) from public.chegadas z join public.criancas c on c.id=z.crianca_id where z.dia=$1 and z.turno=$2 and c.ativa
        and app.sala(c) in (select app.sala(y) from public.criancas y where y.professor_id=a and y.ativa union select q.sala_id from public.equipe q where q.id=a) and (c.turno<>$2 or c.professor_id is null)
        and not exists(select 1 from public.presencas x where x.crianca_id=c.id and x.dia=$1 and x.turno=$2) and not exists(select 1 from app.lista($1,$2,a) l where l.crianca_id=c.id)),
    'linhas',(select coalesce(json_agg(json_build_object('id',c.id,'nome',c.nome,'sala',app.sala(c),'saude',c.saude,'imagem',app.termo(c.id,'imagem'),'de',c.turno,'extra',l.extra,'situacao',x.situacao,'chegou',to_char(x.chegou,'HH24:MI'),'atraso',coalesce(x.atraso,0),'motivo',coalesce(x.motivo,''),'obs',coalesce(x.obs,''),'chegada',(select to_char(z.hora,'HH24:MI') from public.chegadas z where z.crianca_id=c.id and z.dia=$1 and z.turno=$2),'aviso',(select json_build_object('veio',v.veio,'motivo',v.motivo,'obs',v.obs,'quem',v.quem) from public.avisos_falta v where v.crianca_id=c.id and v.dia=$1)) order by l.extra, lower(c.nome)),'[]'::json)
      from app.lista($1,$2,a) l join public.criancas c on c.id=l.crianca_id left join public.presencas x on x.crianca_id=c.id and x.dia=$1 and x.turno=$2)); end $$;

create or replace function public.k_minhas_chamadas() returns json language plpgsql stable security definer set search_path='' as $$
declare e public.equipe := app.eu(); begin
  return (select coalesce(json_agg(json_build_object('dia',x.dia,'turno',x.turno,'fechada',x.fechada_em is not null,'total',(select count(*) from app.lista(x.dia,x.turno,e.id)),
      'diverge',(select count(*) from app.divergencias() v where v.dia=x.dia and v.turno=x.turno and v.professor_id=e.id),'marcadas',(select count(*) from public.presencas p where p.dia=x.dia and p.turno=x.turno and p.professor_id=e.id)) order by x.dia desc,x.turno),'[]'::json)
    from (select * from app.esperadas() where professor_id=e.id order by dia desc,turno limit 110) x); end $$;

create or replace function public.k_presenca(dia date, turno text) returns json language plpgsql stable security definer set search_path='' as $$
begin perform app.exige('admin','secretaria');
  return json_build_object('inicio',(select inicio_chamadas from app.ajustes),'sem',(select json_build_object('motivo',s.motivo) from public.sem_programacao s where s.dia=$1 and s.turno=$2),
    'sem_professor',(select count(*) from public.criancas c where c.ativa and c.professor_id is null),
    'chegaram',(select coalesce(json_agg(json_build_object('nome',c.nome,'sala',app.sala(c),'hora',to_char(z.hora,'HH24:MI'),'professor',(select nome from public.equipe where id=c.professor_id)) order by lower(c.nome)),'[]'::json) from public.chegadas z join public.criancas c on c.id=z.crianca_id where z.dia=$1 and z.turno=$2 and not exists(select 1 from public.presencas x where x.crianca_id=c.id and x.dia=$1 and x.turno=$2)),
    'diverge',(select coalesce(json_agg(json_build_object('nome',c.nome,'dia',v.dia,'turno',v.turno,'id',v.professor_id,'professor',(select nome from public.equipe where id=v.professor_id)) order by v.dia desc,lower(c.nome)),'[]'::json) from app.divergencias() v join public.criancas c on c.id=v.crianca_id),
    'avisadas',(select count(*) from public.avisos_falta v join public.criancas c on c.id=v.crianca_id where v.dia=$1 and c.turno=$2 and c.ativa and not v.veio),
    'professores',(select coalesce(json_agg(json_build_object('id',q.id,'nome',q.nome,'whatsapp',q.whatsapp,'sala',q.sala_id,'fechada_em',x.fechada_em,'total',(select count(*) from app.lista($1,$2,q.id)),
        'presentes',(select count(*) from public.presencas p where p.dia=$1 and p.turno=$2 and p.professor_id=q.id and p.situacao='presente'),'faltas',(select count(*) from public.presencas p where p.dia=$1 and p.turno=$2 and p.professor_id=q.id and p.situacao='faltou'),
        'atrasos',(select count(*) from public.presencas p where p.dia=$1 and p.turno=$2 and p.professor_id=q.id and p.atraso>0)) order by x.fechada_em is not null, lower(q.nome)),'[]'::json)
      from app.esperadas() x join public.equipe q on q.id=x.professor_id where x.dia=$1 and x.turno=$2),
    'pendentes',(select coalesce(json_agg(json_build_object('dia',x.dia,'turno',x.turno,'id',q.id,'nome',q.nome,'sala',q.sala_id,'whatsapp',q.whatsapp) order by x.dia desc,x.turno,lower(q.nome)),'[]'::json) from app.esperadas() x join public.equipe q on q.id=x.professor_id where x.fechada_em is null)); end $$;

create or replace function public.k_familia() returns json language plpgsql stable security definer set search_path='' as $$
declare f public.contas_familia := app.fam(); begin
  return json_build_object('nome',f.nome,'whatsapp',f.whatsapp,'hoje',app.hoje(),'inicio',(select inicio_chamadas from app.ajustes),'termo',app.versao_termo(),'salas',(select json_agg(s order by s.ordem) from public.salas s),
    'criancas',(select coalesce(json_agg(json_build_object('id',k.id,'nome',k.nome,'nascimento',k.nascimento,'turno',k.turno,'sala',app.sala(k),'saude',k.saude,'imagem',app.termo(k.id,'imagem'),'autoriza_foto',app.termo(k.id,'foto'),
        'professor',(select split_part(q.nome,' ',1) from public.equipe q where q.id=k.professor_id),
        'avisos',(select coalesce(json_agg(json_build_object('dia',v.dia,'veio',v.veio,'motivo',v.motivo,'obs',v.obs,'quem',v.quem) order by v.dia),'[]'::json) from public.avisos_falta v where v.crianca_id=k.id and v.dia>=app.hoje()-90),'chegadas',(select coalesce(json_agg(z.dia),'[]'::json) from public.chegadas z where z.crianca_id=k.id and z.dia>=app.hoje()-90),'diverge',(select coalesce(json_agg(v.dia),'[]'::json) from app.divergencias() v where v.crianca_id=k.id),
        'sem',(select coalesce(json_agg(s.dia),'[]'::json) from public.sem_programacao s where s.turno=k.turno and s.dia>=app.hoje()-90),
        'dias',(select coalesce(json_agg(json_build_object('dia',d.dia,'veio',d.veio,'atraso',d.atraso) order by d.dia desc),'[]'::json) from (select * from app.dias z where z.crianca_id=k.id order by z.dia desc limit 12) d)) order by k.nascimento),'[]'::json)
      from public.criancas k where app.meu_filho(f.user_id,k.id)),
    'pedidos',(select coalesce(json_agg(json_build_object('id',p.id,'nome',p.nome,'nascimento',p.nascimento,'turno',p.turno,'saude',p.saude,'parentesco',p.parentesco,'descricao',p.descricao,'outros',p.outros,'imagem',p.imagem,'foto',p.foto,'situacao',p.situacao,'recado',p.recado) order by p.criado_em),'[]'::json)
      from public.cadastros_familia p where p.conta=f.user_id and p.situacao<>'aprovado')); end $$;

create or replace function public.k_exportar() returns json language plpgsql stable security definer set search_path='' as $$
begin perform app.exige('admin');
  return json_build_object('gerado_em',now(),'versao',1,'salas',(select json_agg(x) from public.salas x),'equipe',(select coalesce(json_agg(to_jsonb(x)-'user_id'),'[]') from public.equipe x),'criancas',(select coalesce(json_agg(x),'[]') from public.criancas x),
   'responsaveis',(select coalesce(json_agg(to_jsonb(x)-'user_id'),'[]') from public.responsaveis x),'vinculos',(select coalesce(json_agg(x),'[]') from public.vinculos x),'termos',(select coalesce(json_agg(x),'[]') from public.termos x),'fotos',(select coalesce(json_agg(x),'[]') from public.fotos x),'historico',(select coalesce(json_agg(x),'[]') from public.historico x),'ajustes',(select json_agg(x) from app.ajustes x),'sem_programacao',(select coalesce(json_agg(x),'[]') from public.sem_programacao x),'chamadas',(select coalesce(json_agg(x),'[]') from public.chamadas x),'presencas',(select coalesce(json_agg(x),'[]') from public.presencas x),'acompanhamentos',(select coalesce(json_agg(x),'[]') from public.acompanhamentos x),'reunioes',(select coalesce(json_agg(x),'[]') from public.reunioes x),'contas_familia',(select coalesce(json_agg(to_jsonb(x)-'user_id'),'[]') from public.contas_familia x),'cadastros_familia',(select coalesce(json_agg(to_jsonb(x)-'conta'),'[]') from public.cadastros_familia x),'chegadas',(select coalesce(json_agg(to_jsonb(x)-'conta'),'[]') from public.chegadas x),'avisos_falta',(select coalesce(json_agg(to_jsonb(x)-'conta'),'[]') from public.avisos_falta x),'presencas_equipe',(select coalesce(json_agg(x),'[]') from public.presencas_equipe x)); end $$;

-- quem pode chamar o quê
revoke all on all functions in schema app from public;
do $$ declare f record; begin
  for f in select p.oid::regprocedure s, p.proname n from pg_proc p where p.pronamespace='public'::regnamespace and (p.proname like 'k\_%' or p.proname like 'srv\_%') loop
    execute format('revoke all on function %s from public, anon, authenticated', f.s);
    if f.n like 'k\_%' then execute format('grant execute on function %s to authenticated', f.s); else execute format('grant execute on function %s to service_role', f.s); end if;
  end loop; end $$;
