-- Tops (26/12/2026). O professor registra meditação e versículos; a presença vem da chamada; o culto familiar, do QR. Os pontos saem sozinhos.
-- Só secretaria e administradores veem pontos e colocação. Trimestre fechado guarda o resultado e não muda mais.
create table public.registros(crianca_id uuid not null references public.criancas(id) on delete cascade, dia date not null check (extract(dow from dia)=0), meditacao smallint check (meditacao between 0 and 3), versiculos smallint check (versiculos between 0 and 10),
  por uuid references public.equipe(id) on delete set null, em timestamptz not null default now(), primary key(crianca_id,dia));
create table public.cultos(crianca_id uuid not null references public.criancas(id) on delete cascade, dia date not null check (extract(dow from dia)=0), pelo_qr boolean not null default true, por uuid references public.equipe(id) on delete set null, em timestamptz not null default now(), primary key(crianca_id,dia));
create table app.qr_culto(dia date primary key check (extract(dow from dia)=0), codigo text not null unique); alter table app.qr_culto enable row level security;
create table public.top_regras(programa text primary key, presenca int not null, atraso int not null, justificada int not null, med_regular int not null, med_bom int not null, med_otimo int not null, versiculo int not null, culto int not null,
  modo text not null check (modo in ('melhores','meta')), valor int not null check (valor between 1 and 10000), check (least(presenca,atraso,justificada,med_regular,med_bom,med_otimo,versiculo,culto)>=0 and greatest(presenca,atraso,justificada,med_regular,med_bom,med_otimo,versiculo,culto)<=1000));
insert into public.top_regras values('Nova Baby',10,2,0,0,0,0,5,0,'melhores',3),('Nova Infantil',10,2,0,3,6,10,5,5,'melhores',3),('Nova Kids',10,2,0,3,6,10,5,5,'melhores',3);
create table public.top_fechados(ano int not null, tri smallint not null check (tri between 1 and 4), em timestamptz not null default now(), por uuid references public.equipe(id) on delete set null, regras jsonb not null, primary key(ano,tri));
create table public.top_resultados(ano int not null, tri smallint not null, crianca_id uuid not null references public.criancas(id) on delete cascade, dados jsonb not null, primary key(ano,tri,crianca_id), foreign key(ano,tri) references public.top_fechados on delete cascade);
do $$ declare t text; begin foreach t in array array['registros','cultos','top_regras','top_fechados','top_resultados'] loop
  execute format('alter table public.%I enable row level security', t); execute format('revoke all on public.%I from anon, authenticated', t); end loop; end $$;

create function app.tri_aberto(d date) returns void language plpgsql stable security definer set search_path='' as $$ begin
  if exists(select 1 from public.top_fechados f where f.ano=date_part('year',d) and f.tri=date_part('quarter',d)) then raise exception 'Este trimestre já foi fechado. Fale com a secretaria.'; end if; end $$;
create function public.k_registrar(c uuid, dia date, meditacao int, versiculos int) returns void language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.eu(); o public.registros; n text[] := array['Não trouxe','Regular','Bom','Ótimo']; begin
  if $2 is null or extract(dow from $2)<>0 or $2>app.hoje() then raise exception 'Escolha um domingo que já chegou.'; end if;
  if not exists(select 1 from public.criancas k where k.id=c and (e.papel in ('admin','secretaria') or k.professor_id=e.id or exists(select 1 from public.presencas p where p.crianca_id=c and p.dia=$2 and p.professor_id=e.id))) then raise exception 'Você não tem permissão para isso.' using errcode='42501'; end if;
  perform app.tri_aberto($2); select * into o from public.registros r where r.crianca_id=c and r.dia=$2;
  if $3 is null and $4 is null then delete from public.registros r where r.crianca_id=c and r.dia=$2;
  else insert into public.registros values(c,$2,$3,$4,e.id) on conflict on constraint registros_pkey do update set meditacao=excluded.meditacao,versiculos=excluded.versiculos,por=excluded.por,em=now(); end if;
  if o.meditacao is not null then perform app.anota(c,'crianca',e.id,'Meditação, '||to_char($2,'DD/MM/YYYY'),n[o.meditacao+1],coalesce(n[$3+1],'Sem registro')); end if;
  if o.versiculos is not null then perform app.anota(c,'crianca',e.id,'Versículos, '||to_char($2,'DD/MM/YYYY'),o.versiculos::text,coalesce($4::text,'Sem registro')); end if; end $$;

