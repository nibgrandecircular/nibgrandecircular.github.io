-- 026: outro horário conta falta (a secretaria pode aceitar), média exata já é top, folha do mês, gabarito junto da meditação e calendário anual ligado ao Google Agenda
update public.top_regras r set exata=true where r.programa<>'';

-- veio em horário diferente do cadastro: guarda no dia, para uma troca de horário depois não mexer no passado
alter table public.presencas add column fora boolean not null default false, add column aceita boolean, add column aceita_motivo text not null default '' check (length(aceita_motivo)<=200), add column aceita_por uuid references public.equipe(id) on delete set null, add column aceita_em timestamptz;
update public.presencas p set fora=true from public.criancas c where c.id=p.crianca_id and p.turno<>c.turno;
create function app.marca_fora() returns trigger language plpgsql set search_path='' as $$ begin new.fora := exists(select 1 from public.criancas c where c.id=new.crianca_id and c.turno<>new.turno); return new; end $$;
create trigger marca_fora before insert on public.presencas for each row execute function app.marca_fora();
create or replace view app.dias as select p.crianca_id, p.dia, bool_or(p.situacao='presente' and (not p.fora or coalesce(p.aceita,false))) veio, coalesce(min(p.atraso) filter (where p.situacao='presente' and (not p.fora or coalesce(p.aceita,false))),0) atraso,
    coalesce(max(p.motivo) filter (where p.situacao='faltou'),'') motivo, coalesce(string_agg(nullif(p.obs,''),'. ' order by p.turno),'') obs,
    coalesce(bool_or(p.situacao='presente' and p.fora),false) outro,
    coalesce(bool_or(p.situacao='presente' and p.fora),false) and not bool_or(p.situacao='presente' and (not p.fora or coalesce(p.aceita,false))) fora
  from public.presencas p join public.chamadas k using(dia,turno,professor_id) join public.criancas c on c.id=p.crianca_id
  where (p.situacao='presente' or k.fechada_em is not null) and not exists(select 1 from public.sem_programacao s where s.dia=p.dia and s.turno=p.turno) group by p.crianca_id,p.dia;
create function app.fora() returns table(crianca_id uuid, dia date, turno text, aceita boolean, motivo text, por uuid) language sql stable security definer set search_path='' as $$
  select p.crianca_id,p.dia,p.turno,p.aceita,p.aceita_motivo,p.aceita_por from public.presencas p join app.dias d on d.crianca_id=p.crianca_id and d.dia=p.dia join public.criancas c on c.id=p.crianca_id
  where p.situacao='presente' and p.fora and c.ativa and p.dia>=app.hoje()-120 and (d.fora or p.aceita) $$;
create function public.k_fora() returns json language plpgsql stable security definer set search_path='' as $$ begin perform app.exige('admin','secretaria');
  return (select coalesce(json_agg(json_build_object('id',c.id,'nome',c.nome,'sala',app.sala(c),'de',c.turno,'foi',x.turno,'dia',x.dia,'aceita',x.aceita,'motivo',x.motivo,'por',(select q.nome from public.equipe q where q.id=x.por),'professor',(select q.nome from public.equipe q where q.id=c.professor_id),
      'vezes',(select count(distinct p.dia) from public.presencas p where p.crianca_id=c.id and p.fora and p.situacao='presente' and date_part('year',p.dia)=date_part('year',x.dia))) order by x.aceita is not null,x.dia desc,lower(c.nome)),'[]') from app.fora() x join public.criancas c on c.id=x.crianca_id); end $$;
