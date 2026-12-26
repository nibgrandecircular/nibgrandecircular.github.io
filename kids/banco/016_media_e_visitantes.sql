-- Decisões de 26/12/2026: top é quem atinge a média (sem colocação), medalha pela quantidade de vezes no ano, ano de fevereiro a dezembro,
-- crianças visitantes por sala e simulação de sexta para toda a equipe.
alter table public.top_regras add column minimo int not null default 4 check (minimo between 1 and 20), add column versiculos_dia int not null default 1 check (versiculos_dia between 1 and 10);
alter table public.top_regras drop constraint top_regras_modo_check; alter table public.top_regras add constraint top_regras_modo_check check (modo in ('melhores','meta','media'));
update public.top_regras set modo='media',valor=70,justificada=0 where programa<>'';
alter table public.equipe alter column simulacao set default true; update public.equipe set simulacao=true where not simulacao;

-- datas de cada trimestre: até sair o calendário, fev-abr, mai-jul, ago-out e nov-dez (2026 usa o trimestre comum)
create table public.top_periodos(ano int not null, tri smallint not null check (tri between 1 and 4), ini date not null, fim date not null, primary key(ano,tri), check (ini<fim and date_part('year',ini)=ano and date_part('year',fim)=ano));
create function app.periodo(a int, t int, out ini date, out fim date) returns record language sql stable security definer set search_path='' as $$
  select coalesce(x.ini,case when a<2027 then make_date(a,(t-1)*3+1,1) else make_date(a,(t-1)*3+2,1) end), coalesce(x.fim+1,case when t=4 then make_date(a+1,1,1) when a<2027 then make_date(a,t*3+1,1) else make_date(a,t*3+2,1) end) from (select 1) u left join public.top_periodos x on x.ano=a and x.tri=t $$;
create or replace function app.tri_aberto(d date) returns void language plpgsql stable security definer set search_path='' as $$ begin
  if exists(select 1 from public.top_fechados f, app.periodo(f.ano,f.tri) p where d>=p.ini and d<p.fim) then raise exception 'Este trimestre já foi fechado. Fale com a secretaria.'; end if; end $$;
create function public.k_top_periodos(ano int, datas json) returns void language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.exige('admin','secretaria'); r record; ant date; p record; begin
  if $1 is null or $1 not between 2020 and 2100 or $2->'lista' is null or json_array_length($2->'lista')<>4 then raise exception 'Preencha os quatro trimestres.'; end if;
  for r in select (x->>'tri')::int t, nullif(x->>'ini','')::date i, nullif(x->>'fim','')::date f from json_array_elements($2->'lista') x order by 1 loop
    if r.i is null or r.f is null or r.i>=r.f or date_part('year',r.i)<>$1 or date_part('year',r.f)<>$1 then raise exception 'Confira as datas do %º trimestre.', r.t; end if;
    if ant is not null and r.i<=ant then raise exception 'O %º trimestre começa antes de o anterior terminar.', r.t; end if; ant := r.f;
    select * into p from app.periodo($1,r.t); if p.ini=r.i and p.fim=r.f+1 then continue; end if;
    if exists(select 1 from public.top_fechados k where k.ano=$1 and k.tri=r.t) then raise exception 'O %º trimestre já foi fechado. Reabra antes de mudar as datas.', r.t; end if;
    insert into public.top_periodos values($1,r.t,r.i,r.f) on conflict on constraint top_periodos_pkey do update set ini=excluded.ini,fim=excluded.fim;
    perform app.anota(e.id,'equipe',e.id,'Datas do '||r.t||'º trimestre de '||$1,to_char(p.ini,'DD/MM')||' a '||to_char(p.fim-1,'DD/MM'),to_char(r.i,'DD/MM')||' a '||to_char(r.f,'DD/MM')); end loop; end $$;

