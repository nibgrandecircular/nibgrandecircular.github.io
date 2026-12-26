-- Acesso das famílias (26/12/2026). O responsável cria a conta por um link, pede o cadastro da criança e só vê algo depois que a secretaria confere.
-- Quem se cadastra nunca é avisado de que a criança já existe, e nunca vê os contatos dos outros responsáveis.
create table app.cadastro(so boolean primary key default true check (so), codigo text not null, aberto boolean not null default false, em timestamptz not null default now());
insert into app.cadastro(codigo) values(replace(gen_random_uuid()::text,'-','')); alter table app.cadastro enable row level security;

create table public.contas_familia(user_id uuid primary key references auth.users(id) on delete cascade, nome text not null check (length(trim(nome)) between 2 and 120), whatsapp text not null check (whatsapp ~ '^[0-9]{10,13}$'), criado_em timestamptz not null default now());
create table public.cadastros_familia(id uuid primary key default gen_random_uuid(), conta uuid not null references public.contas_familia(user_id) on delete cascade,
  parentesco text not null check (parentesco in ('mae','pai','responsavel')), descricao text not null default '' check (length(descricao)<=60),
  nome text not null check (length(trim(nome)) between 2 and 120), nascimento date not null, turno text not null check (turno in ('manha','tarde')), saude text not null default '' check (length(saude)<=500),
  outros jsonb not null default '[]', imagem boolean not null, foto boolean not null, versao text not null, aceito_em timestamptz not null default now(),
  situacao text not null default 'pendente' check (situacao in ('pendente','ajuste','aprovado','recusado')), recado text not null default '' check (length(recado)<=300),
  crianca_id uuid references public.criancas(id) on delete cascade, decidido_por uuid references public.equipe(id) on delete set null, decidido_em timestamptz, criado_em timestamptz not null default now());
create index on public.cadastros_familia(conta); create index on public.cadastros_familia(situacao); create index on public.cadastros_familia(crianca_id);
do $$ declare t text; begin foreach t in array array['contas_familia','cadastros_familia'] loop
  execute format('alter table public.%I enable row level security', t); execute format('revoke all on public.%I from anon, authenticated', t); end loop; end $$;

create or replace function app.versao_termo() returns text language sql immutable set search_path='' as $$ select 'rascunho-3' $$;
create function app.liso(t text) returns text language sql immutable set search_path='' as
$$ select trim(regexp_replace(translate(lower(coalesce(t,'')),'áàâãäéèêëíìîïóòôõöúùûüçñ','aaaaaeeeeiiiiooooouuuucn'),'[^a-z ]+|\s+',' ','g')) $$;
create function app.fone11(t text) returns text language sql immutable set search_path='' as $$ select right(app.fone(t),8) $$;

create function app.fam() returns public.contas_familia language plpgsql stable security definer set search_path='' as $$
declare f public.contas_familia; begin select * into f from public.contas_familia where user_id=auth.uid();
  if f.user_id is null then raise exception 'Entre de novo para continuar.' using errcode='28000'; end if; return f; end $$;
-- a criança só é da conta quando a secretaria ligou os dois
create function app.meu_filho(u uuid, c uuid) returns boolean language sql stable security definer set search_path='' as
$$ select exists(select 1 from public.responsaveis r join public.vinculos v on v.responsavel_id=r.id join public.criancas k on k.id=v.crianca_id where r.user_id=u and v.crianca_id=c and v.parentesco<>'autorizado' and k.ativa) $$;

create function public.k_quem() returns json language sql stable security definer set search_path='' as
$$ select json_build_object('equipe',exists(select 1 from public.equipe where user_id=auth.uid() and situacao='aprovado'),'familia',exists(select 1 from public.contas_familia where user_id=auth.uid())) $$;