create function public.k_fora_decidir(c uuid, dia date, turno text, aceita boolean, motivo text default '') returns void language plpgsql security definer set search_path='' as $$ declare e public.equipe := app.exige('admin','secretaria'); o public.presencas; begin
  if $4 is null then raise exception 'Escolha o que fazer.'; end if; if $4 and length(trim(coalesce($5,'')))<3 then raise exception 'Escreva o motivo para aceitar.'; end if;
  perform app.tri_aberto($2); select * into o from public.presencas p where p.crianca_id=$1 and p.dia=$2 and p.turno=$3 and p.fora and p.situacao='presente' for update; if o.crianca_id is null then raise exception 'Registro não encontrado.'; end if;
  update public.presencas p set aceita=$4,aceita_motivo=case when $4 then trim($5) else '' end,aceita_por=e.id,aceita_em=now() where p.crianca_id=$1 and p.dia=$2 and p.turno=$3;
  perform app.anota($1,'crianca',e.id,'Veio em outro horário, '||app.txt($2,$3),case when o.aceita then 'Presença aceita: '||o.aceita_motivo when o.aceita is null then 'A decidir' else 'Conta falta' end,case when $4 then 'Presença aceita: '||trim($5) else 'Conta falta' end); end $$;

create or replace function app.divergencias() returns table(crianca_id uuid, dia date, turno text, professor_id uuid) language sql stable security definer set search_path='' as $$
  select p.crianca_id,p.dia,p.turno,p.professor_id from public.presencas p join app.dias d on d.crianca_id=p.crianca_id and d.dia=p.dia and not d.veio and not d.fora where p.situacao='faltou' and p.dia>=app.hoje()-60
    and (exists(select 1 from public.avisos_falta a where a.crianca_id=p.crianca_id and a.dia=p.dia and a.veio) or exists(select 1 from public.chegadas c where c.crianca_id=p.crianca_id and c.dia=p.dia)) $$;

create or replace function public.k_faltas() returns json language plpgsql stable security definer set search_path='' as $$
declare e public.equipe := app.eu(); ini date := make_date(date_part('year',app.hoje())::int,1,1); begin
  return (select coalesce(json_agg(json_build_object('id',c.id,'nome',c.nome,'sala',app.sala(c),'turno',c.turno,'professor',(select nome from public.equipe where id=c.professor_id),'professor_id',c.professor_id,
      'seguidas',f.seguidas,'ano',f.ano,'justificadas',f.justificadas,'atrasos',f.atrasos,'ultima',f.ultima,'motivo',f.motivo,'obs',f.obs,'anotado',(select max(em) from public.acompanhamentos m where m.crianca_id=c.id)) order by f.seguidas desc,f.ano desc,lower(c.nome)),'[]'::json)
    from public.criancas c join lateral (select u.ultima, count(*) filter (where not d.veio and (u.apareceu is null or d.dia>u.apareceu)) seguidas, count(*) filter (where not d.veio and d.dia>=ini) ano,
        count(*) filter (where not d.veio and d.dia>=ini and d.motivo<>'') justificadas, count(*) filter (where d.veio and d.atraso>0 and d.dia>=ini) atrasos,
        (array_agg(d.motivo order by d.dia desc) filter (where not d.veio))[1] motivo, (array_agg(d.obs order by d.dia desc) filter (where not d.veio))[1] obs
      from app.dias d, (select max(z.dia) filter (where z.veio) ultima,max(z.dia) filter (where z.veio or z.fora) apareceu from app.dias z where z.crianca_id=c.id) u where d.crianca_id=c.id group by u.ultima,u.apareceu) f on true
    where c.ativa and (e.papel in ('admin','secretaria') or c.professor_id=e.id) and (f.ano>0 or f.seguidas>0 or f.atrasos>0)); end $$;

