-- Ano de 2027 (26/12/2026): a programação vai de 14/02 a 21/11, em três trimestres: bronze, prata e ouro. Fora desse período não há chamada nem falta.
create or replace function app.periodo(a int, t int, out ini date, out fim date) returns record language sql stable security definer set search_path='' as $$
  select coalesce(x.ini,case when a<2027 then make_date(a,(t-1)*3+1,1) when t<4 then make_date(a,(t-1)*3+2,1) end), coalesce(x.fim+1,case when a<2027 then (make_date(a,(t-1)*3+1,1)+interval '3 months')::date when t<3 then make_date(a,t*3+2,1) when t=3 then make_date(a,12,1) end) from (select 1) u left join public.top_periodos x on x.ano=a and x.tri=t $$;
insert into public.top_periodos values(2027,1,'2027-02-14','2027-05-22'),(2027,2,'2027-05-23','2027-08-28'),(2027,3,'2027-08-29','2027-11-21');
create function app.tem_programacao(d date) returns boolean language sql stable security definer set search_path='' as $$ select d<date '2027-01-01' or d between (select p.ini from app.periodo(date_part('year',d)::int,1) p) and (select p.fim-1 from app.periodo(date_part('year',d)::int,3) p) $$;
create or replace function app.domingos() returns setof date language sql stable security definer set search_path='' as
$$ select d::date from app.ajustes a, generate_series(a.inicio_chamadas::timestamp, app.hoje()::timestamp, interval '7 days') d where app.tem_programacao(d::date) $$;
-- até 31 de março a mudança por idade é automática; depois, só com a aprovação de um administrador
create function app.ate_marco() returns boolean language sql stable set search_path='' as $$ select app.hoje()<=make_date(date_part('year',app.hoje())::int,3,31) $$;
create or replace function app.guarda_sala() returns trigger language plpgsql security definer set search_path='' as $$ begin
  if tg_op='INSERT' or (new.nascimento is distinct from old.nascimento and (old.sala_id is null or app.ate_marco())) then new.sala_id := app.sala_idade(new.nascimento,app.hoje()); end if; return new; end $$;
create or replace function app.anota_troca() returns trigger language plpgsql security definer set search_path='' as $$ declare a text := app.sala(old); b text := app.sala(new); begin
  if a is distinct from b and a is not null then insert into public.trocas_sala(crianca_id,de,para,prof_de,prof_para,por) values(new.id,a,b,old.professor_id,new.professor_id,case when coalesce(current_setting('kids.auto',true),'')<>'1' then (select q.id from public.equipe q where q.user_id=auth.uid()) end); end if; return null; end $$;
create function app.vira_salas() returns int language plpgsql security definer set search_path='' as $$ declare m record; k public.criancas; p uuid; n int := 0; begin
  if not app.ate_marco() then return 0; end if; perform set_config('kids.auto','1',true);
  for m in select * from app.mudancas() x where x.para is not null loop
    select * into k from public.criancas c where c.id=m.id for update; p := case when exists(select 1 from public.equipe q where q.id=k.professor_id and q.sala_id=m.para) then k.professor_id end;
    perform app.anota(k.id,'crianca',null,'Sala',(select nome from public.salas where salas.id=m.de),(select nome from public.salas where salas.id=m.para)||' (automática, pela idade)');
    perform app.anota(k.id,'crianca',null,'Professor',(select nome from public.equipe q where q.id=k.professor_id),(select nome from public.equipe q where q.id=p));
    update public.criancas c set sala_id=m.para,sala_excecao=null,excecao_ano=null,excecao_motivo=null,professor_id=p where c.id=k.id; n := n+1; end loop;
  perform set_config('kids.auto','',true); return n; end $$;
-- roda toda madrugada, junto com o backup, e quando alguém da coordenação entra
create or replace function public.srv_backup_fim(t int) returns void language plpgsql security definer set search_path='' as $$ begin perform app.vira_salas(); update app.backup set ultimo=now(),tamanho=t,criancas=(select count(*) from public.criancas) where so; end $$;
create function public.k_virada() returns int language plpgsql security definer set search_path='' as $$ begin perform app.exige('admin','secretaria'); return app.vira_salas(); end $$;