-- link de cadastro: a função de servidor confere antes de criar o login
create function public.srv_cadastro(codigo text) returns boolean language sql stable security definer set search_path='' as
$$ select exists(select 1 from app.cadastro c where c.aberto and c.codigo=$1) and (select count(*) from public.contas_familia where criado_em>now()-interval '1 hour')<150 $$;
create function app.nova_conta(u uuid, nome text, whatsapp text) returns void language plpgsql security definer set search_path='' as $$ begin
  if length(trim(coalesce(nome,'')))<2 then raise exception 'Escreva o seu nome completo.'; end if;
  if app.fone(whatsapp) is null or app.fone(whatsapp) !~ '^[0-9]{10,13}$' then raise exception 'Confira o WhatsApp, com DDD.'; end if;
  insert into public.contas_familia values(u,trim(nome),app.fone(whatsapp)) on conflict on constraint contas_familia_pkey do nothing; end $$;
create function public.srv_conta(codigo text, u uuid, nome text, whatsapp text) returns boolean language plpgsql security definer set search_path='' as $$ begin
  if not public.srv_cadastro($1) then return false; end if; perform app.nova_conta($2,$3,$4); return true; end $$;
-- quem já tem login (equipe, por exemplo)
create function public.k_conta(codigo text, nome text, whatsapp text) returns void language plpgsql security definer set search_path='' as $$ begin
  if auth.uid() is null then raise exception 'Entre de novo para continuar.' using errcode='28000'; end if;
  if not exists(select 1 from public.equipe where user_id=auth.uid() and situacao='aprovado') and not public.srv_cadastro($1) then raise exception 'O cadastro está fechado. Fale com a secretaria.'; end if;
  perform app.nova_conta(auth.uid(),$2,$3); end $$;
create function public.k_minha_conta(nome text, whatsapp text) returns void language plpgsql security definer set search_path='' as $$
declare f public.contas_familia := app.fam(); w text := app.fone(whatsapp); c uuid; begin
  if length(trim(coalesce(nome,'')))<2 then raise exception 'Escreva o seu nome completo.'; end if;
  if w is null or w !~ '^[0-9]{10,13}$' then raise exception 'Confira o WhatsApp, com DDD.'; end if;
  for c in select v.crianca_id from public.responsaveis r join public.vinculos v on v.responsavel_id=r.id where r.user_id=f.user_id loop
    perform app.anota(c,'crianca',null,'Contato, mudado pela família',f.nome||', '||f.whatsapp,trim($1)||', '||w); end loop;
  update public.contas_familia x set nome=trim($1),whatsapp=w where x.user_id=f.user_id; update public.responsaveis r set nome=trim($1),whatsapp=w where r.user_id=f.user_id; end $$;

create function public.k_familia() returns json language plpgsql stable security definer set search_path='' as $$
declare f public.contas_familia := app.fam(); begin
  return json_build_object('nome',f.nome,'whatsapp',f.whatsapp,'hoje',app.hoje(),'termo',app.versao_termo(),'salas',(select json_agg(s order by s.ordem) from public.salas s),
    'criancas',(select coalesce(json_agg(json_build_object('id',k.id,'nome',k.nome,'nascimento',k.nascimento,'turno',k.turno,'sala',app.sala(k),'saude',k.saude,'imagem',app.termo(k.id,'imagem'),'autoriza_foto',app.termo(k.id,'foto'),
        'professor',(select split_part(q.nome,' ',1) from public.equipe q where q.id=k.professor_id),
        'dias',(select coalesce(json_agg(json_build_object('dia',d.dia,'veio',d.veio,'atraso',d.atraso) order by d.dia desc),'[]'::json) from (select * from app.dias z where z.crianca_id=k.id order by z.dia desc limit 12) d)) order by k.nascimento),'[]'::json)
      from public.criancas k where app.meu_filho(f.user_id,k.id)),
    'pedidos',(select coalesce(json_agg(json_build_object('id',p.id,'nome',p.nome,'nascimento',p.nascimento,'turno',p.turno,'saude',p.saude,'parentesco',p.parentesco,'descricao',p.descricao,'outros',p.outros,'imagem',p.imagem,'foto',p.foto,'situacao',p.situacao,'recado',p.recado) order by p.criado_em),'[]'::json)
      from public.cadastros_familia p where p.conta=f.user_id and p.situacao<>'aprovado')); end $$;