-- culto familiar: 10h30 às 12h e 19h às 21h30. O QR abre meia hora antes.
create function public.k_qr_culto(dia date) returns text language plpgsql security definer set search_path='' as $$ begin perform app.exige('admin','secretaria');
  if $1 is null or extract(dow from $1)<>0 or $1<app.hoje() or $1>app.hoje()+28 then raise exception 'Escolha um dos próximos domingos.'; end if;
  insert into app.qr_culto values($1,replace(gen_random_uuid()::text,'-','')) on conflict on constraint qr_culto_pkey do nothing; return (select q.codigo from app.qr_culto q where q.dia=$1); end $$;
create function app.le_culto(codigo text) returns date language plpgsql stable security definer set search_path='' as $$
declare q app.qr_culto; ag timestamp := now() at time zone 'America/Manaus'; begin select * into q from app.qr_culto x where x.codigo=$1;
  if q.dia is null then raise exception 'Este QR não vale. Leia o QR do culto de hoje.'; end if;
  if q.dia<>ag::date then raise exception 'Este QR é do domingo %. Leia o QR de hoje.', to_char(q.dia,'DD/MM'); end if;
  if not (ag::time between time '10:00' and time '12:00' or ag::time between time '18:30' and time '21:30') then raise exception 'Fora do horário. O registro abre das 10h às 12h e das 18h30 às 21h30.'; end if; return q.dia; end $$;
create function public.k_ler_culto(codigo text) returns json language plpgsql stable security definer set search_path='' as $$
declare f public.contas_familia := app.fam(); d date := app.le_culto($1); begin
  return json_build_object('dia',d,'filhos',(select coalesce(json_agg(json_build_object('id',k.id,'nome',k.nome,'sala',app.sala(k),'chegou',exists(select 1 from public.cultos c where c.crianca_id=k.id and c.dia=d)) order by k.nascimento),'[]'::json) from public.criancas k where app.meu_filho(f.user_id,k.id)),
    'pedidos',(select count(*) from public.cadastros_familia p where p.conta=f.user_id and p.situacao in ('pendente','ajuste'))); end $$;
create function public.k_no_culto(codigo text, filhos uuid[]) returns void language plpgsql security definer set search_path='' as $$
declare f public.contas_familia := app.fam(); d date := app.le_culto($1); c uuid; begin
  if coalesce(array_length(filhos,1),0) not between 1 and 20 then raise exception 'Escolha quem veio.'; end if; perform app.tri_aberto(d);
  foreach c in array filhos loop if not app.meu_filho(f.user_id,c) then raise exception 'Você não tem permissão para isso.' using errcode='42501'; end if; insert into public.cultos(crianca_id,dia) values(c,d) on conflict on constraint cultos_pkey do nothing; end loop; end $$;
create function public.k_marcar_culto(c uuid, dia date, veio boolean) returns void language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.exige('admin','secretaria'); begin
  if $2 is null or extract(dow from $2)<>0 or $2>app.hoje() then raise exception 'Escolha um domingo que já chegou.'; end if; perform app.tri_aberto($2);
  if $3 then insert into public.cultos(crianca_id,dia,pelo_qr,por) values(c,$2,false,e.id) on conflict on constraint cultos_pkey do nothing; else delete from public.cultos x where x.crianca_id=c and x.dia=$2; end if;
  if found then perform app.anota(c,'crianca',e.id,'Culto familiar, '||to_char($2,'DD/MM/YYYY'),case when $3 then 'Não registrado' else 'Presente' end,case when $3 then 'Presente' else 'Não registrado' end); end if; end $$;

