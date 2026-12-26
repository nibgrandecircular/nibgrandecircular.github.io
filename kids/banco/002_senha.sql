-- "Esqueci minha senha": gera um link de 1 hora, que a função de servidor manda por e-mail.
-- Administrador fica de fora: a senha dele só troca com o link que outro administrador manda.
create table app.pedidos(id bigint generated always as identity primary key, equipe_id uuid not null references public.equipe(id) on delete cascade, em timestamptz not null default now());
create index on app.pedidos(equipe_id, em desc);
create index on app.pedidos(em);
alter table app.pedidos enable row level security;

create function public.srv_esqueci(e text) returns json language plpgsql security definer set search_path='' as $$
declare p public.equipe; t text := replace(gen_random_uuid()::text||gen_random_uuid()::text,'-',''); begin
  perform pg_advisory_xact_lock(7301);
  delete from app.pedidos where em < now() - interval '2 days';
  select q.* into p from public.equipe q join auth.users u on u.id=q.user_id where lower(u.email)=lower(trim(e)) and q.situacao='aprovado' and q.papel<>'admin';
  if p.id is null then return null; end if;
  if exists(select 1 from app.pedidos where equipe_id=p.id and em > now() - interval '5 minutes')
    or (select count(*) from app.pedidos where equipe_id=p.id and em > now() - interval '1 day') >= 5
    or (select count(*) from app.pedidos where em > now() - interval '1 day') >= 100 then return null; end if;
  insert into app.pedidos(equipe_id) values(p.id);
  delete from app.convites where equipe_id=p.id and usado_em is null;
  insert into app.convites values(sha256(t::bytea),p.id,now()+interval '1 hour');
  return json_build_object('nome',p.nome,'t',t); end $$;

-- quem já tem login vê o próprio e-mail preenchido ao trocar a senha
create or replace function public.srv_convite(t text) returns json language sql stable security definer set search_path='' as
$$ select json_build_object('nome',e.nome,'user',e.user_id,'email',u.email) from app.convites c join public.equipe e on e.id=c.equipe_id left join auth.users u on u.id=e.user_id where c.hash=sha256(t::bytea) and c.usado_em is null and c.expira_em>now() and e.situacao='aprovado' $$;

revoke all on function public.srv_esqueci(text) from public, anon, authenticated;
grant execute on function public.srv_esqueci(text) to service_role;