create function public.k_pedir(d json) returns uuid language plpgsql security definer set search_path='' as $$
declare f public.contas_familia := app.fam(); i uuid := nullif(d->>'id','')::uuid; n date := nullif(d->>'nascimento','')::date; o jsonb := '[]'; x json; begin
  delete from public.cadastros_familia where situacao='recusado' and decidido_em<now()-interval '60 days';
  if length(trim(coalesce(d->>'nome','')))<2 or position(' ' in trim(d->>'nome'))=0 then raise exception 'Escreva o nome completo da criança.'; end if;
  if n is null then raise exception 'Falta a data de nascimento.'; end if;
  if n>app.hoje() or n<app.hoje()-interval '13 years' then raise exception 'Confira a data de nascimento.'; end if;
  if coalesce(d->>'turno','') not in ('manha','tarde') then raise exception 'Escolha o horário da criança.'; end if;
  if coalesce(d->>'parentesco','') not in ('mae','pai','responsavel') then raise exception 'Diga o que você é da criança.'; end if;
  if d->>'parentesco'='responsavel' and length(trim(coalesce(d->>'descricao','')))<2 then raise exception 'Escreva o seu parentesco com a criança.'; end if;
  if not coalesce((d->>'aceite')::boolean,false) then raise exception 'Para cadastrar, é preciso autorizar guardar os dados.'; end if;
  if json_array_length(coalesce(d->'outros','[]'::json))>6 then raise exception 'Coloque até 6 pessoas.'; end if;
  for x in select * from json_array_elements(coalesce(d->'outros','[]'::json)) loop
    continue when length(trim(coalesce(x->>'nome','')))<2 and app.fone(x->>'whatsapp') is null;
    if length(trim(coalesce(x->>'nome',''))) not between 2 and 120 then raise exception 'Há um contato sem nome.'; end if;
    if app.fone(x->>'whatsapp') is not null and app.fone(x->>'whatsapp') !~ '^[0-9]{10,13}$' then raise exception 'Confira o WhatsApp de %.', trim(x->>'nome'); end if;
    if coalesce(x->>'parentesco','') not in ('mae','pai','responsavel','autorizado') then raise exception 'Escolha o parentesco de %.', trim(x->>'nome'); end if;
    o := o||jsonb_build_object('nome',trim(x->>'nome'),'whatsapp',app.fone(x->>'whatsapp'),'parentesco',x->>'parentesco','descricao',left(trim(coalesce(x->>'descricao','')),60)); end loop;
  if i is null then
    if (select count(*) from public.cadastros_familia where conta=f.user_id and situacao in ('pendente','ajuste'))>=8 then raise exception 'Você já tem 8 pedidos em análise. Fale com a secretaria.'; end if;
    if exists(select 1 from public.cadastros_familia p where p.conta=f.user_id and p.situacao in ('pendente','ajuste') and app.liso(p.nome)=app.liso(d->>'nome') and p.nascimento=n) then raise exception 'Você já enviou o cadastro desta criança.'; end if;
    if exists(select 1 from public.criancas k where app.meu_filho(f.user_id,k.id) and app.liso(k.nome)=app.liso(d->>'nome') and k.nascimento=n) then raise exception 'Esta criança já está na sua família.'; end if;
    insert into public.cadastros_familia(conta,parentesco,descricao,nome,nascimento,turno,saude,outros,imagem,foto,versao) values(f.user_id,d->>'parentesco',left(trim(coalesce(d->>'descricao','')),60),trim(d->>'nome'),n,d->>'turno',trim(coalesce(d->>'saude','')),o,coalesce((d->>'imagem')::boolean,false),coalesce((d->>'foto')::boolean,false),app.versao_termo()) returning id into i;
  else
    update public.cadastros_familia p set parentesco=d->>'parentesco',descricao=left(trim(coalesce(d->>'descricao','')),60),nome=trim(d->>'nome'),nascimento=n,turno=d->>'turno',saude=trim(coalesce(d->>'saude','')),outros=o,imagem=coalesce((d->>'imagem')::boolean,false),foto=coalesce((d->>'foto')::boolean,false),versao=app.versao_termo(),aceito_em=now(),situacao='pendente'
      where p.id=i and p.conta=f.user_id and p.situacao in ('pendente','ajuste');
    if not found then raise exception 'Este pedido já foi respondido.'; end if; end if; return i; end $$;