-- conta dos pontos: um trimestre, todas as crianças que participam
create function app.top_conta(a int, t int) returns table(id uuid, nome text, sala text, programa text, dados jsonb, pontos int, top boolean, posicao int) language sql stable security definer set search_path='' as $$
  with per as (select make_date(a,(t-1)*3+1,1) ini, (make_date(a,(t-1)*3+1,1)+interval '3 months')::date fim),
  k as (select c.id,c.nome,c.professor_id,app.sala(c) sala from public.criancas c where c.ativa), b as (select k.*,s.programa,r.presenca,r.atraso,r.justificada,r.med_regular,r.med_bom,r.med_otimo,r.versiculo,r.culto,r.modo,r.valor from k join public.salas s on s.id=k.sala join public.top_regras r on r.programa=s.programa),
  p as (select b.*,coalesce(d.pres,0) pres,coalesce(d.atr,0) atr,coalesce(d.fal,0) fal,coalesce(d.jus,0) jus,coalesce(g.m0,0) m0,coalesce(g.m1,0) m1,coalesce(g.m2,0) m2,coalesce(g.m3,0) m3,coalesce(g.v,0) v,coalesce(u.n,0) cul from b
    left join lateral (select count(*) filter (where d.veio) pres,count(*) filter (where d.veio and d.atraso>0) atr,count(*) filter (where not d.veio and d.motivo='') fal,count(*) filter (where not d.veio and d.motivo<>'') jus from app.dias d,per where d.crianca_id=b.id and d.dia>=per.ini and d.dia<per.fim) d on true
    left join lateral (select count(*) filter (where g.meditacao=0) m0,count(*) filter (where g.meditacao=1) m1,count(*) filter (where g.meditacao=2) m2,count(*) filter (where g.meditacao=3) m3,sum(g.versiculos) v from public.registros g,per where g.crianca_id=b.id and g.dia>=per.ini and g.dia<per.fim) g on true
    left join lateral (select count(*) n from public.cultos u,per where u.crianca_id=b.id and u.dia>=per.ini and u.dia<per.fim) u on true),
  s as (select p.*,greatest(0,pres*presenca-atr*atraso+jus*justificada+m1*med_regular+m2*med_bom+m3*med_otimo+v*versiculo+cul*culto)::int pts from p), o as (select s.*,rank() over (partition by s.sala order by s.pts desc) pos from s)
  select o.id,o.nome,o.sala,o.programa,jsonb_build_object('pres',pres,'atr',atr,'fal',fal,'jus',jus,'m0',m0,'m1',m1,'m2',m2,'m3',m3,'v',v,'cul',cul,'professor',(select q.nome from public.equipe q where q.id=o.professor_id)),pts,pts>0 and case modo when 'melhores' then pos<=valor else pts>=valor end,pos::int from o $$;

create function public.k_tops(ano int, tri int) returns json language plpgsql stable security definer set search_path='' as $$
declare f public.top_fechados; begin perform app.exige('admin','secretaria');
  if $1 not between 2020 and 2100 or $2 not between 1 and 4 then raise exception 'Escolha o trimestre.'; end if;
  select * into f from public.top_fechados x where x.ano=$1 and x.tri=$2;
  return json_build_object('fechado',case when f.ano is not null then json_build_object('em',f.em,'por',(select nome from public.equipe where id=f.por)) end,'regras',case when f.ano is not null then f.regras::json else (select json_agg(r) from public.top_regras r) end,'terminou',make_date($1,($2-1)*3+1,1)+interval '3 months'<=app.hoje(),
    'criancas',case when f.ano is not null then (select coalesce(json_agg(r.dados||jsonb_build_object('id',r.crianca_id,'imagem',app.termo(r.crianca_id,'imagem')) order by (r.dados->>'pontos')::int desc),'[]') from public.top_resultados r where r.ano=$1 and r.tri=$2)
      else (select coalesce(json_agg(c.dados||jsonb_build_object('id',c.id,'nome',c.nome,'sala',c.sala,'programa',c.programa,'pontos',c.pontos,'top',c.top,'posicao',c.posicao,'imagem',app.termo(c.id,'imagem')) order by c.pontos desc,lower(c.nome)),'[]') from app.top_conta($1,$2) c) end,
    'medalhas',(select coalesce(json_agg(json_build_object('id',r.crianca_id,'tri',r.tri)),'[]') from public.top_resultados r where r.ano=$1 and (r.dados->>'top')::boolean)); end $$;
