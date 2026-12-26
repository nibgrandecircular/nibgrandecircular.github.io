-- Dia do cadastro na igreja, parentes com várias crianças, professor que também é responsável e foto em boa resolução (26/12/2026).
-- Quem está na frente da secretaria recebe o acesso na hora, por um QR só dele, já ligado às crianças. O QR vale uma vez, por 7 dias.
create or replace function app.fone11(t text) returns text language sql immutable set search_path='' as
$$ select left(x,2)||right(x,8) from (select case when length(app.fone(t))>11 and app.fone(t) like '55%' then substr(app.fone(t),3) else app.fone(t) end x) z where length(x)>=10 $$;
alter table app.convites add column responsavel_id uuid references public.responsaveis(id) on delete cascade;
alter table app.convites drop constraint convite_de_alguem, add constraint convite_de_alguem check (num_nonnulls(equipe_id,conta,responsavel_id)=1);

-- liga um contato da ficha a um login; se a pessoa já tinha outro contato ligado, junta os dois
create function app.liga_responsavel(u uuid, r uuid) returns void language plpgsql security definer set search_path='' as $$
declare a public.responsaveis; b public.responsaveis; c uuid; begin
  select * into b from public.responsaveis x where x.id=r for update; if b.id is null then raise exception 'Contato não encontrado.'; end if;
  if b.user_id=u then return; end if; if b.user_id is not null then raise exception 'Este contato já tem outro acesso.'; end if;
  select * into a from public.responsaveis x where x.user_id=u;
  for c in select v.crianca_id from public.vinculos v where v.responsavel_id=r and v.parentesco<>'autorizado' loop perform app.anota(c,'crianca',null,'Acesso da família',null,b.nome); end loop;
  if a.id is null then update public.responsaveis x set user_id=u where x.id=r;
  else
    insert into public.vinculos(crianca_id,responsavel_id,parentesco,descricao,pode_buscar) select v.crianca_id,a.id,v.parentesco,v.descricao,v.pode_buscar from public.vinculos v where v.responsavel_id=r on conflict on constraint vinculos_pkey do nothing;
    delete from public.responsaveis x where x.id=r; end if; end $$;

create or replace function public.srv_convite(t text) returns json language sql stable security definer set search_path='' as $$
  select json_build_object('nome',coalesce(e.nome,f.nome,r.nome),'user',coalesce(e.user_id,c.conta),'email',u.email,'familia',c.responsavel_id is not null,
      'filhos',case when c.responsavel_id is not null then (select json_agg(split_part(k.nome,' ',1) order by k.nascimento) from public.vinculos v join public.criancas k on k.id=v.crianca_id where v.responsavel_id=r.id and v.parentesco<>'autorizado' and k.ativa) end)
  from app.convites c left join public.equipe e on e.id=c.equipe_id left join public.contas_familia f on f.user_id=c.conta left join public.responsaveis r on r.id=c.responsavel_id left join auth.users u on u.id=coalesce(e.user_id,c.conta)
  where c.hash=sha256(t::bytea) and c.usado_em is null and c.expira_em>now() and (c.conta is not null or e.situacao='aprovado' or (r.id is not null and r.user_id is null)) $$;
create or replace function public.srv_usar_convite(t text, u uuid) returns boolean language plpgsql security definer set search_path='' as $$
declare p app.convites; r public.responsaveis; begin
  update app.convites set usado_em=now() where hash=sha256(t::bytea) and usado_em is null and expira_em>now() returning * into p;
  if p.hash is null then return false; end if; if p.conta is not null then return p.conta=u; end if;
  if p.responsavel_id is not null then
    select * into r from public.responsaveis x where x.id=p.responsavel_id; if r.whatsapp is null then raise exception 'Falta o WhatsApp do contato.'; end if;
    insert into public.contas_familia values(u,r.nome,r.whatsapp) on conflict on constraint contas_familia_pkey do nothing; perform app.liga_responsavel(u,r.id); return true; end if;
  update public.equipe set user_id=u where id=p.equipe_id; return true; end $$;
-- a pessoa já tinha login e abriu o convite de família
create function public.k_aceitar_convite(t text) returns void language plpgsql security definer set search_path='' as $$ begin
  if auth.uid() is null then raise exception 'Entre de novo para continuar.' using errcode='28000'; end if;
  if not exists(select 1 from app.convites c where c.hash=sha256(t::bytea) and c.responsavel_id is not null) or not public.srv_usar_convite(t,auth.uid()) then raise exception 'Este convite não vale mais. Peça outro.'; end if; end $$;