create or replace function app.top_conta(a int, t int) returns table(id uuid, nome text, sala text, programa text, dados jsonb, pontos int, top boolean, posicao int) language sql stable security definer set search_path='' as $$
  with per as (select ini,fim from app.periodo(a,t)),
  k as (select c.id,c.nome,c.professor_id,app.sala(c) sala from public.criancas c where c.ativa), b as (select k.*,s.programa,r.presenca,r.atraso,r.justificada,r.med_regular,r.med_bom,r.med_otimo,r.versiculo,r.culto,r.modo,r.valor,r.minimo,r.versiculos_dia from k join public.salas s on s.id=k.sala join public.top_regras r on r.programa=s.programa),
  ap as (select s.programa,g.dia,bool_or(g.meditacao is not null) m,bool_or(g.versiculos is not null) v from public.registros g join public.criancas c on c.id=g.crianca_id join public.salas s on s.id=app.sala(c),per where g.dia>=per.ini and g.dia<per.fim group by 1,2), cp as (select distinct u.dia from public.cultos u,per where u.dia>=per.ini and u.dia<per.fim),
  p as (select b.*,coalesce(d.pres,0) pres,coalesce(d.atr,0) atr,coalesce(d.fal,0) fal,coalesce(d.jus,0) jus,coalesce(g.m0,0) m0,coalesce(g.m1,0) m1,coalesce(g.m2,0) m2,coalesce(g.m3,0) m3,coalesce(g.v,0) v,coalesce(u.n,0) cul,coalesce(g.vd,0) vd,coalesce(z.n,0) nd,coalesce(z.nm,0) nm,coalesce(z.nv,0) nv,coalesce(z.nc,0) nc from b
    left join lateral (select count(*) filter (where d.veio) pres,count(*) filter (where d.veio and d.atraso>0) atr,count(*) filter (where not d.veio and d.motivo='') fal,count(*) filter (where not d.veio and d.motivo<>'') jus from app.dias d,per where d.crianca_id=b.id and d.dia>=per.ini and d.dia<per.fim) d on true
    left join lateral (select count(*) filter (where g.meditacao=0) m0,count(*) filter (where g.meditacao=1) m1,count(*) filter (where g.meditacao=2) m2,count(*) filter (where g.meditacao=3) m3,sum(g.versiculos) v,sum(least(g.versiculos,b.versiculos_dia)) vd from public.registros g,per where g.crianca_id=b.id and g.dia>=per.ini and g.dia<per.fim) g on true
    left join lateral (select count(*) n from public.cultos u,per where u.crianca_id=b.id and u.dia>=per.ini and u.dia<per.fim) u on true
    left join lateral (select count(*) n,count(*) filter (where exists(select 1 from ap where ap.programa=b.programa and ap.dia=d.dia and ap.m)) nm,count(*) filter (where exists(select 1 from ap where ap.programa=b.programa and ap.dia=d.dia and ap.v)) nv,count(*) filter (where exists(select 1 from cp where cp.dia=d.dia)) nc from app.dias d,per where d.crianca_id=b.id and d.dia>=per.ini and d.dia<per.fim) z on true),
  s as (select p.*,greatest(0,pres*presenca-atr*atraso+jus*justificada+m1*med_regular+m2*med_bom+m3*med_otimo+v*versiculo+cul*culto)::int pts,greatest(0,pres*presenca-atr*atraso+jus*justificada+m1*med_regular+m2*med_bom+m3*med_otimo+vd*versiculo+least(cul,nc)*culto) ptm,nd*presenca+nm*med_otimo+nv*versiculos_dia*versiculo+nc*culto maxi from p), o as (select s.*,case when maxi>0 then least(100,floor(100.0*ptm/maxi))::int else 0 end pct,rank() over (partition by s.sala order by s.pts desc) pos from s)
  select o.id,o.nome,o.sala,o.programa,jsonb_build_object('pres',pres,'atr',atr,'fal',fal,'jus',jus,'m0',m0,'m1',m1,'m2',m2,'m3',m3,'v',v,'cul',cul,'pct',pct,'nd',nd,'professor',(select q.nome from public.equipe q where q.id=o.professor_id)),pts,pts>0 and case modo when 'melhores' then pos<=valor when 'media' then pct>=valor and nd>=minimo else pts>=valor end,pos::int from o $$;

