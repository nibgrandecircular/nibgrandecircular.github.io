-- Criança que não faz mais parte (26/12/2026): quando saiu, por quê, última presença e quem eram os responsáveis. Se voltar, a saída continua guardada.
create table public.saidas(id uuid primary key default gen_random_uuid(), crianca_id uuid not null references public.criancas(id) on delete cascade, saiu_em date not null, motivo text not null default '' check (motivo in ('','igreja','cidade','idade','parou','outro')),
  obs text not null default '' check (length(obs)<=500), por uuid references public.equipe(id) on delete set null, em timestamptz not null default now(), voltou_em date);
create unique index saida_aberta on public.saidas(crianca_id) where voltou_em is null;
alter table public.saidas enable row level security; revoke all on public.saidas from anon, authenticated;
insert into public.saidas(crianca_id,saiu_em) select c.id,coalesce((select (max(h.em) at time zone 'America/Manaus')::date from public.historico h where h.alvo=c.id and h.acao='arquivou'),app.hoje()) from public.criancas c where not c.ativa;

create function public.k_saida(c uuid, dia date, motivo text, obs text default '') returns void language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.exige('admin','secretaria'); k public.criancas; begin
  select * into k from public.criancas x where x.id=c for update; if k.id is null then raise exception 'Cadastro não encontrado.'; end if;
  if $2 is null or $2>app.hoje() or $2<k.nascimento then raise exception 'Confira a data em que saiu.'; end if;
  if coalesce($3,'')='' then raise exception 'Escolha o motivo.'; end if;
  if k.ativa then
    update public.criancas x set ativa=false where x.id=c; insert into public.saidas(crianca_id,saiu_em,motivo,obs,por) values(c,$2,$3,trim(coalesce($4,'')),e.id); insert into public.historico(alvo,tipo,autor_id,acao) values(c,'crianca',e.id,'arquivou');
  else
    update public.saidas s set saiu_em=$2,motivo=$3,obs=trim(coalesce($4,'')),por=e.id,em=now() where s.crianca_id=c and s.voltou_em is null;
    if not found then insert into public.saidas(crianca_id,saiu_em,motivo,obs,por) values(c,$2,$3,trim(coalesce($4,'')),e.id); end if; end if;
  perform app.anota(c,'crianca',e.id,'Não faz mais parte',null,to_char($2,'DD/MM/YYYY')||', '||case $3 when 'igreja' then 'mudou de igreja' when 'cidade' then 'mudou de bairro ou cidade' when 'idade' then 'passou da idade' when 'parou' then 'a família parou de vir' else 'outro motivo' end); end $$;
create or replace function public.k_ativar_crianca(c uuid, sim boolean) returns void language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.exige('admin','secretaria'); begin
  update public.criancas set ativa=sim where id=c and ativa is distinct from sim;
  if found then insert into public.historico(alvo,tipo,autor_id,acao) values(c,'crianca',e.id,case when sim then 'reativou' else 'arquivou' end);
    if sim then update public.saidas s set voltou_em=app.hoje() where s.crianca_id=c and s.voltou_em is null; else insert into public.saidas(crianca_id,saiu_em,por) values(c,app.hoje(),e.id); end if; end if; end $$;
create function public.k_saidas() returns json language plpgsql stable security definer set search_path='' as $$ begin perform app.exige('admin','secretaria');
  return (select coalesce(json_agg(json_build_object('id',c.id,'nome',c.nome,'nascimento',c.nascimento,'turno',c.turno,'sala',app.sala_idade(c.nascimento,s.saiu_em),'professor',(select nome from public.equipe where id=c.professor_id),'entrou',(c.criado_em at time zone 'America/Manaus')::date,
      'saiu_em',s.saiu_em,'motivo',coalesce(s.motivo,''),'obs',coalesce(s.obs,''),'por',(select nome from public.equipe where id=s.por),'ultima',(select max(d.dia) from app.dias d where d.crianca_id=c.id and d.veio),
      'familia',(select coalesce(json_agg(json_build_object('nome',r.nome,'whatsapp',r.whatsapp,'parentesco',v.parentesco,'descricao',v.descricao) order by v.parentesco),'[]'::json) from public.vinculos v join public.responsaveis r on r.id=v.responsavel_id where v.crianca_id=c.id and v.parentesco<>'autorizado')) order by s.saiu_em desc nulls last,lower(c.nome)),'[]'::json)
    from public.criancas c left join public.saidas s on s.crianca_id=c.id and s.voltou_em is null where not c.ativa); end $$;

create or replace function public.k_exportar() returns json language plpgsql stable security definer set search_path='' as $$
begin perform app.exige('admin');
  return json_build_object('gerado_em',now(),'versao',1,'salas',(select json_agg(x) from public.salas x),'equipe',(select coalesce(json_agg(to_jsonb(x)-'user_id'),'[]') from public.equipe x),'criancas',(select coalesce(json_agg(x),'[]') from public.criancas x),
   'responsaveis',(select coalesce(json_agg(to_jsonb(x)-'user_id'),'[]') from public.responsaveis x),'vinculos',(select coalesce(json_agg(x),'[]') from public.vinculos x),'termos',(select coalesce(json_agg(x),'[]') from public.termos x),'fotos',(select coalesce(json_agg(x),'[]') from public.fotos x),'historico',(select coalesce(json_agg(x),'[]') from public.historico x),'ajustes',(select json_agg(x) from app.ajustes x),'sem_programacao',(select coalesce(json_agg(x),'[]') from public.sem_programacao x),'chamadas',(select coalesce(json_agg(x),'[]') from public.chamadas x),'presencas',(select coalesce(json_agg(x),'[]') from public.presencas x),'acompanhamentos',(select coalesce(json_agg(x),'[]') from public.acompanhamentos x),'reunioes',(select coalesce(json_agg(x),'[]') from public.reunioes x),'contas_familia',(select coalesce(json_agg(to_jsonb(x)-'user_id'),'[]') from public.contas_familia x),'cadastros_familia',(select coalesce(json_agg(to_jsonb(x)-'conta'),'[]') from public.cadastros_familia x),'chegadas',(select coalesce(json_agg(to_jsonb(x)-'conta'),'[]') from public.chegadas x),'fotos_boas',(select count(*) from public.fotos_grandes),'meditacoes',(select coalesce(json_agg(x),'[]') from public.meditacoes x),'saidas',(select coalesce(json_agg(x),'[]') from public.saidas x),'avisos_falta',(select coalesce(json_agg(to_jsonb(x)-'conta'),'[]') from public.avisos_falta x),'presencas_equipe',(select coalesce(json_agg(x),'[]') from public.presencas_equipe x)); end $$;

-- quem pode chamar o quê
revoke all on all functions in schema app from public;
do $$ declare f record; begin
  for f in select p.oid::regprocedure s, p.proname n from pg_proc p where p.pronamespace='public'::regnamespace and (p.proname like 'k\_%' or p.proname like 'srv\_%') loop
    execute format('revoke all on function %s from public, anon, authenticated', f.s);
    if f.n like 'k\_%' then execute format('grant execute on function %s to authenticated', f.s); else execute format('grant execute on function %s to service_role', f.s); end if;
  end loop; end $$;