create function public.k_top_fotos(ids uuid[]) returns json language plpgsql stable security definer set search_path='' as $$ begin perform app.exige('admin','secretaria'); return (select coalesce(json_object_agg(f.dono,f.imagem),'{}') from public.fotos f where f.dono=any($1[1:60])); end $$;
create function public.k_top_regras(d json) returns void language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.exige('admin','secretaria'); a public.top_regras; n public.top_regras; begin
  select * into a from public.top_regras r where r.programa=d->>'programa' for update; if a.programa is null then raise exception 'Programação não encontrada.'; end if;
  n := json_populate_record(a,d);
  if least(n.presenca,n.atraso,n.justificada,n.med_regular,n.med_bom,n.med_otimo,n.versiculo,n.culto)<0 or greatest(n.presenca,n.atraso,n.justificada,n.med_regular,n.med_bom,n.med_otimo,n.versiculo,n.culto)>1000 or num_nulls(n.presenca,n.atraso,n.justificada,n.med_regular,n.med_bom,n.med_otimo,n.versiculo,n.culto,n.valor)>0 then raise exception 'Use números de 0 a 1000.'; end if;
  if n.modo not in ('melhores','meta') or n.valor<1 or n.valor>10000 then raise exception 'Confira quem é top.'; end if;
  update public.top_regras r set presenca=n.presenca,atraso=n.atraso,justificada=n.justificada,med_regular=n.med_regular,med_bom=n.med_bom,med_otimo=n.med_otimo,versiculo=n.versiculo,culto=n.culto,modo=n.modo,valor=n.valor where r.programa=a.programa;
  perform app.anota(e.id,'equipe',e.id,'Regras dos tops, '||a.programa,app.regra_txt(a),app.regra_txt(n)); end $$;
create function app.regra_txt(r public.top_regras) returns text language sql immutable set search_path='' as $$ select format('presença %s, atraso -%s, falta com motivo %s, meditação %s/%s/%s, versículo %s, culto %s, top: %s %s',r.presenca,r.atraso,r.justificada,r.med_regular,r.med_bom,r.med_otimo,r.versiculo,r.culto,case r.modo when 'melhores' then 'melhores por sala' else 'meta de pontos' end,r.valor) $$;
create function public.k_top_fechar(ano int, tri int, fechar boolean) returns void language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.exige('admin','secretaria'); begin
  if $3 then
    if make_date($1,($2-1)*3+1,1)+interval '3 months'>app.hoje() then raise exception 'Este trimestre ainda não terminou.'; end if;
    insert into public.top_fechados(ano,tri,por,regras) select $1,$2,e.id,jsonb_agg(r) from public.top_regras r on conflict on constraint top_fechados_pkey do nothing; if not found then raise exception 'Este trimestre já está fechado.'; end if;
    insert into public.top_resultados select $1,$2,c.id,c.dados||jsonb_build_object('nome',c.nome,'sala',c.sala,'programa',c.programa,'pontos',c.pontos,'top',c.top,'posicao',c.posicao) from app.top_conta($1,$2) c;
  else delete from public.top_fechados f where f.ano=$1 and f.tri=$2; if not found then return; end if; end if;
  perform app.anota(e.id,'equipe',e.id,'Tops, '||$2||'º trimestre de '||$1,case when $3 then 'Aberto' else 'Fechado' end,case when $3 then 'Fechado' else 'Aberto' end); end $$;