create or replace function public.k_tops(ano int, tri int) returns json language plpgsql stable security definer set search_path='' as $$
declare f public.top_fechados; begin perform app.exige('admin','secretaria');
  if $1 not between 2020 and 2100 or $2 not between 1 and 4 then raise exception 'Escolha o trimestre.'; end if;
  select * into f from public.top_fechados x where x.ano=$1 and x.tri=$2;
  return json_build_object('periodos',(select json_agg(json_build_object('tri',g,'ini',p.ini,'fim',p.fim-1) order by g) from generate_series(1,4) g, app.periodo($1,g) p),'abertos',(select coalesce(json_agg(g order by g),'[]') from generate_series(1,$2-1) g, app.periodo($1,g) p where p.fim<=app.hoje() and not exists(select 1 from public.top_fechados x where x.ano=$1 and x.tri=g) and exists(select 1 from app.dias d where d.dia>=p.ini and d.dia<p.fim)),'fechado',case when f.ano is not null then json_build_object('em',f.em,'por',(select nome from public.equipe where id=f.por)) end,'regras',case when f.ano is not null then f.regras::json else (select json_agg(r) from public.top_regras r) end,'terminou',(select p.fim from app.periodo($1,$2) p)<=app.hoje(),
    'criancas',case when f.ano is not null then (select coalesce(json_agg(r.dados||jsonb_build_object('id',r.crianca_id,'imagem',app.termo(r.crianca_id,'imagem')) order by (r.dados->>'pontos')::int desc),'[]') from public.top_resultados r where r.ano=$1 and r.tri=$2)
      else (select coalesce(json_agg(c.dados||jsonb_build_object('id',c.id,'nome',c.nome,'sala',c.sala,'programa',c.programa,'pontos',c.pontos,'top',c.top,'posicao',c.posicao,'imagem',app.termo(c.id,'imagem')) order by c.pontos desc,lower(c.nome)),'[]') from app.top_conta($1,$2) c) end,
    'medalhas',(select coalesce(json_agg(json_build_object('id',r.crianca_id,'tri',r.tri)),'[]') from public.top_resultados r where r.ano=$1 and (r.dados->>'top')::boolean)); end $$;
create or replace function public.k_top_regras(d json) returns void language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.exige('admin','secretaria'); a public.top_regras; n public.top_regras; begin
  select * into a from public.top_regras r where r.programa=d->>'programa' for update; if a.programa is null then raise exception 'Programação não encontrada.'; end if;
  n := json_populate_record(a,d);
  if least(n.presenca,n.atraso,n.justificada,n.med_regular,n.med_bom,n.med_otimo,n.versiculo,n.culto)<0 or greatest(n.presenca,n.atraso,n.justificada,n.med_regular,n.med_bom,n.med_otimo,n.versiculo,n.culto)>1000 or num_nulls(n.presenca,n.atraso,n.justificada,n.med_regular,n.med_bom,n.med_otimo,n.versiculo,n.culto,n.valor,n.minimo,n.versiculos_dia)>0 then raise exception 'Use números de 0 a 1000.'; end if;
  if n.modo not in ('melhores','meta','media') or n.valor<1 or n.valor>10000 or (n.modo='media' and n.valor>100) or n.minimo not between 1 and 20 or n.versiculos_dia not between 1 and 10 then raise exception 'Confira quem é top.'; end if;
  update public.top_regras r set presenca=n.presenca,atraso=n.atraso,justificada=n.justificada,med_regular=n.med_regular,med_bom=n.med_bom,med_otimo=n.med_otimo,versiculo=n.versiculo,culto=n.culto,modo=n.modo,valor=n.valor,minimo=n.minimo,versiculos_dia=n.versiculos_dia where r.programa=a.programa;
  perform app.anota(e.id,'equipe',e.id,'Regras dos tops, '||a.programa,app.regra_txt(a),app.regra_txt(n)); end $$;