create or replace function public.k_frequencia(c uuid, ano int) returns json language plpgsql stable security definer set search_path='' as $$
declare e public.equipe := app.eu(); begin perform app.pode_ver(e,c);
  return (select json_build_object('id',k.id,'nome',k.nome,'nascimento',k.nascimento,'sala',app.sala(k),'turno',k.turno,'inicio',(select inicio_chamadas from app.ajustes),
    'dias',(select coalesce(json_agg(json_build_object('dia',d.dia,'veio',d.veio,'atraso',d.atraso,'motivo',d.motivo,'obs',d.obs,'outro',d.outro,'fora',d.fora) order by d.dia),'[]'::json) from app.dias d where d.crianca_id=k.id and date_part('year',d.dia)=$2),
    'sem',(select coalesce(json_agg(s.dia),'[]'::json) from public.sem_programacao s where s.turno=k.turno and date_part('year',s.dia)=$2),
    'notas',(select coalesce(json_agg(json_build_object('id',m.id,'texto',m.texto,'em',m.em,'mudado_em',m.mudado_em,'autor',coalesce(q.nome,'Alguém que já saiu'),'minha',m.autor_id=e.id or e.papel='admin') order by m.em desc),'[]'::json) from public.acompanhamentos m left join public.equipe q on q.id=m.autor_id where m.crianca_id=k.id)) from public.criancas k where k.id=c); end $$;

create or replace function public.k_familia() returns json language plpgsql stable security definer set search_path='' as $$
declare f public.contas_familia := app.fam(); begin
  return json_build_object('nome',f.nome,'whatsapp',f.whatsapp,'hoje',app.hoje(),'inicio',(select inicio_chamadas from app.ajustes),'termo',app.versao_termo(),'salas',(select json_agg(s order by s.ordem) from public.salas s),
    'criancas',(select coalesce(json_agg(json_build_object('id',k.id,'nome',k.nome,'nascimento',k.nascimento,'turno',k.turno,'sala',app.sala(k),'saude',k.saude,'atipica',k.atipica,'atipica_desc',k.atipica_desc,'imagem',app.termo(k.id,'imagem'),'autoriza_foto',app.termo(k.id,'foto'),
        'professor',(select split_part(q.nome,' ',1) from public.equipe q where q.id=k.professor_id),
        'avisos',(select coalesce(json_agg(json_build_object('dia',v.dia,'veio',v.veio,'motivo',v.motivo,'obs',v.obs,'quem',v.quem) order by v.dia),'[]'::json) from public.avisos_falta v where v.crianca_id=k.id and v.dia>=app.hoje()-90),'chegadas',(select coalesce(json_agg(z.dia),'[]'::json) from public.chegadas z where z.crianca_id=k.id and z.dia>=app.hoje()-90),'diverge',(select coalesce(json_agg(v.dia),'[]'::json) from app.divergencias() v where v.crianca_id=k.id),
        'sem',(select coalesce(json_agg(s.dia),'[]'::json) from public.sem_programacao s where s.turno=k.turno and s.dia>=app.hoje()-90),
        'dias',(select coalesce(json_agg(json_build_object('dia',d.dia,'veio',d.veio,'atraso',d.atraso,'fora',d.fora) order by d.dia desc),'[]'::json) from (select * from app.dias z where z.crianca_id=k.id order by z.dia desc limit 12) d)) order by k.nascimento),'[]'::json)
      from public.criancas k where app.meu_filho(f.user_id,k.id)),
    'pedidos',(select coalesce(json_agg(json_build_object('id',p.id,'nome',p.nome,'nascimento',p.nascimento,'turno',p.turno,'saude',p.saude,'atipica',p.atipica,'atipica_desc',p.atipica_desc,'parentesco',p.parentesco,'descricao',p.descricao,'outros',p.outros,'imagem',p.imagem,'foto',p.foto,'situacao',p.situacao,'recado',p.recado) order by p.criado_em),'[]'::json)
      from public.cadastros_familia p where p.conta=f.user_id and p.situacao<>'aprovado')); end $$;