create function public.k_top_dias(c uuid, ano int, tri int) returns json language plpgsql stable security definer set search_path='' as $$
declare i date := make_date($2,($3-1)*3+1,1); f date := (make_date($2,($3-1)*3+1,1)+interval '3 months')::date; begin perform app.exige('admin','secretaria');
  return (select coalesce(json_agg(json_build_object('dia',x.d,'veio',p.veio,'atraso',p.atraso,'motivo',p.motivo,'med',g.meditacao,'vers',g.versiculos,'culto',u.crianca_id is not null) order by x.d desc),'[]') from (select g::date d from generate_series(i,f-1,interval '1 day') g where extract(dow from g)=0 and g::date<=app.hoje()) x
    left join app.dias p on p.crianca_id=c and p.dia=x.d left join public.registros g on g.crianca_id=c and g.dia=x.d left join public.cultos u on u.crianca_id=c and u.dia=x.d); end $$;

create or replace function public.k_chamada(dia date, turno text, prof uuid default null) returns json language plpgsql stable security definer set search_path='' as $$
declare a uuid := app.chamada_de(dia,turno,prof); begin
  return json_build_object('dia',dia,'turno',turno,'professor',a,'nome',(select e.nome from public.equipe e where e.id=a),'sala',(select e.sala_id from public.equipe e where e.id=a),
    'sem',exists(select 1 from public.sem_programacao s where s.dia=$1 and s.turno=$2),
    'fechada_em',(select k.fechada_em from public.chamadas k where k.dia=$1 and k.turno=$2 and k.professor_id=a),
    'chegaram',(select coalesce(json_agg(json_build_object('id',c.id,'nome',c.nome,'sala',app.sala(c),'de',c.turno,'hora',to_char(z.hora,'HH24:MI')) order by z.hora),'[]'::json) from public.chegadas z join public.criancas c on c.id=z.crianca_id where z.dia=$1 and z.turno=$2 and c.ativa
        and app.sala(c) in (select app.sala(y) from public.criancas y where y.professor_id=a and y.ativa union select q.sala_id from public.equipe q where q.id=a) and (c.turno<>$2 or c.professor_id is null)
        and not exists(select 1 from public.presencas x where x.crianca_id=c.id and x.dia=$1 and x.turno=$2) and not exists(select 1 from app.lista($1,$2,a) l where l.crianca_id=c.id)),
    'linhas',(select coalesce(json_agg(json_build_object('id',c.id,'nome',c.nome,'sala',app.sala(c),'saude',c.saude,'imagem',app.termo(c.id,'imagem'),'de',c.turno,'extra',l.extra,'situacao',x.situacao,'chegou',to_char(x.chegou,'HH24:MI'),'atraso',coalesce(x.atraso,0),'motivo',coalesce(x.motivo,''),'obs',coalesce(x.obs,''),'med',(select g.meditacao from public.registros g where g.crianca_id=c.id and g.dia=$1),'vers',(select g.versiculos from public.registros g where g.crianca_id=c.id and g.dia=$1),'chegada',(select to_char(z.hora,'HH24:MI') from public.chegadas z where z.crianca_id=c.id and z.dia=$1 and z.turno=$2),'aviso',(select json_build_object('veio',v.veio,'motivo',v.motivo,'obs',v.obs,'quem',v.quem) from public.avisos_falta v where v.crianca_id=c.id and v.dia=$1)) order by l.extra, lower(c.nome)),'[]'::json)
      from app.lista($1,$2,a) l join public.criancas c on c.id=l.crianca_id left join public.presencas x on x.crianca_id=c.id and x.dia=$1 and x.turno=$2)); end $$;