create or replace function app.regra_txt(r public.top_regras) returns text language sql immutable set search_path='' as $$ select format('presença %s, atraso -%s, falta com motivo %s, meditação %s/%s/%s, versículo %s, culto %s, top: %s %s',r.presenca,r.atraso,r.justificada,r.med_regular,r.med_bom,r.med_otimo,r.versiculo,r.culto,case r.modo when 'melhores' then 'melhores por sala' when 'media' then 'média mínima (%), com '||r.minimo||' domingos e '||r.versiculos_dia||' versículo(s) por domingo' else 'meta de pontos' end,r.valor) $$;
create or replace function public.k_top_fechar(ano int, tri int, fechar boolean) returns void language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.exige('admin','secretaria'); begin
  if $3 then
    if (select p.fim from app.periodo($1,$2) p)>app.hoje() then raise exception 'Este trimestre ainda não terminou.'; end if;
    insert into public.top_fechados(ano,tri,por,regras) select $1,$2,e.id,jsonb_agg(r) from public.top_regras r on conflict on constraint top_fechados_pkey do nothing; if not found then raise exception 'Este trimestre já está fechado.'; end if;
    insert into public.top_resultados select $1,$2,c.id,c.dados||jsonb_build_object('nome',c.nome,'sala',c.sala,'programa',c.programa,'pontos',c.pontos,'top',c.top,'posicao',c.posicao) from app.top_conta($1,$2) c;
  else delete from public.top_fechados f where f.ano=$1 and f.tri=$2; if not found then return; end if; end if;
  perform app.anota(e.id,'equipe',e.id,'Tops, '||$2||'º trimestre de '||$1,case when $3 then 'Aberto' else 'Fechado' end,case when $3 then 'Fechado' else 'Aberto' end); end $$;
create or replace function public.k_top_dias(c uuid, ano int, tri int) returns json language plpgsql stable security definer set search_path='' as $$
declare i date; f date; begin perform app.exige('admin','secretaria'); select p.ini,p.fim into i,f from app.periodo($2,$3) p;
  return (select coalesce(json_agg(json_build_object('dia',x.d,'veio',p.veio,'atraso',p.atraso,'motivo',p.motivo,'med',g.meditacao,'vers',g.versiculos,'culto',u.crianca_id is not null) order by x.d desc),'[]') from (select g::date d from generate_series(i,f-1,interval '1 day') g where extract(dow from g)=0 and g::date<=app.hoje()) x
    left join app.dias p on p.crianca_id=c and p.dia=x.d left join public.registros g on g.crianca_id=c and g.dia=x.d left join public.cultos u on u.crianca_id=c and u.dia=x.d); end $$;

-- visitantes: só o necessário, com a autorização do responsável; não entram na chamada, nas faltas nem nos tops
create table public.visitantes(id uuid primary key default gen_random_uuid(), nome text not null check (length(trim(nome)) between 2 and 120), idade smallint not null check (idade between 0 and 12), sala_id text not null references public.salas(id),
  responsavel text not null check (length(trim(responsavel)) between 2 and 120), whatsapp text check (whatsapp ~ '^[0-9]{10,13}$'), saude text not null default '' check (length(saude)<=500), imagem boolean not null default false,
  termo text not null, por uuid references public.equipe(id) on delete set null, criado_em timestamptz not null default now());
create table public.visitas(visitante_id uuid not null references public.visitantes(id) on delete cascade, dia date not null check (extract(dow from dia)=0), turno text not null check (turno in ('manha','tarde')), por uuid references public.equipe(id) on delete set null, em timestamptz not null default now(), primary key(visitante_id,dia,turno));
create index on public.visitas(dia,turno); create index on public.visitantes(sala_id);
do $$ declare t text; begin foreach t in array array['top_periodos','visitantes','visitas'] loop
  execute format('alter table public.%I enable row level security', t); execute format('revoke all on public.%I from anon, authenticated', t); end loop; end $$;
create function app.pode_visita(e public.equipe, prof uuid, sala text) returns boolean language sql stable security definer set search_path='' as $$ select (e.papel in ('admin','secretaria') and prof is null) or sala in (select app.salas_do_prof(coalesce(prof,e.id))) $$;
create function public.k_visitas(dia date, turno text, prof uuid default null) returns json language plpgsql stable security definer set search_path='' as $$
declare e public.equipe := app.eu(); a uuid := app.chamada_de($1,$2,$3); p uuid := case when e.papel='professor' then e.id else $3 end; begin
  return json_build_object('salas',(select coalesce(json_agg(s.id order by s.ordem),'[]') from public.salas s where app.pode_visita(e,p,s.id)),
    'vieram',(select coalesce(json_agg(json_build_object('id',v.id,'nome',v.nome,'idade',v.idade,'sala',v.sala_id,'saude',v.saude,'imagem',v.imagem,'responsavel',v.responsavel,'whatsapp',v.whatsapp,'vezes',(select count(*) from public.visitas y where y.visitante_id=v.id and y.dia<=$1)) order by lower(v.nome)),'[]') from public.visitas x join public.visitantes v on v.id=x.visitante_id where x.dia=$1 and x.turno=$2 and app.pode_visita(e,p,v.sala_id)),
    'antes',(select coalesce(json_agg(json_build_object('id',v.id,'nome',v.nome,'sala',v.sala_id,'responsavel',v.responsavel) order by lower(v.nome)),'[]') from public.visitantes v where app.pode_visita(e,p,v.sala_id) and not exists(select 1 from public.visitas x where x.visitante_id=v.id and x.dia=$1 and x.turno=$2))); end $$;