-- a secretaria dá o acesso na hora
create function public.k_dar_acesso(responsavel uuid) returns json language plpgsql security definer set search_path='' as $$
declare r public.responsaveis; q public.equipe; t text := replace(gen_random_uuid()::text||gen_random_uuid()::text,'-',''); begin perform app.exige('admin','secretaria');
  select * into r from public.responsaveis x where x.id=$1; if r.id is null then raise exception 'Contato não encontrado.'; end if;
  if r.user_id is not null then raise exception 'Esta pessoa já tem acesso.'; end if;
  if r.whatsapp is null then raise exception 'Coloque o WhatsApp deste contato e salve antes.'; end if;
  if not exists(select 1 from public.vinculos v where v.responsavel_id=r.id and v.parentesco<>'autorizado') then raise exception 'Esta pessoa só pode buscar. Para ter acesso, cadastre como responsável.'; end if;
  select * into q from public.equipe x where x.situacao='aprovado' and x.user_id is not null and app.fone11(x.whatsapp)=app.fone11(r.whatsapp) and split_part(app.liso(x.nome),' ',1)=split_part(app.liso(r.nome),' ',1) limit 1;
  if q.id is not null then insert into public.contas_familia values(q.user_id,q.nome,r.whatsapp) on conflict on constraint contas_familia_pkey do nothing; perform app.liga_responsavel(q.user_id,r.id); return json_build_object('equipe',q.nome); end if;
  delete from app.convites c where c.responsavel_id=r.id and c.usado_em is null; insert into app.convites(hash,responsavel_id,expira_em) values(sha256(t::bytea),r.id,now()+interval '7 days');
  return json_build_object('t',t); end $$;

-- professor, secretaria e administrador: o sistema acha os filhos pelo WhatsApp que o administrador cadastrou na equipe
create function app.meus_contatos() returns setof public.responsaveis language sql stable security definer set search_path='' as $$
  select r.* from public.equipe e join public.responsaveis r on r.user_id is null and app.fone11(r.whatsapp)=app.fone11(e.whatsapp) and split_part(app.liso(r.nome),' ',1)=split_part(app.liso(e.nome),' ',1)
  where e.user_id=auth.uid() and e.situacao='aprovado' and exists(select 1 from public.vinculos v join public.criancas k on k.id=v.crianca_id where v.responsavel_id=r.id and v.parentesco<>'autorizado' and k.ativa) $$;
create or replace function public.k_quem() returns json language sql stable security definer set search_path='' as
$$ select json_build_object('equipe',exists(select 1 from public.equipe where user_id=auth.uid() and situacao='aprovado'),'familia',exists(select 1 from public.contas_familia where user_id=auth.uid()),
   'achados',(select coalesce(json_agg(distinct k.nome),'[]'::json) from app.meus_contatos() r join public.vinculos v on v.responsavel_id=r.id join public.criancas k on k.id=v.crianca_id where v.parentesco<>'autorizado' and k.ativa)) $$;
create function public.k_sao_meus() returns void language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.eu(); r public.responsaveis; begin
  for r in select * from app.meus_contatos() loop insert into public.contas_familia values(e.user_id,e.nome,e.whatsapp) on conflict on constraint contas_familia_pkey do nothing; perform app.liga_responsavel(e.user_id,r.id); end loop; end $$;

-- foto em boa resolução: só da criança, só o administrador baixa, com registro
create table public.fotos_grandes(dono uuid primary key references public.criancas(id) on delete cascade, imagem text not null check (imagem like 'data:image/jpeg;base64,%' and length(imagem)<=900000), lado int not null check (lado between 1 and 4000), em timestamptz not null default now());
alter table public.fotos_grandes enable row level security; revoke all on public.fotos_grandes from anon, authenticated;
create function app.foto_some() returns trigger language plpgsql security definer set search_path='' as $$ begin delete from public.fotos_grandes g where g.dono=old.dono; return old; end $$;
create trigger foto_some after delete on public.fotos for each row execute function app.foto_some();
create function public.k_foto_boa(c uuid, imagem text, lado int) returns void language plpgsql security definer set search_path='' as $$ begin perform app.exige('admin','secretaria');
  if not app.termo(c,'foto') or not exists(select 1 from public.fotos f where f.dono=c) then raise exception 'Falta a autorização da foto.'; end if;
  insert into public.fotos_grandes values(c,$2,$3) on conflict on constraint fotos_grandes_pkey do update set imagem=excluded.imagem,lado=excluded.lado,em=now(); end $$;
create function public.k_baixar_foto(c uuid) returns json language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.exige('admin'); g public.fotos_grandes; begin
  if not app.termo(c,'imagem') then raise exception 'A família não autorizou aparecer em fotos e vídeos.'; end if;
  select * into g from public.fotos_grandes x where x.dono=c; if g.dono is null then raise exception 'Esta criança ainda não tem foto em boa resolução.'; end if;
  perform app.anota(c,'crianca',e.id,'Foto',null,'Baixada'); return json_build_object('imagem',g.imagem,'lado',g.lado); end $$;