create or replace function app.exportar() returns json language plpgsql stable security definer set search_path='' as $$
begin
  return json_build_object('gerado_em',now(),'versao',1,'salas',(select json_agg(x) from public.salas x),'equipe',(select coalesce(json_agg(to_jsonb(x)-'user_id'),'[]') from public.equipe x),'criancas',(select coalesce(json_agg(x),'[]') from public.criancas x),
   'responsaveis',(select coalesce(json_agg(to_jsonb(x)-'user_id'),'[]') from public.responsaveis x),'vinculos',(select coalesce(json_agg(x),'[]') from public.vinculos x),'termos',(select coalesce(json_agg(x),'[]') from public.termos x),'fotos',(select coalesce(json_agg(x),'[]') from public.fotos x),'historico',(select coalesce(json_agg(x),'[]') from public.historico x),'ajustes',(select json_agg(x) from app.ajustes x),'sem_programacao',(select coalesce(json_agg(x),'[]') from public.sem_programacao x),'chamadas',(select coalesce(json_agg(x),'[]') from public.chamadas x),'presencas',(select coalesce(json_agg(x),'[]') from public.presencas x),'acompanhamentos',(select coalesce(json_agg(x),'[]') from public.acompanhamentos x),'reunioes',(select coalesce(json_agg(x),'[]') from public.reunioes x),'contas_familia',(select coalesce(json_agg(to_jsonb(x)-'user_id'),'[]') from public.contas_familia x),'cadastros_familia',(select coalesce(json_agg(to_jsonb(x)-'conta'),'[]') from public.cadastros_familia x),'chegadas',(select coalesce(json_agg(to_jsonb(x)-'conta'),'[]') from public.chegadas x),'fotos_boas',(select count(*) from public.fotos_grandes),'meditacoes',(select coalesce(json_agg(x),'[]') from public.meditacoes x),'saidas',(select coalesce(json_agg(x),'[]') from public.saidas x),'registros',(select coalesce(json_agg(x),'[]') from public.registros x),'cultos',(select coalesce(json_agg(x),'[]') from public.cultos x),'top_regras',(select coalesce(json_agg(x),'[]') from public.top_regras x),'top_fechados',(select coalesce(json_agg(x),'[]') from public.top_fechados x),'top_resultados',(select coalesce(json_agg(x),'[]') from public.top_resultados x),'avisos_falta',(select coalesce(json_agg(to_jsonb(x)-'conta'),'[]') from public.avisos_falta x),'presencas_equipe',(select coalesce(json_agg(x),'[]') from public.presencas_equipe x)); end $$;

-- o Supabase recusa mudança sem filtro: estas duas funções ganham o "where"
create or replace function public.k_link_cadastro(aberto boolean, novo boolean default false) returns json language plpgsql security definer set search_path='' as $$
declare r app.cadastro; begin perform app.exige('admin'); update app.cadastro c set aberto=$1,codigo=case when $2 then replace(gen_random_uuid()::text,'-','') else c.codigo end,em=now() where c.so returning * into r;
  return json_build_object('codigo',r.codigo,'aberto',r.aberto); end $$;
create or replace function public.srv_backup_fim(t int) returns void language sql security definer set search_path='' as $$ update app.backup set ultimo=now(),tamanho=t,criancas=(select count(*) from public.criancas) where so $$;

-- quem pode chamar o quê
revoke all on all functions in schema app from public;
do $$ declare f record; begin
  for f in select p.oid::regprocedure s, p.proname n from pg_proc p where p.pronamespace='public'::regnamespace and (p.proname like 'k\_%' or p.proname like 'srv\_%') loop
    execute format('revoke all on function %s from public, anon, authenticated', f.s);
    if f.n like 'k\_%' then execute format('grant execute on function %s to authenticated', f.s); else execute format('grant execute on function %s to service_role', f.s); end if;
  end loop; end $$;
