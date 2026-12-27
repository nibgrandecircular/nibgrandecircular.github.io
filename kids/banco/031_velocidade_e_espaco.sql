-- 031: ano cheio com 450 crianças: tops e folha do mês mais rápidos, backup mais leve e arquivos de meditação que não servem mais saem do sistema
CREATE OR REPLACE FUNCTION app.conta(i date, f date)
 RETURNS TABLE(id uuid, nome text, sala text, programa text, dados jsonb, nota numeric, top boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with per as (select i ini,f fim),
  cs as materialized (select c.id,c.nome,c.professor_id,c.atipica,c.ativa,app.sala(c) sala from public.criancas c),
  b as materialized (select c.id,c.nome,c.professor_id,c.atipica,s.id sala,s.programa,s.versiculos vq,r.presenca,r.pontualidade,r.atraso,r.justificada,r.med_regular,r.med_bom,r.med_otimo,case when s.versiculos>0 then r.versiculo else 0 end versiculo,r.culto,r.minimo,r.exata,case when c.atipica then r.valor_atipica else r.valor end lim
    from cs c join public.salas s on s.id=c.sala join public.top_regras r on r.programa=s.programa where c.ativa),
  gs as materialized (select g.crianca_id,g.dia,g.meditacao,g.versiculos from public.registros g,per where g.dia>=per.ini and g.dia<per.fim),
  us as materialized (select u.crianca_id,u.dia from public.cultos u,per where u.dia>=per.ini and u.dia<per.fim),
  ap as materialized (select s.programa,g.dia,bool_or(g.meditacao is not null) m,bool_or(g.versiculos is not null) v from gs g join cs c on c.id=g.crianca_id join public.salas s on s.id=c.sala group by 1,2),
  cp as materialized (select distinct u.dia from us u),
  ds as materialized (select d.* from app.dias d where d.dia>=i and d.dia<f),
  d as materialized (select b.id crianca_id,count(*) nd,count(*) filter (where d.veio) pres,count(*) filter (where d.veio and d.atraso>0) atr,count(*) filter (where not d.veio and d.motivo='') fal,count(*) filter (where not d.veio and d.motivo<>'') jus,
      count(*) filter (where ap.m) nm,count(*) filter (where ap.v) nv,count(*) filter (where cp.dia is not null) nc from ds d join b on b.id=d.crianca_id left join ap on ap.programa=b.programa and ap.dia=d.dia left join cp on cp.dia=d.dia group by b.id),
  g as materialized (select b.id crianca_id,count(*) filter (where g.meditacao=0) m0,count(*) filter (where g.meditacao=1) m1,count(*) filter (where g.meditacao=2) m2,count(*) filter (where g.meditacao=3) m3,sum(least(g.versiculos,b.vq)) v from gs g join b on b.id=g.crianca_id group by b.id),
  u as materialized (select u.crianca_id,count(*) cul from us u group by 1),
  p as (select b.*,coalesce(d.nd,0) nd,coalesce(d.pres,0) pres,coalesce(d.atr,0) atr,coalesce(d.fal,0) fal,coalesce(d.jus,0) jus,coalesce(d.nm,0) nm,coalesce(d.nv,0) nv,coalesce(d.nc,0) nc,coalesce(g.m0,0) m0,coalesce(g.m1,0) m1,coalesce(g.m2,0) m2,coalesce(g.m3,0) m3,coalesce(g.v,0) v,coalesce(u.cul,0) cul
    from b left join d on d.crianca_id=b.id left join g on g.crianca_id=b.id left join u on u.crianca_id=b.id),
  s as (select p.*,pres*presenca+pres*pontualidade-atr*least(atraso,pontualidade)+jus*justificada+m1*med_regular+m2*med_bom+m3*med_otimo+case when vq>0 then v*versiculo/vq else 0 end+least(cul,nc)*culto pts,nd*(presenca+pontualidade)+nm*med_otimo+nv*versiculo+nc*culto maxi from p),
  o as (select s.*,case when maxi>0 then least(10,round(10*pts/maxi,2)) else 0 end nt from s)
  select o.id,o.nome,o.sala,o.programa,jsonb_build_object('pres',pres,'atr',atr,'fal',fal,'jus',jus,'m0',m0,'m1',m1,'m2',m2,'m3',m3,'v',v,'cul',cul,'nd',nd,'nm',nm,'nv',nv,'nc',nc,'vq',vq,'lim',lim,'pts',round(pts,2),'max',round(maxi,2),'professor',(select q.nome from public.equipe q where q.id=o.professor_id)),nt,nd>=minimo and nt>0 and (nt>lim or (exata and nt=lim)) from o $function$;

-- a cópia diária é montada sem carregar as fotos na memória. Tabela nova entra aqui, em app.copia
CREATE OR REPLACE FUNCTION app.copia()
 RETURNS json
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  return json_build_object('gerado_em',now(),'versao',1,'salas',(select json_agg(x) from public.salas x),'equipe',(select coalesce(json_agg(to_jsonb(x)-'user_id'),'[]') from public.equipe x),'criancas',(select coalesce(json_agg(x),'[]') from public.criancas x),
   'responsaveis',(select coalesce(json_agg(to_jsonb(x)-'user_id'),'[]') from public.responsaveis x),'vinculos',(select coalesce(json_agg(x),'[]') from public.vinculos x),'termos',(select coalesce(json_agg(x),'[]') from public.termos x),'historico',(select coalesce(json_agg(x),'[]') from public.historico x),'ajustes',(select json_agg(x) from app.ajustes x),'sem_programacao',(select coalesce(json_agg(x),'[]') from public.sem_programacao x),'chamadas',(select coalesce(json_agg(x),'[]') from public.chamadas x),'presencas',(select coalesce(json_agg(x),'[]') from public.presencas x),'acompanhamentos',(select coalesce(json_agg(x),'[]') from public.acompanhamentos x),'reunioes',(select coalesce(json_agg(x),'[]') from public.reunioes x),'contas_familia',(select coalesce(json_agg(to_jsonb(x)-'user_id'),'[]') from public.contas_familia x),'cadastros_familia',(select coalesce(json_agg(to_jsonb(x)-'conta'),'[]') from public.cadastros_familia x),'chegadas',(select coalesce(json_agg(to_jsonb(x)-'conta'),'[]') from public.chegadas x),'fotos_boas',(select count(*) from public.fotos_grandes),'meditacoes',(select coalesce(json_agg(x),'[]') from public.meditacoes x),'saidas',(select coalesce(json_agg(x),'[]') from public.saidas x),'visitantes',(select coalesce(json_agg(x),'[]') from public.visitantes x),'visitas',(select coalesce(json_agg(x),'[]') from public.visitas x),'top_periodos',(select coalesce(json_agg(x),'[]') from public.top_periodos x),'crachas',(select coalesce(json_agg(x),'[]') from public.crachas x),'trocas_sala',(select coalesce(json_agg(x),'[]') from public.trocas_sala x),'gabaritos',(select coalesce(json_agg(x),'[]') from public.gabaritos x),'correcoes',(select coalesce(json_agg(x),'[]') from public.correcoes x),'registros',(select coalesce(json_agg(x),'[]') from public.registros x),'cultos',(select coalesce(json_agg(x),'[]') from public.cultos x),'top_regras',(select coalesce(json_agg(x),'[]') from public.top_regras x),'top_fechados',(select coalesce(json_agg(x),'[]') from public.top_fechados x),'top_resultados',(select coalesce(json_agg(x),'[]') from public.top_resultados x),'avisos_falta',(select coalesce(json_agg(to_jsonb(x)-'conta'),'[]') from public.avisos_falta x),'presencas_equipe',(select coalesce(json_agg(x),'[]') from public.presencas_equipe x),'eventos',(select coalesce(json_agg(x),'[]') from public.eventos x),'desafios',(select coalesce(json_agg(x),'[]') from public.desafios x),'desafio_semana',(select coalesce(json_agg(x),'[]') from public.desafio_semana x),'desafio_crianca',(select coalesce(json_agg(x),'[]') from public.desafio_crianca x),'escalas',(select coalesce(json_agg(x),'[]') from public.escalas x),'registros_equipe',(select coalesce(json_agg(x),'[]') from public.registros_equipe x),'atividades',(select coalesce(json_agg(x),'[]') from public.atividades x),'participacoes',(select coalesce(json_agg(x),'[]') from public.participacoes x)); end $function$;
create or replace function app.exportar() returns json language sql stable security definer set search_path='' as $$ select (left(c.t,-1)||',"fotos":'||(select coalesce(json_agg(x),'[]')::text from public.fotos x)||'}')::json from (select app.copia()::text t) c $$;
create or replace function public.srv_copia() returns json language sql stable security definer set search_path='' as $$ select (left(c.t,-1)||',"logins":'||(select coalesce(json_agg(json_build_object('email',u.email,'equipe',(select e.id from public.equipe e where e.user_id=u.id),'responsavel',(select r.id from public.responsaveis r where r.user_id=u.id))),'[]')::text from auth.users u)||'}')::json from (select app.copia()::text t) c $$;

-- sai do sistema 21 dias depois do domingo, só se já estiver no Drive; arquivo trocado ou de meditação apagada sai no dia seguinte
create or replace function public.srv_apagaveis() returns json language sql stable security definer set search_path='' as $$ select coalesce(json_agg(z.a),'[]') from (
  select m.arquivo a from public.meditacoes m where m.arquivo is not null and m.copiada_em is not null and m.apagada_em is null and m.semana<app.hoje()-21
  union select o.name from storage.objects o where o.bucket_id='meditacoes' and o.created_at<now()-interval '1 day' and not exists(select 1 from public.meditacoes m where m.arquivo=o.name and m.apagada_em is null)) z $$;

-- quem pode chamar o quê
revoke all on all functions in schema app from public;
do $$ declare f record; begin
  for f in select p.oid::regprocedure s, p.proname n from pg_proc p where p.pronamespace='public'::regnamespace and (p.proname like 'k\_%' or p.proname like 'srv\_%') loop
    execute format('revoke all on function %s from public, anon, authenticated', f.s);
    if f.n like 'k\_%' then execute format('grant execute on function %s to authenticated', f.s); else execute format('grant execute on function %s to service_role', f.s); end if;
  end loop; end $$;