create or replace function public.k_tops(ano int, tri int) returns json language plpgsql stable security definer set search_path='' as $$
declare f public.top_fechados; begin perform app.exige('admin','secretaria');
  if $1 not between 2020 and 2100 or $2 not between 1 and 4 then raise exception 'Escolha o trimestre.'; end if;
  select * into f from public.top_fechados x where x.ano=$1 and x.tri=$2;
  return json_build_object('periodos',(select json_agg(json_build_object('tri',g,'ini',p.ini,'fim',p.fim-1) order by g) from generate_series(1,4) g, app.periodo($1,g) p where p.ini is not null),'abertos',(select coalesce(json_agg(g order by g),'[]') from generate_series(1,$2-1) g, app.periodo($1,g) p where p.fim<=app.hoje() and not exists(select 1 from public.top_fechados x where x.ano=$1 and x.tri=g) and exists(select 1 from app.dias d where d.dia>=p.ini and d.dia<p.fim)),'fechado',case when f.ano is not null then json_build_object('em',f.em,'por',(select nome from public.equipe where id=f.por)) end,'regras',case when f.ano is not null then f.regras::json else (select json_agg(r) from public.top_regras r) end,'terminou',(select p.fim from app.periodo($1,$2) p)<=app.hoje(),
    'criancas',case when f.ano is not null then (select coalesce(json_agg(r.dados||jsonb_build_object('id',r.crianca_id,'imagem',app.termo(r.crianca_id,'imagem')) order by (r.dados->>'pontos')::int desc),'[]') from public.top_resultados r where r.ano=$1 and r.tri=$2)
      else (select coalesce(json_agg(c.dados||jsonb_build_object('id',c.id,'nome',c.nome,'sala',c.sala,'programa',c.programa,'pontos',c.pontos,'top',c.top,'posicao',c.posicao,'imagem',app.termo(c.id,'imagem')) order by c.pontos desc,lower(c.nome)),'[]') from app.top_conta($1,$2) c) end,
    'medalhas',(select coalesce(json_agg(json_build_object('id',r.crianca_id,'tri',r.tri)),'[]') from public.top_resultados r where r.ano=$1 and (r.dados->>'top')::boolean)); end $$;
create or replace function public.k_top_fechar(ano int, tri int, fechar boolean) returns void language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.exige('admin','secretaria'); begin
  if (select p.ini from app.periodo($1,$2) p) is null then raise exception 'Este trimestre não existe neste ano.'; end if;
  if $3 then
    if (select p.fim from app.periodo($1,$2) p)>app.hoje() then raise exception 'Este trimestre ainda não terminou.'; end if;
    insert into public.top_fechados(ano,tri,por,regras) select $1,$2,e.id,jsonb_agg(r) from public.top_regras r on conflict on constraint top_fechados_pkey do nothing; if not found then raise exception 'Este trimestre já está fechado.'; end if;
    insert into public.top_resultados select $1,$2,c.id,c.dados||jsonb_build_object('nome',c.nome,'sala',c.sala,'programa',c.programa,'pontos',c.pontos,'top',c.top,'posicao',c.posicao) from app.top_conta($1,$2) c;
  else delete from public.top_fechados f where f.ano=$1 and f.tri=$2; if not found then return; end if; end if;
  perform app.anota(e.id,'equipe',e.id,'Tops, '||$2||'º trimestre de '||$1,case when $3 then 'Aberto' else 'Fechado' end,case when $3 then 'Fechado' else 'Aberto' end); end $$;
create or replace function public.k_top_periodos(ano int, datas json) returns void language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.exige('admin','secretaria'); r record; ant date; p record; begin
  if $1 is null or $1 not between 2020 and 2100 or $2->'lista' is null or json_array_length($2->'lista')<>(case when $1<2027 then 4 else 3 end) then raise exception 'Preencha todos os trimestres.'; end if;
  for r in select (x->>'tri')::int t, nullif(x->>'ini','')::date i, nullif(x->>'fim','')::date f from json_array_elements($2->'lista') x order by 1 loop
    if r.i is null or r.f is null or r.i>=r.f or date_part('year',r.i)<>$1 or date_part('year',r.f)<>$1 then raise exception 'Confira as datas do %º trimestre.', r.t; end if;
    if ant is not null and r.i<=ant then raise exception 'O %º trimestre começa antes de o anterior terminar.', r.t; end if; ant := r.f;
    select * into p from app.periodo($1,r.t); if p.ini=r.i and p.fim=r.f+1 then continue; end if;
    if exists(select 1 from public.top_fechados k where k.ano=$1 and k.tri=r.t) then raise exception 'O %º trimestre já foi fechado. Reabra antes de mudar as datas.', r.t; end if;
    insert into public.top_periodos values($1,r.t,r.i,r.f) on conflict on constraint top_periodos_pkey do update set ini=excluded.ini,fim=excluded.fim;
    perform app.anota(e.id,'equipe',e.id,'Datas do '||r.t||'º trimestre de '||$1,to_char(p.ini,'DD/MM')||' a '||to_char(p.fim-1,'DD/MM'),to_char(r.i,'DD/MM')||' a '||to_char(r.f,'DD/MM')); end loop; end $$;

-- quem pode chamar o quê
revoke all on all functions in schema app from public;
do $$ declare f record; begin
  for f in select p.oid::regprocedure s, p.proname n from pg_proc p where p.pronamespace='public'::regnamespace and (p.proname like 'k\_%' or p.proname like 'srv\_%') loop
    execute format('revoke all on function %s from public, anon, authenticated', f.s);
    if f.n like 'k\_%' then execute format('grant execute on function %s to authenticated', f.s); else execute format('grant execute on function %s to service_role', f.s); end if;
  end loop; end $$;
