-- 029: quem não quer receber o calendário no Google Agenda
alter table public.equipe add column sem_agenda boolean not null default false;
create or replace function public.k_meus_dados() returns json language sql stable security definer set search_path='' as $$ select json_build_object('nome',e.nome,'whatsapp',e.whatsapp,'nascimento',e.nascimento,'ga',e.ga,'culto',e.culto,'email',e.email,'login',(select u.email from auth.users u where u.id=e.user_id),'redes',e.redes,'sem_agenda',e.sem_agenda) from app.eu() e $$;
create or replace function public.k_salvar_meus_dados(d json) returns void language plpgsql security definer set search_path='' as $$ declare e public.equipe := app.eu(); n public.equipe; ex json := app.extras(d); w text := app.fone(d->>'whatsapp'); b date := nullif(d->>'nascimento','')::date; begin
  if w is not null and w !~ '^[0-9]{10,13}$' then raise exception 'Confira o WhatsApp, com DDD.'; end if; if b is not null and (b>app.hoje()-interval '10 years' or b<app.hoje()-interval '110 years') then raise exception 'Confira a data de nascimento.'; end if;
  update public.equipe q set whatsapp=w,nascimento=b,ga=ex->>'ga',culto=ex->>'culto',email=ex->>'email',redes=ex->>'redes',sem_agenda=coalesce((d->>'sem_agenda')::boolean,q.sem_agenda) where q.id=e.id returning * into n;
  perform app.anota(e.id,'equipe',e.id,'WhatsApp',e.whatsapp,n.whatsapp); perform app.anota(e.id,'equipe',e.id,'Aniversário',to_char(e.nascimento,'DD/MM/YYYY'),to_char(n.nascimento,'DD/MM/YYYY')); perform app.anota_extras(e.id,e,n); if n.sem_agenda<>e.sem_agenda then perform app.anota(e.id,'equipe',e.id,'Google Agenda',case when e.sem_agenda then 'Não recebe' else 'Recebe' end,case when n.sem_agenda then 'Não recebe' else 'Recebe' end); end if; end $$;
create or replace function public.srv_agenda() returns json language sql stable security definer set search_path='' as $$ select json_build_object(
  'eventos',(select coalesce(json_agg(z),'[]') from (select v.id,v.titulo,v.ini,v.fim,to_char(v.h_ini,'HH24:MI') h_ini,to_char(v.h_fim,'HH24:MI') h_fim,v.local,v.obs,v.tipo,v.apagado or v.interno tira,v.mudou from public.eventos v where (v.sinc is null or v.sinc<v.mudou) and not (v.sinc is null and (v.apagado or v.interno)) order by v.ini limit 80) z),
  'gente',(select coalesce(json_agg(distinct lower(coalesce(nullif(q.email,''),u.email))),'[]') from public.equipe q left join auth.users u on u.id=q.user_id where q.situacao='aprovado' and not q.sem_agenda and coalesce(nullif(q.email,''),u.email) is not null)) $$;
create or replace function public.k_agenda(ano int) returns json language plpgsql stable security definer set search_path='' as $$ declare e public.equipe := app.eu(); m text; begin
  if $1 not between 2020 and 2100 then raise exception 'Escolha o ano.'; end if; select lower(coalesce(nullif(e.email,''),u.email)) into m from auth.users u where u.id=e.user_id;
  return json_build_object('eventos',(select coalesce(json_agg(json_build_object('id',v.id,'titulo',v.titulo,'tipo',v.tipo,'ini',v.ini,'fim',v.fim,'h_ini',to_char(v.h_ini,'HH24:MI'),'h_fim',to_char(v.h_fim,'HH24:MI'),'local',v.local,'obs',v.obs,'interno',v.interno,'serie',v.serie) order by v.ini,v.h_ini nulls first,v.titulo),'[]')
      from public.eventos v where not v.apagado and v.ini<make_date($1+1,1,1) and v.fim>=make_date($1,1,1) and (not v.interno or e.papel in ('admin','secretaria'))),
    'google',(select json_build_object('ligado',a.cal is not null,'cal',a.cal,'ultimo',a.ultimo,'email',m,'sem',e.sem_agenda,'convidado',exists(select 1 from app.agenda_gente g where g.email=m and g.erro=''),'erro',case when e.papel='admin' then a.erro else '' end,
      'gente',case when e.papel in ('admin','secretaria') then (select count(*) from app.agenda_gente g where g.erro='') end,'falhou',case when e.papel in ('admin','secretaria') then (select coalesce(json_agg(g.email order by g.email),'[]') from app.agenda_gente g where g.erro<>'') end) from app.agenda a)); end $$;

-- quem pode chamar o quê
revoke all on all functions in schema app from public;
do $$ declare f record; begin
  for f in select p.oid::regprocedure s, p.proname n from pg_proc p where p.pronamespace='public'::regnamespace and (p.proname like 'k\_%' or p.proname like 'srv\_%') loop
    execute format('revoke all on function %s from public, anon, authenticated', f.s);
    if f.n like 'k\_%' then execute format('grant execute on function %s to authenticated', f.s); else execute format('grant execute on function %s to service_role', f.s); end if;
  end loop; end $$;