create function public.k_cancelar_pedido(id uuid) returns void language plpgsql security definer set search_path='' as $$
declare f public.contas_familia := app.fam(); begin delete from public.cadastros_familia p where p.id=$1 and p.conta=f.user_id and p.situacao<>'aprovado'; end $$;

-- o que a família pode mudar sozinha na ficha: saúde e autorizações
create function public.k_familia_mudar(c uuid, saude text, imagem boolean, foto boolean) returns void language plpgsql security definer set search_path='' as $$
declare f public.contas_familia := app.fam(); k public.criancas; t text; v boolean; begin
  if not app.meu_filho(f.user_id,c) then raise exception 'Você não tem permissão para isso.' using errcode='42501'; end if;
  if length(coalesce(saude,''))>500 then raise exception 'O texto de saúde ficou grande demais.'; end if;
  select * into k from public.criancas x where x.id=c for update;
  perform app.anota(c,'crianca',null,'Alergia ou remédio, mudado por '||f.nome,k.saude,trim(coalesce($2,''))); update public.criancas x set saude=trim(coalesce($2,'')) where x.id=c;
  foreach t in array array['imagem','foto'] loop v := coalesce(case t when 'imagem' then $3 else $4 end,false);
    if app.termo(c,t) is distinct from v then
      perform app.anota(c,'crianca',null,case t when 'imagem' then 'Uso de imagem' else 'Foto no cadastro' end||', mudado por '||f.nome,case when v then 'Não autorizado' else 'Autorizado' end,case when v then 'Autorizado' else 'Não autorizado' end);
      insert into public.termos(crianca_id,tipo,aceito,versao,responsavel_nome,em) values(c,t,v,app.versao_termo(),f.nome,clock_timestamp()); end if; end loop;
  if not app.termo(c,'foto') then delete from public.fotos where dono=c; end if; end $$;

-- crianças que podem ser a mesma do pedido
create function app.parecidas(p public.cadastros_familia) returns json language sql stable security definer set search_path='' as $$
  with w as (select whatsapp from public.contas_familia where user_id=p.conta), n as (select k.*, k.nascimento=p.nascimento mesma_data, app.liso(k.nome)=app.liso(p.nome) mesmo_nome, split_part(app.liso(k.nome),' ',1)=split_part(app.liso(p.nome),' ',1) mesmo_primeiro,
      exists(select 1 from public.vinculos v join public.responsaveis r on r.id=v.responsavel_id, w where v.crianca_id=k.id and app.fone11(r.whatsapp)=app.fone11(w.whatsapp)) mesmo_fone from public.criancas k)
  select coalesce(json_agg(json_build_object('id',n.id,'nome',n.nome,'nascimento',n.nascimento,'sala',app.sala_idade(n.nascimento,app.hoje()),'turno',n.turno,'ativa',n.ativa,'data',n.mesma_data,'nome_igual',n.mesmo_nome,'fone',n.mesmo_fone,
      'professor',(select nome from public.equipe where id=n.professor_id),'saude',n.saude,'imagem',app.termo(n.id,'imagem'),
      'contatos',(select coalesce(json_agg(json_build_object('nome',r.nome,'whatsapp',r.whatsapp,'parentesco',v.parentesco,'acesso',r.user_id is not null) order by v.parentesco),'[]'::json) from public.vinculos v join public.responsaveis r on r.id=v.responsavel_id where v.crianca_id=n.id))
      order by (n.mesma_data::int*2+n.mesmo_nome::int*2+n.mesmo_primeiro::int+n.mesmo_fone::int) desc),'[]'::json)
  from n where (n.mesma_data and (n.mesmo_primeiro or n.mesmo_fone)) or n.mesmo_nome or (n.mesmo_primeiro and n.mesmo_fone) $$;