create or replace function public.k_avisos() returns json language plpgsql stable security definer set search_path='' as $$
declare e public.equipe := app.eu(); begin
  return json_build_object('mudar',case when e.papel='professor' then 0 else (select count(*) from app.mudancas()) end,'trocas',(select count(*) from app.trocas_de(e) x where x.em>coalesce(e.viu_trocas,e.criado_em) and x.por is distinct from e.id),
    'visitas3',(select count(*) from public.visitantes v where app.pode_visita(e,case when e.papel='professor' then e.id end,v.sala_id) and app.visita_seguida(v.id)>=3 and (select max(x.dia) from public.visitas x where x.visitante_id=v.id)>=app.hoje()-13),'familias',(select count(*) from public.cadastros_familia p where p.situacao='pendente' and e.papel<>'professor'),'chamadas',(select count(*) from app.esperadas() x where x.fechada_em is null and (e.papel<>'professor' or x.professor_id=e.id)),
    'fora',case when e.papel='professor' then 0 else (select count(*) from app.fora() x where x.aceita is null) end,'atencao',(select count(*) from json_array_elements(public.k_faltas()) j where (j->>'seguidas')::int>=2)); end $$;

create or replace function public.k_top_dias(c uuid, ano int, tri int) returns json language plpgsql stable security definer set search_path='' as $$
declare i date; f date; begin perform app.exige('admin','secretaria'); select p.ini,p.fim into i,f from app.periodo($2,$3) p;
  return (select coalesce(json_agg(json_build_object('dia',x.d,'veio',p.veio,'fora',p.fora,'atraso',p.atraso,'motivo',p.motivo,'med',g.meditacao,'vers',g.versiculos,'culto',u.crianca_id is not null) order by x.d desc),'[]') from (select g::date d from generate_series(i,f-1,interval '1 day') g where extract(dow from g)=0 and g::date<=app.hoje()) x
    left join app.dias p on p.crianca_id=c and p.dia=x.d left join public.registros g on g.crianca_id=c and g.dia=x.d left join public.cultos u on u.crianca_id=c and u.dia=x.d); end $$;

-- a mesma conta serve para o trimestre e para o mês
create or replace function app.conta(i date, f date) returns table(id uuid, nome text, sala text, programa text, dados jsonb, nota numeric, top boolean) language sql stable security definer set search_path='' as $$
  with per as (select i ini,f fim),
  b as (select c.id,c.nome,c.professor_id,c.atipica,s.id sala,s.programa,s.versiculos vq,r.presenca,r.pontualidade,r.atraso,r.justificada,r.med_regular,r.med_bom,r.med_otimo,case when s.versiculos>0 then r.versiculo else 0 end versiculo,r.culto,r.minimo,r.exata,case when c.atipica then r.valor_atipica else r.valor end lim
    from public.criancas c join public.salas s on s.id=app.sala(c) join public.top_regras r on r.programa=s.programa where c.ativa),
  ap as (select s.programa,g.dia,bool_or(g.meditacao is not null) m,bool_or(g.versiculos is not null) v from public.registros g join public.criancas c on c.id=g.crianca_id join public.salas s on s.id=app.sala(c),per where g.dia>=per.ini and g.dia<per.fim group by 1,2),
  cp as (select distinct u.dia from public.cultos u,per where u.dia>=per.ini and u.dia<per.fim),
  p as (select b.*,d.*,coalesce(g.m0,0) m0,coalesce(g.m1,0) m1,coalesce(g.m2,0) m2,coalesce(g.m3,0) m3,coalesce(g.v,0) v,u.cul from b
    cross join lateral (select count(*) nd,count(*) filter (where d.veio) pres,count(*) filter (where d.veio and d.atraso>0) atr,count(*) filter (where not d.veio and d.motivo='') fal,count(*) filter (where not d.veio and d.motivo<>'') jus,
        count(*) filter (where ap.m) nm,count(*) filter (where ap.v) nv,count(*) filter (where cp.dia is not null) nc from per,app.dias d left join ap on ap.programa=b.programa and ap.dia=d.dia left join cp on cp.dia=d.dia where d.crianca_id=b.id and d.dia>=per.ini and d.dia<per.fim) d
    cross join lateral (select count(*) filter (where g.meditacao=0) m0,count(*) filter (where g.meditacao=1) m1,count(*) filter (where g.meditacao=2) m2,count(*) filter (where g.meditacao=3) m3,sum(least(g.versiculos,b.vq)) v from public.registros g,per where g.crianca_id=b.id and g.dia>=per.ini and g.dia<per.fim) g
    cross join lateral (select count(*) cul from public.cultos u,per where u.crianca_id=b.id and u.dia>=per.ini and u.dia<per.fim) u),
  s as (select p.*,pres*presenca+pres*pontualidade-atr*least(atraso,pontualidade)+jus*justificada+m1*med_regular+m2*med_bom+m3*med_otimo+case when vq>0 then v*versiculo/vq else 0 end+least(cul,nc)*culto pts,nd*(presenca+pontualidade)+nm*med_otimo+nv*versiculo+nc*culto maxi from p),
  o as (select s.*,case when maxi>0 then least(10,round(10*pts/maxi,2)) else 0 end nt from s)
  select o.id,o.nome,o.sala,o.programa,jsonb_build_object('pres',pres,'atr',atr,'fal',fal,'jus',jus,'m0',m0,'m1',m1,'m2',m2,'m3',m3,'v',v,'cul',cul,'nd',nd,'nm',nm,'nv',nv,'nc',nc,'vq',vq,'lim',lim,'pts',round(pts,2),'max',round(maxi,2),'professor',(select q.nome from public.equipe q where q.id=o.professor_id)),nt,nd>=minimo and nt>0 and (nt>lim or (exata and nt=lim)) from o $$;
