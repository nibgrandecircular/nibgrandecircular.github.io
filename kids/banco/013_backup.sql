create function app.exportar() returns json language plpgsql stable security definer set search_path='' as $$
begin
  return json_build_object('gerado_em',now(),'versao',1,'salas',(select json_agg(x) from public.salas x),'equipe',(select coalesce(json_agg(to_jsonb(x)-'user_id'),'[]') from public.equipe x),'criancas',(select coalesce(json_agg(x),'[]') from public.criancas x),
   'responsaveis',(select coalesce(json_agg(to_jsonb(x)-'user_id'),'[]') from public.responsaveis x),'vinculos',(select coalesce(json_agg(x),'[]') from public.vinculos x),'termos',(select coalesce(json_agg(x),'[]') from public.termos x),'fotos',(select coalesce(json_agg(x),'[]') from public.fotos x),'historico',(select coalesce(json_agg(x),'[]') from public.historico x),'ajustes',(select json_agg(x) from app.ajustes x),'sem_programacao',(select coalesce(json_agg(x),'[]') from public.sem_programacao x),'chamadas',(select coalesce(json_agg(x),'[]') from public.chamadas x),'presencas',(select coalesce(json_agg(x),'[]') from public.presencas x),'acompanhamentos',(select coalesce(json_agg(x),'[]') from public.acompanhamentos x),'reunioes',(select coalesce(json_agg(x),'[]') from public.reunioes x),'contas_familia',(select coalesce(json_agg(to_jsonb(x)-'user_id'),'[]') from public.contas_familia x),'cadastros_familia',(select coalesce(json_agg(to_jsonb(x)-'conta'),'[]') from public.cadastros_familia x),'chegadas',(select coalesce(json_agg(to_jsonb(x)-'conta'),'[]') from public.chegadas x),'fotos_boas',(select count(*) from public.fotos_grandes),'meditacoes',(select coalesce(json_agg(x),'[]') from public.meditacoes x),'saidas',(select coalesce(json_agg(x),'[]') from public.saidas x),'avisos_falta',(select coalesce(json_agg(to_jsonb(x)-'conta'),'[]') from public.avisos_falta x),'presencas_equipe',(select coalesce(json_agg(x),'[]') from public.presencas_equipe x)); end $$;
create or replace function public.k_exportar() returns json language plpgsql stable security definer set search_path='' as $$ begin perform app.exige('admin'); return app.exportar(); end $$;

-- Backup diário no Google Drive da Secretaria Infantil (26/12/2026). Um script da própria conta do Google chama a função "backup" todo dia.
-- A chave do script nunca é guardada aqui: só a marca (sha256) dela. Os dados saem cifrados com a senha BACKUP_SENHA; as meditações saem abertas.
create table app.backup(so boolean primary key default true check (so), marca text check (marca ~ '^[0-9a-f]{64}$'), ultimo timestamptz, tamanho int, criancas int);
insert into app.backup(so) values(true); alter table app.backup enable row level security;
alter table public.meditacoes add column copiada_em timestamptz, add column apagada_em timestamptz;
create function app.troca_arquivo() returns trigger language plpgsql set search_path='' as $$ begin if new.arquivo is distinct from old.arquivo then new.copiada_em := null; new.apagada_em := null; end if; return new; end $$;
create trigger troca_arquivo before update of arquivo on public.meditacoes for each row execute function app.troca_arquivo();

create function public.srv_backup_chave(m text) returns boolean language sql stable security definer set search_path='' as $$ select exists(select 1 from app.backup b where b.marca=m) $$;
create function public.srv_copia() returns json language sql stable security definer set search_path='' as $$
  select (app.exportar()::jsonb - 'fotos' || jsonb_build_object('logins',(select coalesce(jsonb_agg(jsonb_build_object('email',u.email,'equipe',(select e.id from public.equipe e where e.user_id=u.id),'responsavel',(select r.id from public.responsaveis r where r.user_id=u.id))),'[]') from auth.users u)))::json $$;
create function public.srv_fotos(depois timestamptz, dono uuid) returns json language sql stable security definer set search_path='' as $$
  select json_build_object('ids',(select coalesce(json_agg(f.dono),'[]') from public.fotos f),'fotos',(select coalesce(json_agg(x),'[]') from (select f.dono,f.tipo,greatest(f.em,g.em) em,f.imagem pequena,g.imagem grande from public.fotos f left join public.fotos_grandes g on g.dono=f.dono
    where (greatest(f.em,g.em),f.dono)>($1,$2) order by greatest(f.em,g.em),f.dono limit 6) x)) $$;
create function public.srv_meditacoes_novas() returns json language sql stable security definer set search_path='' as $$
  select coalesce(json_agg(json_build_object('id',m.id,'semana',m.semana,'sala',s.nome,'arquivo',m.arquivo) order by m.semana),'[]') from (select * from public.meditacoes where arquivo is not null and copiada_em is null and apagada_em is null order by semana limit 12) m join public.salas s on s.id=m.sala_id $$;
create function public.srv_copiei(ids uuid[]) returns void language sql security definer set search_path='' as $$ update public.meditacoes set copiada_em=now() where id=any(ids) $$;
create function public.srv_apagaveis() returns json language sql stable security definer set search_path='' as $$ select coalesce(json_agg(m.arquivo),'[]') from public.meditacoes m where m.arquivo is not null and m.copiada_em is not null and m.apagada_em is null and m.semana<app.hoje()-60 $$;
create function public.srv_apaguei(arquivos text[]) returns void language sql security definer set search_path='' as $$ update public.meditacoes set apagada_em=now() where arquivo=any(arquivos) $$;
create function public.srv_backup_fim(t int) returns void language sql security definer set search_path='' as $$ update app.backup set ultimo=now(),tamanho=t,criancas=(select count(*) from public.criancas) $$;
create function public.k_backup() returns json language plpgsql stable security definer set search_path='' as $$ begin perform app.exige('admin'); return (select json_build_object('ligado',b.marca is not null,'ultimo',b.ultimo,'tamanho',b.tamanho,'criancas',b.criancas,'atrasado',b.marca is not null and coalesce(b.ultimo,'2000-01-01')<now()-interval '50 hours') from app.backup b); end $$;

-- quem pode chamar o quê
revoke all on all functions in schema app from public;
do $$ declare f record; begin
  for f in select p.oid::regprocedure s, p.proname n from pg_proc p where p.pronamespace='public'::regnamespace and (p.proname like 'k\_%' or p.proname like 'srv\_%') loop
    execute format('revoke all on function %s from public, anon, authenticated', f.s);
    if f.n like 'k\_%' then execute format('grant execute on function %s to authenticated', f.s); else execute format('grant execute on function %s to service_role', f.s); end if;
  end loop; end $$;