create function public.k_pedidos() returns json language plpgsql stable security definer set search_path='' as $$
begin perform app.exige('admin','secretaria');
  return json_build_object('link',(select json_build_object('codigo',c.codigo,'aberto',c.aberto) from app.cadastro c),
   'pedidos',(select coalesce(json_agg(json_build_object('id',p.id,'situacao',p.situacao,'recado',p.recado,'em',p.criado_em,'quem',f.nome,'whatsapp',f.whatsapp,'conta',f.user_id,'equipe',exists(select 1 from public.equipe q where q.user_id=f.user_id),'filhos',(select coalesce(json_agg(k.nome),'[]'::json) from public.criancas k where app.meu_filho(f.user_id,k.id)),
      'parentesco',p.parentesco,'descricao',p.descricao,'nome',p.nome,'nascimento',p.nascimento,'sala',app.sala_idade(p.nascimento,app.hoje()),'turno',p.turno,'saude',p.saude,'outros',p.outros,'imagem',p.imagem,'foto',p.foto,'parecidas',app.parecidas(p),
      'outro_pedido',(select g.nome from public.cadastros_familia y join public.contas_familia g on g.user_id=y.conta where y.id<>p.id and y.situacao in ('pendente','ajuste') and y.conta<>p.conta and y.nascimento=p.nascimento and split_part(app.liso(y.nome),' ',1)=split_part(app.liso(p.nome),' ',1) limit 1)) order by p.situacao='ajuste',p.criado_em),'[]'::json)
     from public.cadastros_familia p join public.contas_familia f on f.user_id=p.conta where p.situacao in ('pendente','ajuste'))); end $$;