create or replace function app.top_conta(a int, t int) returns table(id uuid, nome text, sala text, programa text, dados jsonb, nota numeric, top boolean) language sql stable security definer set search_path='' as $$ select c.* from app.periodo(a,t) p, app.conta(p.ini,p.fim) c $$;
create function public.k_mes(ano int, mes int) returns json language plpgsql stable security definer set search_path='' as $$ declare e public.equipe := app.eu(); i date; f date; begin
  if $1 not between 2020 and 2100 or $2 not between 1 and 12 then raise exception 'Escolha o mês.'; end if; i := make_date($1,$2,1); f := (i+interval '1 month')::date; perform app.exige('admin','secretaria');
  return json_build_object('domingos',(select coalesce(json_agg(d order by d),'[]') from app.domingos() d where d>=i and d<f and d not in (select s.dia from public.sem_programacao s group by s.dia having count(*)=2)),
    'criancas',(select coalesce(json_agg(c.dados||jsonb_build_object('id',c.id,'nome',c.nome,'sala',c.sala,'programa',c.programa,'nota',c.nota) order by c.sala,c.dados->>'professor',lower(c.nome)),'[]') from app.conta(i,f) c)); end $$;

create function public.k_gabaritos(semana date) returns json language plpgsql stable security definer set search_path='' as $$ begin perform app.exige('admin','secretaria'); return (select coalesce(json_object_agg(g.sala_id,g.itens),'{}') from public.gabaritos g where g.semana=$1); end $$;

-- calendário do ano. Interno: só secretaria e administradores veem, e não vai para o Google
create table public.eventos(id uuid primary key default gen_random_uuid(), titulo text not null check (length(trim(titulo)) between 2 and 120), tipo text not null check (tipo in ('programacao','reuniao','evento','prazo','recesso')),
  ini date not null, fim date not null, h_ini time, h_fim time, local text not null default '' check (length(local)<=160), obs text not null default '' check (length(obs)<=1000), interno boolean not null default false, serie uuid,
  apagado boolean not null default false, mudou timestamptz not null default clock_timestamp(), sinc timestamptz, por uuid references public.equipe(id) on delete set null, check (fim>=ini and fim-ini<=120), check (h_fim is null or h_ini is not null), check (h_fim is null or fim>ini or h_fim>h_ini));
create index on public.eventos(ini); create index on public.eventos(serie);
create table app.agenda(so boolean primary key default true check (so), marca text check (marca ~ '^[0-9a-f]{64}$'), cal text, ultimo timestamptz, erro text not null default ''); insert into app.agenda(so) values(true);
create table app.agenda_gente(email text primary key, em timestamptz not null default now(), erro text not null default '');
do $$ declare t text; begin foreach t in array array['public.eventos','app.agenda','app.agenda_gente'] loop execute format('alter table %s enable row level security', t); execute format('revoke all on %s from anon, authenticated', t); end loop; end $$;