create function public.k_visitar(dia date, turno text, prof uuid, d json) returns void language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.eu(); a uuid := app.chamada_de($1,$2,$3); p uuid := case when e.papel='professor' then e.id else $3 end; v uuid := nullif(d->>'id','')::uuid; s text := d->>'sala'; w text := app.fone(d->>'whatsapp'); i text := trim(coalesce(d->>'idade','')); begin
  if v is not null then select x.sala_id into s from public.visitantes x where x.id=v; end if;
  if s is null or not exists(select 1 from public.salas x where x.id=s) then raise exception 'Escolha a sala.'; end if;
  if not app.pode_visita(e,p,s) then raise exception 'Você não tem permissão para isso.' using errcode='42501'; end if;
  if exists(select 1 from public.sem_programacao x where x.dia=$1 and x.turno=$2) then raise exception 'Neste horário não houve programação.'; end if;
  if v is null then
    if length(trim(coalesce(d->>'nome','')))<2 then raise exception 'Falta o nome da criança.'; end if;
    if i !~ '^[0-9]{1,2}$' or i::int>12 then raise exception 'Confira a idade.'; end if;
    if length(trim(coalesce(d->>'responsavel','')))<2 then raise exception 'Falta o nome do responsável.'; end if;
    if w is not null and w !~ '^[0-9]{10,13}$' then raise exception 'Confira o WhatsApp.'; end if;
    if not coalesce((d->>'aceite')::boolean,false) then raise exception 'Sem a autorização do responsável, os dados não podem ser guardados.'; end if;
    insert into public.visitantes(nome,idade,sala_id,responsavel,whatsapp,saude,imagem,termo,por) values(trim(d->>'nome'),i::int,s,trim(d->>'responsavel'),w,trim(coalesce(d->>'saude','')),coalesce((d->>'imagem')::boolean,false),app.versao_termo(),e.id) returning id into v; end if;
  insert into public.visitas(visitante_id,dia,turno,por) values(v,$1,$2,e.id) on conflict on constraint visitas_pkey do nothing; end $$;
create function public.k_desfaz_visita(v uuid, dia date, turno text) returns void language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.eu(); s text; begin select x.sala_id into s from public.visitantes x where x.id=v;
  if s is null or not app.pode_visita(e,case when e.papel='professor' then e.id end,s) then raise exception 'Você não tem permissão para isso.' using errcode='42501'; end if;
  delete from public.visitas x where x.visitante_id=v and x.dia=$2 and x.turno=$3; delete from public.visitantes x where x.id=v and not exists(select 1 from public.visitas y where y.visitante_id=v); end $$;
create function public.k_visitantes() returns json language plpgsql stable security definer set search_path='' as $$ begin perform app.exige('admin','secretaria');
  return (select coalesce(json_agg(json_build_object('id',v.id,'nome',v.nome,'idade',v.idade,'sala',v.sala_id,'saude',v.saude,'imagem',v.imagem,'responsavel',v.responsavel,'whatsapp',v.whatsapp,'dias',z.dias,'ultima',z.ultima,'turno',z.turno) order by z.ultima desc,lower(v.nome)),'[]') from public.visitantes v
    join lateral (select json_agg(json_build_object('dia',x.dia,'turno',x.turno) order by x.dia desc,x.turno desc) dias,max(x.dia) ultima,(array_agg(x.turno order by x.dia desc))[1] turno from public.visitas x where x.visitante_id=v.id) z on true); end $$;