create function public.k_decidir(pedido uuid, acao text, crianca uuid default null, recado text default '', busca boolean default false) returns uuid language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.exige('admin','secretaria'); p public.cadastros_familia; f public.contas_familia; c uuid := crianca; k public.criancas; r uuid; x jsonb; y uuid; t text; v boolean; begin
  select * into p from public.cadastros_familia q where q.id=pedido for update;
  if p.id is null or p.situacao not in ('pendente','ajuste') then raise exception 'Este pedido já foi respondido.'; end if;
  select * into f from public.contas_familia g where g.user_id=p.conta;
  if acao in ('ajuste','recusar') then
    if acao='ajuste' and length(trim(coalesce($4,'')))<3 then raise exception 'Escreva o que a família precisa corrigir.'; end if;
    update public.cadastros_familia q set situacao=case acao when 'ajuste' then 'ajuste' else 'recusado' end,recado=trim(coalesce($4,'')),decidido_por=e.id,decidido_em=now() where q.id=p.id; return null; end if;
  if acao='nova' then
    insert into public.criancas(nome,nascimento,turno,saude) values(p.nome,p.nascimento,p.turno,p.saude) returning id into c; insert into public.historico(alvo,tipo,autor_id,acao) values(c,'crianca',e.id,'criou');
  elsif acao='ligar' then
    select * into k from public.criancas q where q.id=c for update; if k.id is null then raise exception 'Escolha a criança.'; end if;
    if not k.ativa then raise exception 'Este cadastro está arquivado. Reative antes de ligar.'; end if;
    if p.saude<>'' and position(app.liso(p.saude) in app.liso(k.saude))=0 then
      perform app.anota(c,'crianca',e.id,'Alergia ou remédio',k.saude,left(concat_ws('. ',nullif(k.saude,''),p.saude),500)); update public.criancas q set saude=left(concat_ws('. ',nullif(k.saude,''),p.saude),500) where q.id=c; end if;
  else raise exception 'Escolha o que fazer.'; end if;
  -- quem é o responsável: o registro da conta, ou o contato desta criança com o mesmo telefone, ou um novo
  select q.id into r from public.responsaveis q where q.user_id=f.user_id;
  if r is null then select q.id into r from public.responsaveis q join public.vinculos w on w.responsavel_id=q.id where w.crianca_id=c and q.user_id is null and w.parentesco<>'autorizado' and app.fone11(q.whatsapp)=app.fone11(f.whatsapp) limit 1;
    if r is null then insert into public.responsaveis(nome,whatsapp,user_id) values(f.nome,f.whatsapp,f.user_id) returning id into r;
    else update public.responsaveis q set user_id=f.user_id,nome=f.nome,whatsapp=f.whatsapp where q.id=r; end if; end if;
  insert into public.vinculos(crianca_id,responsavel_id,parentesco,descricao,pode_buscar) values(c,r,p.parentesco,p.descricao,acao='nova' or $5) on conflict on constraint vinculos_pkey do update set parentesco=case when public.vinculos.parentesco='autorizado' then excluded.parentesco else public.vinculos.parentesco end;
  if acao='nova' then for x in select * from jsonb_array_elements(p.outros) loop
      insert into public.responsaveis(nome,whatsapp) values(x->>'nome',x->>'whatsapp') returning id into y;
      insert into public.vinculos(crianca_id,responsavel_id,parentesco,descricao,pode_buscar) values(c,y,x->>'parentesco',coalesce(x->>'descricao',''),true); end loop; end if;
  -- se dois responsáveis discordam, vale o "não"
  foreach t in array array['dados','imagem','foto'] loop v := case t when 'dados' then true when 'imagem' then p.imagem else p.foto end;
    if acao='nova' or not exists(select 1 from public.termos q where q.crianca_id=c and q.tipo=t) or t='dados' or (app.termo(c,t) and not v) then
      insert into public.termos(crianca_id,tipo,aceito,versao,responsavel_nome,registrado_por,em) values(c,t,v,p.versao,f.nome,e.id,clock_timestamp()); end if; end loop;
  if not app.termo(c,'foto') then delete from public.fotos where dono=c; end if;
  perform app.anota(c,'crianca',e.id,'Acesso da família',null,f.nome||' ('||case p.parentesco when 'mae' then 'mãe' when 'pai' then 'pai' else coalesce(nullif(p.descricao,''),'responsável') end||')');
  update public.cadastros_familia q set situacao='aprovado',crianca_id=c,recado='',decidido_por=e.id,decidido_em=now() where q.id=p.id; return c; end $$;

create function public.k_link_cadastro(aberto boolean, novo boolean default false) returns json language plpgsql security definer set search_path='' as $$
declare r app.cadastro; begin perform app.exige('admin'); update app.cadastro c set aberto=$1,codigo=case when $2 then replace(gen_random_uuid()::text,'-','') else c.codigo end,em=now() returning * into r;
  return json_build_object('codigo',r.codigo,'aberto',r.aberto); end $$;
create function public.k_tirar_acesso(responsavel uuid) returns void language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.exige('admin','secretaria'); n text; c uuid; begin
  select q.nome into n from public.responsaveis q where q.id=$1 and q.user_id is not null; if n is null then raise exception 'Esta pessoa não tem acesso.'; end if;
  for c in select v.crianca_id from public.vinculos v where v.responsavel_id=$1 loop perform app.anota(c,'crianca',e.id,'Acesso da família',n,'Retirado'); end loop;
  update public.responsaveis q set user_id=null where q.id=$1; end $$;

-- senha nova também para a família
alter table app.convites alter column equipe_id drop not null, add column conta uuid references public.contas_familia(user_id) on delete cascade, add constraint convite_de_alguem check ((equipe_id is null)<>(conta is null));
alter table app.pedidos alter column equipe_id drop not null, add column conta uuid references public.contas_familia(user_id) on delete cascade;
create or replace function public.srv_convite(t text) returns json language sql stable security definer set search_path='' as $$
  select json_build_object('nome',coalesce(e.nome,f.nome),'user',coalesce(e.user_id,c.conta),'email',u.email) from app.convites c left join public.equipe e on e.id=c.equipe_id left join public.contas_familia f on f.user_id=c.conta left join auth.users u on u.id=coalesce(e.user_id,c.conta)
  where c.hash=sha256(t::bytea) and c.usado_em is null and c.expira_em>now() and (c.conta is not null or e.situacao='aprovado') $$;