create function public.k_agenda(ano int) returns json language plpgsql stable security definer set search_path='' as $$ declare e public.equipe := app.eu(); m text; begin
  if $1 not between 2020 and 2100 then raise exception 'Escolha o ano.'; end if; select lower(u.email) into m from auth.users u where u.id=e.user_id;
  return json_build_object('eventos',(select coalesce(json_agg(json_build_object('id',v.id,'titulo',v.titulo,'tipo',v.tipo,'ini',v.ini,'fim',v.fim,'h_ini',to_char(v.h_ini,'HH24:MI'),'h_fim',to_char(v.h_fim,'HH24:MI'),'local',v.local,'obs',v.obs,'interno',v.interno,'serie',v.serie) order by v.ini,v.h_ini nulls first,v.titulo),'[]')
      from public.eventos v where not v.apagado and v.ini<make_date($1+1,1,1) and v.fim>=make_date($1,1,1) and (not v.interno or e.papel in ('admin','secretaria'))),
    'google',(select json_build_object('ligado',a.cal is not null,'cal',a.cal,'ultimo',a.ultimo,'email',m,'convidado',exists(select 1 from app.agenda_gente g where g.email=m and g.erro=''),'erro',case when e.papel='admin' then a.erro else '' end,
      'gente',case when e.papel in ('admin','secretaria') then (select count(*) from app.agenda_gente g where g.erro='') end,'falhou',case when e.papel in ('admin','secretaria') then (select coalesce(json_agg(g.email order by g.email),'[]') from app.agenda_gente g where g.erro<>'') end) from app.agenda a)); end $$;
create function public.k_evento(d json) returns uuid language plpgsql security definer set search_path='' as $$ declare e public.equipe := app.exige('admin','secretaria'); i uuid := nullif(d->>'id','')::uuid; a date := nullif(d->>'ini','')::date; b date := coalesce(nullif(d->>'fim','')::date,nullif(d->>'ini','')::date); h1 time := nullif(d->>'h_ini','')::time; h2 time := nullif(d->>'h_fim','')::time;
    r text := coalesce(nullif(d->>'repete',''),'nao'); ate date := nullif(d->>'ate','')::date; x date; n int := 0; s uuid; o public.eventos; t text := trim(coalesce(d->>'titulo','')); begin
  if length(t) not between 2 and 120 then raise exception 'Escreva o nome do compromisso.'; end if; if a is null then raise exception 'Escolha a data.'; end if; if coalesce(d->>'tipo','') not in ('programacao','reuniao','evento','prazo','recesso') then raise exception 'Escolha o tipo.'; end if;
  if b<a then raise exception 'O último dia vem antes do primeiro.'; end if; if b-a>120 then raise exception 'O período ficou longo demais.'; end if; if h2 is not null and h1 is null then raise exception 'Coloque também a hora em que começa.'; end if; if h2 is not null and a=b and h2<=h1 then raise exception 'A hora do fim precisa ser depois do começo.'; end if;
  if length(coalesce(d->>'local',''))>160 or length(coalesce(d->>'obs',''))>1000 then raise exception 'O texto ficou grande demais.'; end if;
  if i is not null then
    select * into o from public.eventos v where v.id=i and not v.apagado for update; if o.id is null then raise exception 'Compromisso não encontrado.'; end if;
    update public.eventos v set titulo=t,tipo=d->>'tipo',ini=case when v.id=i then a else v.ini end,fim=case when v.id=i then b else v.ini+(b-a) end,h_ini=h1,h_fim=h2,local=trim(coalesce(d->>'local','')),obs=trim(coalesce(d->>'obs','')),interno=coalesce((d->>'interno')::boolean,false),mudou=clock_timestamp(),por=e.id
      where v.id=i or (coalesce((d->>'serie')::boolean,false) and v.serie=o.serie and v.ini>o.ini and not v.apagado); return i; end if;
  if r not in ('nao','semana','quinzena','mes') then raise exception 'Confira a repetição.'; end if; if r<>'nao' then if ate is null or ate<=a then raise exception 'Escolha até quando repete.'; end if; s := gen_random_uuid(); end if;
  x := a; loop exit when n>0 and (r='nao' or x>ate); if n>=60 then raise exception 'A repetição passou de 60 datas. Escolha um fim mais perto.'; end if;
    insert into public.eventos(titulo,tipo,ini,fim,h_ini,h_fim,local,obs,interno,serie,por) values(t,d->>'tipo',x,x+(b-a),h1,h2,trim(coalesce(d->>'local','')),trim(coalesce(d->>'obs','')),coalesce((d->>'interno')::boolean,false),s,e.id) returning id into o.id; if n=0 then i := o.id; end if;
    n := n+1; x := case r when 'semana' then a+7*n when 'quinzena' then a+14*n else (a+make_interval(months=>n))::date end; end loop; return i; end $$;
