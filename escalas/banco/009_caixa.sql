-- Área de notificações dentro do app: todos recebem ali, com ou sem avisos ligados no celular.
create table app.caixa(id bigint generated always as identity primary key, pessoa_id uuid not null references public.pessoas(id) on delete cascade,
  escala_id uuid references public.escalas(id) on delete cascade, titulo text not null, corpo text not null, lida boolean not null default false, em timestamptz not null default now());
create index on app.caixa(pessoa_id, em desc); create index on app.caixa(escala_id);
alter table app.caixa enable row level security; revoke all on app.caixa from public, anon, authenticated;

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
        where e.status='publicada' and e.excluida_em is null and (e.data > h or (e.data = h and coalesce(e.hora,'23:59') > t)) and a.ref is distinct from app.ref(e)),
      grava as (insert into app.avisos(escala_id,pessoa_id,tipo,ref) select id,pessoa_id,'nova',ref from atual on conflict (escala_id,pessoa_id,tipo) do update set ref=excluded.ref, em=now())
      insert into pg_temp.envio select x.pessoa_id, case when x.velho is not null then 'Mudou: ' when e.tipo='reuniao' then 'Reunião: ' else 'Nova escala: ' end||e.titulo,
        app.quando(e)||case when e.chegada is not null then '. Chegar às '||app.hora(e.chegada) else '' end||coalesce('. '||x.funcoes,'')||'. Toque para confirmar que viu.', 'n'||e.id from atual x join public.escalas e on e.id=x.id;
  end if;
  with cand as (select e.id, v.pessoa_id, v.funcoes, k.tipo from public.escalas e join app.servem v on v.escala_id=e.id cross join (values('7dias'),('3dias'),('vespera'),('dia')) k(tipo)
      where e.status='publicada' and e.excluida_em is null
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
  insert into app.caixa(pessoa_id,escala_id,titulo,corpo) select x.pessoa, right(x.marca,36)::uuid, x.titulo, x.corpo from pg_temp.envio x;
  delete from app.caixa where em < now()-interval '120 days';
  with tst as (update app.aparelhos set testar=false where testar returning *), tudo as (
      select z.id,z.endpoint,z.p256dh,z.auth,x.titulo,x.corpo,x.marca from pg_temp.envio x join app.aparelhos z on z.pessoa_id=x.pessoa
      union all select id,endpoint,p256dh,auth,'Escalas NIBGC','Funcionou! Os avisos das suas escalas chegam aqui.','teste' from tst)
    select jsonb_build_object('pub',(select valor from app.config where chave='vapid_pub'),'priv',(select valor from app.config where chave='vapid_priv'),'envios',coalesce(jsonb_agg(to_jsonb(tudo)),'[]')) into r from tudo;
  delete from app.avisos where em < now()-interval '400 days'; drop table pg_temp.envio;
  return r; end $$;

create or replace function public.estado(t text default null, m uuid default null) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare eu uuid := app.quem(t); mm uuid; lid boolean; reg boolean; mem boolean; r jsonb;
begin
  if eu is null then raise exception 'sem_acesso' using errcode = '28000'; end if;
  select x.ministerio_id into mm from public.membros x join public.ministerios i on i.id = x.ministerio_id
    where x.pessoa_id = eu and x.ativo and (m is null or x.ministerio_id = m) order by i.criado_em limit 1;
  if mm is null then raise exception 'sem_acesso' using errcode = '28000'; end if;
  lid := app.pode(mm,'escala'); reg := app.pode(mm,'registrar'); mem := app.pode(mm,'membros');
  select jsonb_build_object(
    'hoje', app.hoje(), 'vapid', (select valor from app.config where chave='vapid_pub'), 'com_login', auth.uid() is not null,
    'eu', (select jsonb_build_object('id',p.id,'nome',p.nome,'termo',p.termo_em is not null,'exclusao',p.exclusao_pedida_em is not null,'nao_lidas',(select count(*) from app.caixa c where c.pessoa_id=eu and not c.lida)) from public.pessoas p where p.id = eu),
    'pode', jsonb_build_object('escala',lid,'registrar',reg,'membros',mem,'permissoes',app.pode(mm,'permissoes')),
    'ministerio', (select jsonb_build_object('id',i.id,'nome',i.nome) from public.ministerios i where i.id = mm),
    'ministerios', (select jsonb_agg(jsonb_build_object('id',i.id,'nome',i.nome) order by i.criado_em) from public.ministerios i join public.membros x on x.ministerio_id=i.id where x.pessoa_id = eu and x.ativo),
    'funcoes', coalesce((select jsonb_agg(jsonb_build_object('id',f.id,'nome',f.nome,'ativo',f.ativo) order by f.ordem, f.nome) from public.funcoes f where f.ministerio_id = mm),'[]'),
    'equipes', case when lid or reg or mem then coalesce((select jsonb_agg(jsonb_build_object('id',q.id,'nome',q.nome,'pessoas',coalesce((select jsonb_agg(jsonb_build_object('id',z.pessoa_id,'funcao',z.funcao_id) order by zf.ordem nulls last, zp.nome) from public.equipe_membros z join public.pessoas zp on zp.id=z.pessoa_id left join public.funcoes zf on zf.id=z.funcao_id where z.equipe_id=q.id),'[]')) order by q.ordem,q.nome) from public.equipes q where q.ministerio_id=mm),'[]') else '[]'::jsonb end,
    'pessoas', coalesce((select jsonb_agg(jsonb_build_object('id',p.id,'nome',p.nome,'dia',p.aniv_dia,'mes',p.aniv_mes,'ativo',x.ativo)
        || case when lid or mem then jsonb_build_object('whatsapp',p.whatsapp,'perfil',x.perfil,'login',p.user_id is not null,'avisos',exists(select 1 from app.aparelhos z where z.pessoa_id=p.id),'exclusao',p.exclusao_pedida_em is not null,
             'perms',jsonb_build_object('escala',x.p_escala,'registrar',x.p_registrar,'membros',x.p_membros,'permissoes',x.p_permissoes),
             'funcoes',coalesce((select jsonb_agg(mf.funcao_id) from public.membro_funcoes mf join public.funcoes f on f.id=mf.funcao_id where mf.pessoa_id=p.id and f.ministerio_id=mm),'[]')) else '{}' end
        order by p.nome) from public.pessoas p join public.membros x on x.pessoa_id = p.id where x.ministerio_id = mm),'[]'),
    'escalas', coalesce((select jsonb_agg(jsonb_build_object('id',e.id,'titulo',e.titulo,'tipo',e.tipo,'data',e.data,'data_fim',e.data_fim,'hora',to_char(e.hora,'HH24:MI'),'chegada',to_char(e.chegada,'HH24:MI'),
          'obs',e.obs,'status',e.status,'versao',e.versao,'itens',coalesce((select jsonb_agg(jsonb_build_object('id',i.id,'funcao',i.funcao_id,'pessoa',i.pessoa_id,'substituto',i.substituto_id,'funcao_real',i.funcao_real_id)
              || case when lid or reg or i.pessoa_id=eu then jsonb_build_object('situacao',i.situacao,'justificada',i.justificada,'avisou',i.avisou) else '{}' end
              || case when lid or reg then jsonb_build_object('nota',i.nota) else '{}' end order by i.ordem) from public.escala_itens i where i.escala_id=e.id),'[]'),
          'vistos',coalesce((select jsonb_object_agg(w.pessoa_id,to_char(w.em at time zone 'America/Manaus','DD/MM HH24:MI')) from public.vistos w where w.escala_id=e.id and (lid or reg or w.pessoa_id=eu)),'{}')) order by e.data, e.hora nulls first, e.titulo)
        from public.escalas e where e.ministerio_id = mm and e.excluida_em is null and (lid or e.status='publicada') and e.data between app.hoje()-400 and app.hoje()+370),'[]'),
    'indisponibilidades', coalesce((select jsonb_agg(jsonb_build_object('id',d.id,'pessoa',d.pessoa_id,'inicio',d.inicio,'fim',d.fim,'periodo',d.periodo,'toda_semana',d.toda_semana,'motivo',d.motivo) order by d.inicio)
        from public.indisponibilidades d where d.fim >= app.hoje()-60 and (d.pessoa_id = eu or (lid and exists(select 1 from public.membros x where x.pessoa_id=d.pessoa_id and x.ministerio_id=mm)))),'[]')
  ) into r;
  return r;
end $$;

create or replace function public.ligar_avisos(t text, ender text, chave text, segredo text) returns void language plpgsql volatile security definer set search_path='' as $$
declare eu uuid := app.quem(t); begin if eu is null then raise exception 'sem_acesso' using errcode='28000'; end if;
  insert into app.aparelhos(pessoa_id,endpoint,p256dh,auth) values (eu,ender,chave,segredo) on conflict (endpoint) do update set pessoa_id=eu, p256dh=excluded.p256dh, auth=excluded.auth;
  delete from app.aparelhos where pessoa_id=eu and id not in (select id from app.aparelhos where pessoa_id=eu order by criado_em desc limit 5); end $$;

create function public.notificacoes(t text default null) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare eu uuid := app.quem(t); begin if eu is null then raise exception 'sem_acesso' using errcode='28000'; end if;
  return coalesce((select jsonb_agg(to_jsonb(x)) from (select c.id, c.escala_id escala, c.titulo, c.corpo, c.lida, (c.em at time zone 'America/Manaus')::date dia, to_char(c.em at time zone 'America/Manaus','HH24:MI') hora
    from app.caixa c where c.pessoa_id=eu order by c.em desc, c.id desc limit 60) x),'[]'); end $$;
create function public.ler_notificacoes(t text, ate bigint) returns void language plpgsql volatile security definer set search_path='' as $$
declare eu uuid := app.quem(t); begin if eu is null then raise exception 'sem_acesso' using errcode='28000'; end if;
  update app.caixa set lida=true where pessoa_id=eu and not lida and id <= ate; end $$;
revoke all on function public.notificacoes(text), public.ler_notificacoes(text,bigint) from public;
grant execute on function public.notificacoes(text), public.ler_notificacoes(text,bigint) to anon, authenticated;
notify pgrst, 'reload schema';