create or replace function public.srv_usar_convite(t text, u uuid) returns boolean language plpgsql security definer set search_path='' as $$
declare p app.convites; begin
  update app.convites set usado_em=now() where hash=sha256(t::bytea) and usado_em is null and expira_em>now() returning * into p;
  if p.hash is null then return false; end if; if p.conta is not null then return p.conta=u; end if;
  update public.equipe set user_id=u where id=p.equipe_id; return true; end $$;
create or replace function public.srv_esqueci(e text) returns json language plpgsql security definer set search_path='' as $$
declare i uuid; q public.equipe; f public.contas_familia; t text := replace(gen_random_uuid()::text||gen_random_uuid()::text,'-',''); begin
  perform pg_advisory_xact_lock(7301); delete from app.pedidos where em < now() - interval '2 days';
  select id into i from auth.users where lower(email)=lower(trim(e)); if i is null then return null; end if;
  select * into q from public.equipe where user_id=i and situacao='aprovado'; select * into f from public.contas_familia where user_id=i;
  if q.papel='admin' or (q.id is null and f.user_id is null) then return null; end if;
  if exists(select 1 from app.pedidos p where (p.equipe_id=q.id or p.conta=i) and p.em > now() - interval '5 minutes') or (select count(*) from app.pedidos p where (p.equipe_id=q.id or p.conta=i) and p.em > now() - interval '1 day') >= 5
    or (select count(*) from app.pedidos where em > now() - interval '1 day') >= 300 then return null; end if;
  insert into app.pedidos(equipe_id,conta) values(q.id,case when q.id is null then i end);
  delete from app.convites c where (c.equipe_id=q.id or (q.id is null and c.conta=i)) and c.usado_em is null;
  insert into app.convites(hash,equipe_id,conta,expira_em) values(sha256(t::bytea),q.id,case when q.id is null then i end,now()+interval '1 hour');
  return json_build_object('nome',coalesce(q.nome,f.nome),'t',t); end $$;
create function public.k_senha_familia(responsavel uuid) returns text language plpgsql security definer set search_path='' as $$
declare t text := replace(gen_random_uuid()::text||gen_random_uuid()::text,'-',''); u uuid; begin perform app.exige('admin','secretaria');
  select q.user_id into u from public.responsaveis q where q.id=$1; if u is null or not exists(select 1 from public.contas_familia where user_id=u) then raise exception 'Esta pessoa não tem acesso.'; end if;
  if exists(select 1 from public.equipe where user_id=u) then raise exception 'Esta pessoa é da equipe. A senha dela troca em Equipe.'; end if;
  delete from app.convites c where c.conta=u and c.usado_em is null; insert into app.convites(hash,conta,expira_em) values(sha256(t::bytea),u,now()+interval '7 days'); return t; end $$;