create function public.k_evento_apagar(i uuid, serie boolean default false) returns int language plpgsql security definer set search_path='' as $$ declare e public.equipe := app.exige('admin','secretaria'); o public.eventos; n int; begin
  select * into o from public.eventos v where v.id=$1 and not v.apagado; if o.id is null then raise exception 'Compromisso não encontrado.'; end if;
  update public.eventos v set apagado=true,mudou=clock_timestamp(),por=e.id where v.id=$1 or ($2 and v.serie=o.serie and v.ini>=o.ini and not v.apagado); get diagnostics n=row_count;
  perform app.anota(e.id,'equipe',e.id,'Calendário',o.titulo||', '||to_char(o.ini,'DD/MM/YYYY'),case when n>1 then 'Apagado, com mais '||n-1 else 'Apagado' end); return n; end $$;

-- o script do Google pergunta de tempos em tempos o que mudou e quem é da equipe
create function public.srv_agenda_chave(m text) returns boolean language sql stable security definer set search_path='' as $$ select exists(select 1 from app.agenda a where a.marca=m) $$;
create function public.srv_agenda() returns json language sql stable security definer set search_path='' as $$ select json_build_object(
  'eventos',(select coalesce(json_agg(z),'[]') from (select v.id,v.titulo,v.ini,v.fim,to_char(v.h_ini,'HH24:MI') h_ini,to_char(v.h_fim,'HH24:MI') h_fim,v.local,v.obs,v.tipo,v.apagado or v.interno tira,v.mudou from public.eventos v where (v.sinc is null or v.sinc<v.mudou) and not (v.sinc is null and (v.apagado or v.interno)) order by v.ini limit 80) z),
  'gente',(select coalesce(json_agg(distinct lower(u.email)),'[]') from public.equipe q join auth.users u on u.id=q.user_id where q.situacao='aprovado' and u.email is not null)) $$;
create function public.srv_agenda_fim(d json) returns void language plpgsql security definer set search_path='' as $$ declare x json; begin
  update app.agenda a set cal=coalesce(nullif(d->>'cal',''),a.cal),ultimo=now(),erro=left(coalesce(d->>'erro',''),300) where a.so;
  for x in select * from json_array_elements(coalesce(d->'eventos','[]')) loop update public.eventos v set sinc=(x->>'mudou')::timestamptz where v.id=(x->>'id')::uuid; end loop;
  if d->'gente' is not null then delete from app.agenda_gente g where g.email not in (select z->>'email' from json_array_elements(d->'gente') z);
    insert into app.agenda_gente(email,erro) select z->>'email',left(coalesce(z->>'erro',''),200) from json_array_elements(d->'gente') z on conflict (email) do update set erro=excluded.erro; end if;
  delete from public.eventos v where v.apagado and (v.sinc is null or v.sinc>=v.mudou) and v.mudou<now()-interval '60 days'; end $$;