create or replace function public.k_crianca(c uuid) returns json language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.eu(); r json; begin
  if e.papel='professor' and not exists(select 1 from public.criancas x where x.id=c and x.professor_id=e.id and x.ativa) then raise exception 'Você não tem permissão para isso.' using errcode='42501'; end if;
  select json_build_object('id',k.id,'nome',k.nome,'nascimento',k.nascimento,'turno',k.turno,'sala',app.sala(k),'sala_idade',app.sala_idade(k.nascimento,app.hoje()),
    'excecao',case when k.excecao_ano=date_part('year',app.hoje()) then json_build_object('sala',k.sala_excecao,'motivo',k.excecao_motivo) end,
    'professor',k.professor_id,'saude',k.saude,'ativa',k.ativa,'foto',(select imagem from public.fotos where dono=k.id),
    'foto_lado',(select g.lado from public.fotos_grandes g where g.dono=k.id),
    'termos',json_build_object('dados',app.termo(k.id,'dados'),'imagem',app.termo(k.id,'imagem'),'foto',app.termo(k.id,'foto')),
    'aceite',(select json_build_object('nome',t.responsavel_nome,'em',t.em,'versao',t.versao) from public.termos t where t.crianca_id=k.id and t.tipo='dados' order by t.em desc limit 1),
    'familia',(select coalesce(json_agg(json_build_object('id',p.id,'nome',p.nome,'whatsapp',p.whatsapp,'parentesco',v.parentesco,'descricao',v.descricao,'busca',v.pode_buscar,'acesso',p.user_id is not null,
        'irmaos',case when e.papel='professor' then '[]'::json else (select coalesce(json_agg(i.nome order by i.nome),'[]'::json) from public.vinculos w join public.criancas i on i.id=w.crianca_id where w.responsavel_id=p.id and i.id<>k.id) end) order by v.parentesco desc, p.nome),'[]'::json)
      from public.vinculos v join public.responsaveis p on p.id=v.responsavel_id where v.crianca_id=k.id)) into r from public.criancas k where k.id=c;
  if r is null then raise exception 'Cadastro não encontrado.'; end if;
  insert into public.historico(alvo,tipo,autor_id,acao) select c,'crianca',e.id,'viu'
    where not exists(select 1 from public.historico h where h.alvo=c and h.autor_id=e.id and h.acao='viu' and h.em > now()-interval '1 hour');
  return r; end $$;

create or replace function public.k_exportar() returns json language plpgsql stable security definer set search_path='' as $$
begin perform app.exige('admin');
  return json_build_object('gerado_em',now(),'versao',1,'salas',(select json_agg(x) from public.salas x),'equipe',(select coalesce(json_agg(to_jsonb(x)-'user_id'),'[]') from public.equipe x),'criancas',(select coalesce(json_agg(x),'[]') from public.criancas x),
   'responsaveis',(select coalesce(json_agg(to_jsonb(x)-'user_id'),'[]') from public.responsaveis x),'vinculos',(select coalesce(json_agg(x),'[]') from public.vinculos x),'termos',(select coalesce(json_agg(x),'[]') from public.termos x),'fotos',(select coalesce(json_agg(x),'[]') from public.fotos x),'historico',(select coalesce(json_agg(x),'[]') from public.historico x),'ajustes',(select json_agg(x) from app.ajustes x),'sem_programacao',(select coalesce(json_agg(x),'[]') from public.sem_programacao x),'chamadas',(select coalesce(json_agg(x),'[]') from public.chamadas x),'presencas',(select coalesce(json_agg(x),'[]') from public.presencas x),'acompanhamentos',(select coalesce(json_agg(x),'[]') from public.acompanhamentos x),'reunioes',(select coalesce(json_agg(x),'[]') from public.reunioes x),'contas_familia',(select coalesce(json_agg(to_jsonb(x)-'user_id'),'[]') from public.contas_familia x),'cadastros_familia',(select coalesce(json_agg(to_jsonb(x)-'conta'),'[]') from public.cadastros_familia x),'chegadas',(select coalesce(json_agg(to_jsonb(x)-'conta'),'[]') from public.chegadas x),'fotos_boas',(select count(*) from public.fotos_grandes),'avisos_falta',(select coalesce(json_agg(to_jsonb(x)-'conta'),'[]') from public.avisos_falta x),'presencas_equipe',(select coalesce(json_agg(x),'[]') from public.presencas_equipe x)); end $$;

-- quem pode chamar o quê
revoke all on all functions in schema app from public;
do $$ declare f record; begin
  for f in select p.oid::regprocedure s, p.proname n from pg_proc p where p.pronamespace='public'::regnamespace and (p.proname like 'k\_%' or p.proname like 'srv\_%') loop
    execute format('revoke all on function %s from public, anon, authenticated', f.s);
    if f.n like 'k\_%' then execute format('grant execute on function %s to authenticated', f.s); else execute format('grant execute on function %s to service_role', f.s); end if;
  end loop; end $$;