create or replace function public.k_crianca(c uuid) returns json language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.eu(); r json; begin
  if e.papel='professor' and not exists(select 1 from public.criancas x where x.id=c and x.professor_id=e.id and x.ativa) then raise exception 'Você não tem permissão para isso.' using errcode='42501'; end if;
  select json_build_object('id',k.id,'nome',k.nome,'nascimento',k.nascimento,'turno',k.turno,'sala',app.sala(k),'sala_idade',app.sala_idade(k.nascimento,app.hoje()),
    'excecao',case when k.excecao_ano=date_part('year',app.hoje()) then json_build_object('sala',k.sala_excecao,'motivo',k.excecao_motivo) end,
    'professor',k.professor_id,'saude',k.saude,'ativa',k.ativa,'foto',(select imagem from public.fotos where dono=k.id),
    'termos',json_build_object('dados',app.termo(k.id,'dados'),'imagem',app.termo(k.id,'imagem'),'foto',app.termo(k.id,'foto')),
    'aceite',(select json_build_object('nome',t.responsavel_nome,'em',t.em,'versao',t.versao) from public.termos t where t.crianca_id=k.id and t.tipo='dados' order by t.em desc limit 1),
    'familia',(select coalesce(json_agg(json_build_object('id',p.id,'nome',p.nome,'whatsapp',p.whatsapp,'parentesco',v.parentesco,'descricao',v.descricao,'busca',v.pode_buscar,'acesso',p.user_id is not null,
        'irmaos',case when e.papel='professor' then '[]'::json else (select coalesce(json_agg(i.nome order by i.nome),'[]'::json) from public.vinculos w join public.criancas i on i.id=w.crianca_id where w.responsavel_id=p.id and i.id<>k.id) end) order by v.parentesco desc, p.nome),'[]'::json)
      from public.vinculos v join public.responsaveis p on p.id=v.responsavel_id where v.crianca_id=k.id)) into r from public.criancas k where k.id=c;
  if r is null then raise exception 'Cadastro não encontrado.'; end if;
  insert into public.historico(alvo,tipo,autor_id,acao) select c,'crianca',e.id,'viu'
    where not exists(select 1 from public.historico h where h.alvo=c and h.autor_id=e.id and h.acao='viu' and h.em > now()-interval '1 hour');
  return r; end $$;
create or replace function public.k_avisos() returns json language plpgsql stable security definer set search_path='' as $$
declare e public.equipe := app.eu(); begin
  return json_build_object('familias',(select count(*) from public.cadastros_familia p where p.situacao='pendente' and e.papel<>'professor'),'chamadas',(select count(*) from app.esperadas() x where x.fechada_em is null and (e.papel<>'professor' or x.professor_id=e.id)),
    'atencao',(select count(*) from json_array_elements(public.k_faltas()) j where (j->>'seguidas')::int>=2)); end $$;
create or replace function public.k_exportar() returns json language plpgsql stable security definer set search_path='' as $$
begin perform app.exige('admin');
  return json_build_object('gerado_em',now(),'versao',1,'salas',(select json_agg(x) from public.salas x),'equipe',(select coalesce(json_agg(to_jsonb(x)-'user_id'),'[]') from public.equipe x),'criancas',(select coalesce(json_agg(x),'[]') from public.criancas x),
   'responsaveis',(select coalesce(json_agg(to_jsonb(x)-'user_id'),'[]') from public.responsaveis x),'vinculos',(select coalesce(json_agg(x),'[]') from public.vinculos x),'termos',(select coalesce(json_agg(x),'[]') from public.termos x),'fotos',(select coalesce(json_agg(x),'[]') from public.fotos x),'historico',(select coalesce(json_agg(x),'[]') from public.historico x),'ajustes',(select json_agg(x) from app.ajustes x),'sem_programacao',(select coalesce(json_agg(x),'[]') from public.sem_programacao x),'chamadas',(select coalesce(json_agg(x),'[]') from public.chamadas x),'presencas',(select coalesce(json_agg(x),'[]') from public.presencas x),'acompanhamentos',(select coalesce(json_agg(x),'[]') from public.acompanhamentos x),'reunioes',(select coalesce(json_agg(x),'[]') from public.reunioes x),'contas_familia',(select coalesce(json_agg(to_jsonb(x)-'user_id'),'[]') from public.contas_familia x),'cadastros_familia',(select coalesce(json_agg(to_jsonb(x)-'conta'),'[]') from public.cadastros_familia x),'presencas_equipe',(select coalesce(json_agg(x),'[]') from public.presencas_equipe x)); end $$;

-- quem pode chamar o quê
revoke all on all functions in schema app from public;
do $$ declare f record; begin
  for f in select p.oid::regprocedure s, p.proname n from pg_proc p where p.pronamespace='public'::regnamespace and (p.proname like 'k\_%' or p.proname like 'srv\_%') loop
    execute format('revoke all on function %s from public, anon, authenticated', f.s);
    if f.n like 'k\_%' then execute format('grant execute on function %s to authenticated', f.s); else execute format('grant execute on function %s to service_role', f.s); end if;
  end loop; end $$;