create or replace function app.exportar() returns json language plpgsql stable security definer set search_path='' as $$
begin
  return json_build_object('gerado_em',now(),'versao',1,'salas',(select json_agg(x) from public.salas x),'equipe',(select coalesce(json_agg(to_jsonb(x)-'user_id'),'[]') from public.equipe x),'criancas',(select coalesce(json_agg(x),'[]') from public.criancas x),
   'responsaveis',(select coalesce(json_agg(to_jsonb(x)-'user_id'),'[]') from public.responsaveis x),'vinculos',(select coalesce(json_agg(x),'[]') from public.vinculos x),'termos',(select coalesce(json_agg(x),'[]') from public.termos x),'fotos',(select coalesce(json_agg(x),'[]') from public.fotos x),'historico',(select coalesce(json_agg(x),'[]') from public.historico x),'ajustes',(select json_agg(x) from app.ajustes x),'sem_programacao',(select coalesce(json_agg(x),'[]') from public.sem_programacao x),'chamadas',(select coalesce(json_agg(x),'[]') from public.chamadas x),'presencas',(select coalesce(json_agg(x),'[]') from public.presencas x),'acompanhamentos',(select coalesce(json_agg(x),'[]') from public.acompanhamentos x),'reunioes',(select coalesce(json_agg(x),'[]') from public.reunioes x),'contas_familia',(select coalesce(json_agg(to_jsonb(x)-'user_id'),'[]') from public.contas_familia x),'cadastros_familia',(select coalesce(json_agg(to_jsonb(x)-'conta'),'[]') from public.cadastros_familia x),'chegadas',(select coalesce(json_agg(to_jsonb(x)-'conta'),'[]') from public.chegadas x),'fotos_boas',(select count(*) from public.fotos_grandes),'meditacoes',(select coalesce(json_agg(x),'[]') from public.meditacoes x),'saidas',(select coalesce(json_agg(x),'[]') from public.saidas x),'visitantes',(select coalesce(json_agg(x),'[]') from public.visitantes x),'visitas',(select coalesce(json_agg(x),'[]') from public.visitas x),'top_periodos',(select coalesce(json_agg(x),'[]') from public.top_periodos x),'crachas',(select coalesce(json_agg(x),'[]') from public.crachas x),'trocas_sala',(select coalesce(json_agg(x),'[]') from public.trocas_sala x),'gabaritos',(select coalesce(json_agg(x),'[]') from public.gabaritos x),'correcoes',(select coalesce(json_agg(x),'[]') from public.correcoes x),'registros',(select coalesce(json_agg(x),'[]') from public.registros x),'cultos',(select coalesce(json_agg(x),'[]') from public.cultos x),'top_regras',(select coalesce(json_agg(x),'[]') from public.top_regras x),'top_fechados',(select coalesce(json_agg(x),'[]') from public.top_fechados x),'top_resultados',(select coalesce(json_agg(x),'[]') from public.top_resultados x),'avisos_falta',(select coalesce(json_agg(to_jsonb(x)-'conta'),'[]') from public.avisos_falta x),'presencas_equipe',(select coalesce(json_agg(x),'[]') from public.presencas_equipe x),'eventos',(select coalesce(json_agg(x),'[]') from public.eventos x),'registros_equipe',(select coalesce(json_agg(x),'[]') from public.registros_equipe x),'atividades',(select coalesce(json_agg(x),'[]') from public.atividades x),'participacoes',(select coalesce(json_agg(x),'[]') from public.participacoes x)); end $$;

-- quem pode chamar o quê
revoke all on all functions in schema app from public;
do $$ declare f record; begin
  for f in select p.oid::regprocedure s, p.proname n from pg_proc p where p.pronamespace='public'::regnamespace and (p.proname like 'k\_%' or p.proname like 'srv\_%') loop
    execute format('revoke all on function %s from public, anon, authenticated', f.s);
    if f.n like 'k\_%' then execute format('grant execute on function %s to authenticated', f.s); else execute format('grant execute on function %s to service_role', f.s); end if;
  end loop; end $$;