create function public.k_apagar_visitante(v uuid) returns void language plpgsql security definer set search_path='' as $$ begin perform app.exige('admin','secretaria'); delete from public.visitantes x where x.id=v; end $$;
-- virou aluno: as visitas ficam no histórico da criança, e os dados de visitante são apagados
create function public.k_visitante_aluno(v uuid, crianca uuid) returns void language plpgsql security definer set search_path='' as $$ declare e public.equipe := app.exige('admin','secretaria'); t text; begin
  if not exists(select 1 from public.criancas c where c.id=$2) then raise exception 'Cadastro não encontrado.'; end if;
  select string_agg(to_char(x.dia,'DD/MM/YYYY'),', ' order by x.dia) into t from public.visitas x where x.visitante_id=v; if t is null then return; end if;
  perform app.anota($2,'crianca',e.id,'Era visitante','','Visitou em '||t); delete from public.visitantes x where x.id=v; end $$;

create or replace function app.exportar() returns json language plpgsql stable security definer set search_path='' as $$
begin
  return json_build_object('gerado_em',now(),'versao',1,'salas',(select json_agg(x) from public.salas x),'equipe',(select coalesce(json_agg(to_jsonb(x)-'user_id'),'[]') from public.equipe x),'criancas',(select coalesce(json_agg(x),'[]') from public.criancas x),
   'responsaveis',(select coalesce(json_agg(to_jsonb(x)-'user_id'),'[]') from public.responsaveis x),'vinculos',(select coalesce(json_agg(x),'[]') from public.vinculos x),'termos',(select coalesce(json_agg(x),'[]') from public.termos x),'fotos',(select coalesce(json_agg(x),'[]') from public.fotos x),'historico',(select coalesce(json_agg(x),'[]') from public.historico x),'ajustes',(select json_agg(x) from app.ajustes x),'sem_programacao',(select coalesce(json_agg(x),'[]') from public.sem_programacao x),'chamadas',(select coalesce(json_agg(x),'[]') from public.chamadas x),'presencas',(select coalesce(json_agg(x),'[]') from public.presencas x),'acompanhamentos',(select coalesce(json_agg(x),'[]') from public.acompanhamentos x),'reunioes',(select coalesce(json_agg(x),'[]') from public.reunioes x),'contas_familia',(select coalesce(json_agg(to_jsonb(x)-'user_id'),'[]') from public.contas_familia x),'cadastros_familia',(select coalesce(json_agg(to_jsonb(x)-'conta'),'[]') from public.cadastros_familia x),'chegadas',(select coalesce(json_agg(to_jsonb(x)-'conta'),'[]') from public.chegadas x),'fotos_boas',(select count(*) from public.fotos_grandes),'meditacoes',(select coalesce(json_agg(x),'[]') from public.meditacoes x),'saidas',(select coalesce(json_agg(x),'[]') from public.saidas x),'visitantes',(select coalesce(json_agg(x),'[]') from public.visitantes x),'visitas',(select coalesce(json_agg(x),'[]') from public.visitas x),'top_periodos',(select coalesce(json_agg(x),'[]') from public.top_periodos x),'registros',(select coalesce(json_agg(x),'[]') from public.registros x),'cultos',(select coalesce(json_agg(x),'[]') from public.cultos x),'top_regras',(select coalesce(json_agg(x),'[]') from public.top_regras x),'top_fechados',(select coalesce(json_agg(x),'[]') from public.top_fechados x),'top_resultados',(select coalesce(json_agg(x),'[]') from public.top_resultados x),'avisos_falta',(select coalesce(json_agg(to_jsonb(x)-'conta'),'[]') from public.avisos_falta x),'presencas_equipe',(select coalesce(json_agg(x),'[]') from public.presencas_equipe x)); end $$;

-- quem pode chamar o quê
revoke all on all functions in schema app from public;
do $$ declare f record; begin
  for f in select p.oid::regprocedure s, p.proname n from pg_proc p where p.pronamespace='public'::regnamespace and (p.proname like 'k\_%' or p.proname like 'srv\_%') loop
    execute format('revoke all on function %s from public, anon, authenticated', f.s);
    if f.n like 'k\_%' then execute format('grant execute on function %s to authenticated', f.s); else execute format('grant execute on function %s to service_role', f.s); end if;
  end loop; end $$;
