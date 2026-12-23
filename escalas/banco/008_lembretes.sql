-- Lembretes também 7 e 3 dias antes, ao meio-dia. Só troca a função que decide o que enviar.
create or replace function public.srv_avisos(s text, agora timestamp default null) returns jsonb language plpgsql volatile security definer set search_path='' as $$
declare n timestamp := coalesce(agora, now() at time zone 'America/Manaus'); h date; t time; r jsonb;
begin
  if s is null or s is distinct from (select valor from app.config where chave='segredo') then raise exception 'sem_acesso' using errcode='28000'; end if;
  perform pg_advisory_xact_lock(778201); h := n::date; t := n::time;
  create temp table if not exists envio(pessoa uuid, titulo text, corpo text, marca text) on commit drop; truncate pg_temp.envio;
  -- de madrugada (22h às 7h) só saem os lembretes do próprio dia
  if t between '07:00' and '21:59:59' then
    with fora as (delete from app.avisos a using public.escalas e where e.id=a.escala_id and a.tipo='nova' and coalesce(e.data_fim,e.data) >= h
        and ((e.excluida_em is not null and e.excluida_em < now()-interval '3 minutes') or (e.excluida_em is null and e.status='publicada' and not exists(select 1 from app.servem v where v.escala_id=e.id and v.pessoa_id=a.pessoa_id)))
        returning a.pessoa_id, e.id, e.excluida_em)
      insert into pg_temp.envio select f.pessoa_id, case when f.excluida_em is not null then 'Cancelado: ' else 'Você saiu: ' end||e.titulo, app.quando(e), 'x'||e.id from fora f join public.escalas e on e.id=f.id;
    with atual as (select v.pessoa_id, v.funcoes, e.id, app.ref(e) ref, a.ref velho from public.escalas e join app.servem v on v.escala_id=e.id left join app.avisos a on a.escala_id=e.id and a.pessoa_id=v.pessoa_id and a.tipo='nova'
        where e.status='publicada' and e.excluida_em is null and (e.data > h or (e.data = h and coalesce(e.hora,'23:59') > t)) and a.ref is distinct from app.ref(e) and exists(select 1 from app.aparelhos z where z.pessoa_id=v.pessoa_id)),
      grava as (insert into app.avisos(escala_id,pessoa_id,tipo,ref) select id,pessoa_id,'nova',ref from atual on conflict (escala_id,pessoa_id,tipo) do update set ref=excluded.ref, em=now())
      insert into pg_temp.envio select x.pessoa_id, case when x.velho is not null then 'Mudou: ' when e.tipo='reuniao' then 'Reunião: ' else 'Nova escala: ' end||e.titulo,
        app.quando(e)||case when e.chegada is not null then '. Chegar às '||app.hora(e.chegada) else '' end||coalesce('. '||x.funcoes,'')||'. Toque para confirmar que viu.', 'n'||e.id from atual x join public.escalas e on e.id=x.id;
  end if;
  with cand as (select e.id, v.pessoa_id, v.funcoes, k.tipo from public.escalas e join app.servem v on v.escala_id=e.id cross join (values('7dias'),('3dias'),('vespera'),('dia')) k(tipo)
      where e.status='publicada' and e.excluida_em is null and exists(select 1 from app.aparelhos z where z.pessoa_id=v.pessoa_id)
        and not exists(select 1 from app.avisos a where a.escala_id=e.id and a.pessoa_id=v.pessoa_id and a.tipo='nova' and a.em > now()-case when k.tipo in ('7dias','3dias') then interval '24 hours' else interval '2 hours' end)
        and case k.tipo when '7dias' then e.data = h+7 and t between '12:00' and '21:59:59' when '3dias' then e.data = h+3 and t between '12:00' and '21:59:59'
          when 'vespera' then e.data = h+1 and t between '18:00' and '21:59:59'
          else e.data = h and case when e.tipo='semanal' then t between '08:00' and '12:00'
            else n >= e.data + coalesce(e.chegada,e.hora) - case when coalesce(e.chegada,e.hora) >= '10:00' then interval '3 hours' else interval '1 hour' end and n < e.data + e.hora end end),
    grava as (insert into app.avisos as w(escala_id,pessoa_id,tipo,ref) select c.id,c.pessoa_id,c.tipo,e.data::text from cand c join public.escalas e on e.id=c.id
      on conflict (escala_id,pessoa_id,tipo) do update set ref=excluded.ref, em=now() where w.ref <> excluded.ref returning escala_id,pessoa_id,tipo)
    insert into pg_temp.envio select g.pessoa_id, case g.tipo when '7dias' then 'Faltam 7 dias: ' when '3dias' then 'Faltam 3 dias: ' when 'vespera' then 'Amanhã: ' else 'Hoje: ' end||e.titulo,
      case when e.tipo='semanal' then app.quando(e) else case when g.tipo in ('7dias','3dias') then app.quando(e) else app.hora(e.hora) end||case when e.chegada is not null then '. Chegar às '||app.hora(e.chegada) else '' end end||coalesce('. '||c.funcoes,''), g.tipo||e.id
      from grava g join cand c on c.id=g.escala_id and c.pessoa_id=g.pessoa_id and c.tipo=g.tipo join public.escalas e on e.id=g.escala_id;
  with tst as (update app.aparelhos set testar=false where testar returning *), tudo as (
      select z.id,z.endpoint,z.p256dh,z.auth,x.titulo,x.corpo,x.marca from pg_temp.envio x join app.aparelhos z on z.pessoa_id=x.pessoa
      union all select id,endpoint,p256dh,auth,'Escalas NIBGC','Funcionou! Os avisos das suas escalas chegam aqui.','teste' from tst)
    select jsonb_build_object('pub',(select valor from app.config where chave='vapid_pub'),'priv',(select valor from app.config where chave='vapid_priv'),'envios',coalesce(jsonb_agg(to_jsonb(tudo)),'[]')) into r from tudo;
  delete from app.avisos where em < now()-interval '400 days'; drop table pg_temp.envio;
  return r; end $$;
revoke all on function public.srv_avisos(text,timestamp) from public, anon, authenticated;
grant execute on function public.srv_avisos(text,timestamp) to service_role;
