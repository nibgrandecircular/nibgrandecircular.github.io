-- Kids NIBGC: Etapa 1 (cadastros, salas, login e histórico)
-- Nenhuma tabela é aberta. O site só chama as funções public.k_*, e cada uma confere quem está pedindo.
create schema if not exists app;
revoke all on schema app from public;

create table public.salas(
  id text primary key, nome text not null, programa text not null check (programa in ('Nova Baby','Nova Infantil','Nova Kids')),
  idade_min smallint not null, idade_max smallint not null, cor text not null, ordem smallint not null);
insert into public.salas values
 ('baby','Nova Baby','Nova Baby',0,1,'#8A35C4',1),
 ('verde','Sala verde','Nova Infantil',2,3,'#1B7F3A',2),
 ('azul','Sala azul','Nova Infantil',4,5,'#1468D6',3),
 ('amarela','Sala amarela','Nova Kids',6,7,'#FFC81E',4),
 ('vermelha','Sala vermelha','Nova Kids',8,9,'#D3202A',5),
 ('laranja','Sala laranja','Nova Kids',10,11,'#F5861F',6);

create table public.equipe(
  id uuid primary key default gen_random_uuid(),
  nome text not null check (length(trim(nome)) between 2 and 120),
  whatsapp text check (whatsapp ~ '^[0-9]{10,13}$'),
  nascimento date check (nascimento > '1920-01-01'),
  papel text not null default 'professor' check (papel in ('professor','secretaria','admin')),
  sala_id text references public.salas(id),
  manha boolean not null default false, tarde boolean not null default false,
  situacao text not null default 'pendente' check (situacao in ('pendente','aprovado','inativo')),
  user_id uuid unique references auth.users(id) on delete set null,
  criado_em timestamptz not null default now());
create index on public.equipe(sala_id);

create table public.criancas(
  id uuid primary key default gen_random_uuid(),
  nome text not null check (length(trim(nome)) between 2 and 120),
  nascimento date not null,
  turno text not null check (turno in ('manha','tarde')),
  sala_excecao text references public.salas(id), excecao_ano smallint, excecao_motivo text check (length(excecao_motivo) <= 300),
  professor_id uuid references public.equipe(id) on delete set null,
  saude text not null default '' check (length(saude) <= 500),
  ativa boolean not null default true,
  criado_em timestamptz not null default now(),
  check ((sala_excecao is null) = (excecao_ano is null)));
create index on public.criancas(professor_id);
create index on public.criancas(sala_excecao);

-- a mesma pessoa pode ser ligada a vários irmãos
create table public.responsaveis(
  id uuid primary key default gen_random_uuid(),
  nome text not null check (length(trim(nome)) between 2 and 120),
  whatsapp text check (whatsapp ~ '^[0-9]{10,13}$'),
  user_id uuid unique references auth.users(id) on delete set null,
  criado_em timestamptz not null default now());
create index on public.responsaveis(whatsapp);

create table public.vinculos(
  crianca_id uuid not null references public.criancas(id) on delete cascade,
  responsavel_id uuid not null references public.responsaveis(id) on delete cascade,
  parentesco text not null check (parentesco in ('mae','pai','responsavel','autorizado')),
  descricao text not null default '' check (length(descricao) <= 60),
  pode_buscar boolean not null default true,
  primary key (crianca_id, responsavel_id));
create index on public.vinculos(responsavel_id);

create table public.termos(
  id uuid primary key default gen_random_uuid(),
  crianca_id uuid not null references public.criancas(id) on delete cascade,
  tipo text not null check (tipo in ('dados','imagem','foto')),
  aceito boolean not null, versao text not null,
  responsavel_nome text not null check (length(trim(responsavel_nome)) between 2 and 120),
  registrado_por uuid references public.equipe(id) on delete set null,
  em timestamptz not null default now());
create index on public.termos(crianca_id, tipo, em desc);
create index on public.termos(registrado_por);

create table public.fotos(
  dono uuid primary key, tipo text not null check (tipo in ('crianca','equipe')),
  imagem text not null check (imagem ~ '^data:image/jpeg;base64,[A-Za-z0-9+/=]+$' and length(imagem) <= 120000),
  em timestamptz not null default now());

create table public.historico(
  id bigint generated always as identity primary key,
  alvo uuid not null, tipo text not null check (tipo in ('crianca','equipe')),
  autor_id uuid references public.equipe(id) on delete set null,
  acao text not null check (acao in ('criou','mudou','viu','arquivou','reativou','aprovou')),
  campo text, antes text, depois text, em timestamptz not null default now());
create index on public.historico(alvo, em desc);
create index on public.historico(autor_id);

create table app.convites(hash bytea primary key, equipe_id uuid not null references public.equipe(id) on delete cascade, expira_em timestamptz not null, usado_em timestamptz);
create index on app.convites(equipe_id);

do $$ declare t text; begin
  foreach t in array array['salas','equipe','criancas','responsaveis','vinculos','termos','fotos','historico'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
  end loop; end $$;
alter table app.convites enable row level security;

create function app.hoje() returns date language sql stable set search_path='' as $$ select (now() at time zone 'America/Manaus')::date $$;
create function app.versao_termo() returns text language sql immutable set search_path='' as $$ select 'rascunho-1' $$;
create function app.fone(t text) returns text language sql immutable set search_path='' as
$$ select nullif(regexp_replace(coalesce(t,''),'[^0-9]','','g'),'') $$;

-- Sala pela idade que a criança tem em 31 de março do ano. null = fora da faixa.
create function app.sala_idade(n date, d date) returns text language sql stable set search_path='' as $$
  select case when d < n + interval '10 months' then null else
    (select s.id from public.salas s where date_part('year', age(make_date(date_part('year', d)::int, 3, 31), n)) between s.idade_min and s.idade_max
       or (s.id='baby' and n > make_date(date_part('year', d)::int, 3, 31))) end $$;
-- a exceção do administrador vale só no ano em que foi dada
create function app.sala(c public.criancas) returns text language sql stable set search_path='' as
$$ select case when c.excecao_ano = date_part('year', app.hoje()) then c.sala_excecao else app.sala_idade(c.nascimento, app.hoje()) end $$;

create function app.eu() returns public.equipe language plpgsql stable security definer set search_path='' as $$
declare e public.equipe; begin
  select * into e from public.equipe where user_id = auth.uid() and situacao = 'aprovado';
  if e.id is null then raise exception 'Entre de novo para continuar.' using errcode='28000'; end if;
  return e; end $$;
create function app.exige(variadic papeis text[]) returns public.equipe language plpgsql stable security definer set search_path='' as $$
declare e public.equipe := app.eu(); begin
  if not (e.papel = any(papeis)) then raise exception 'Você não tem permissão para isso.' using errcode='42501'; end if;
  return e; end $$;
create function app.anota(alvo uuid, tipo text, autor uuid, campo text, antes text, depois text) returns void language sql security definer set search_path='' as
$$ insert into public.historico(alvo,tipo,autor_id,acao,campo,antes,depois) select $1,$2,$3,'mudou',$4,$5,$6 where $5 is distinct from $6 $$;
create function app.termo(c uuid, t text) returns boolean language sql stable security definer set search_path='' as
$$ select coalesce((select aceito from public.termos where crianca_id=c and tipo=t order by em desc, id limit 1), false) $$;
create function app.familia(c uuid) returns text language sql stable security definer set search_path='' as
$$ select coalesce(string_agg(case v.parentesco when 'mae' then 'Mãe' when 'pai' then 'Pai' when 'responsavel' then 'Responsável' else 'Pode buscar' end||': '||r.nome||coalesce(' ('||nullif(v.descricao,'')||')','')||', '||coalesce(r.whatsapp,'sem contato'), '; ' order by v.parentesco, r.nome),'') from public.vinculos v join public.responsaveis r on r.id=v.responsavel_id where v.crianca_id=c $$;

create function public.k_eu() returns json language sql stable security definer set search_path='' as
$$ select json_build_object('id',e.id,'nome',e.nome,'papel',e.papel,'sala',e.sala_id,'hoje',app.hoje(),'termo',app.versao_termo(),
   'salas',(select json_agg(s order by s.ordem) from public.salas s)) from app.eu() e $$;

create function public.k_criancas() returns json language plpgsql stable security definer set search_path='' as $$
declare e public.equipe := app.eu(); begin
  return (select coalesce(json_agg(json_build_object('id',c.id,'nome',c.nome,'nascimento',c.nascimento,'turno',c.turno,'sala',app.sala(c),'excecao',c.excecao_ano = date_part('year',app.hoje()),
      'professor',c.professor_id,'saude',c.saude,'ativa',c.ativa,'imagem',app.termo(c.id,'imagem'),
      'falta',case when e.papel='professor' then null else array_remove(array[
        case when not exists(select 1 from public.vinculos v join public.responsaveis r on r.id=v.responsavel_id where v.crianca_id=c.id and v.parentesco<>'autorizado' and r.whatsapp is not null) then 'contato' end,
        case when c.professor_id is null then 'professor' end, case when app.sala(c) is null then 'sala' end],null) end) order by lower(c.nome)),'[]'::json)
    from public.criancas c where e.papel in ('admin','secretaria') or (c.professor_id = e.id and c.ativa)); end $$;

create function public.k_crianca(c uuid) returns json language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.exige('admin','secretaria'); r json; begin
  select json_build_object('id',k.id,'nome',k.nome,'nascimento',k.nascimento,'turno',k.turno,'sala',app.sala(k),'sala_idade',app.sala_idade(k.nascimento,app.hoje()),
    'excecao',case when k.excecao_ano=date_part('year',app.hoje()) then json_build_object('sala',k.sala_excecao,'motivo',k.excecao_motivo) end,
    'professor',k.professor_id,'saude',k.saude,'ativa',k.ativa,'foto',(select imagem from public.fotos where dono=k.id),
    'termos',json_build_object('dados',app.termo(k.id,'dados'),'imagem',app.termo(k.id,'imagem'),'foto',app.termo(k.id,'foto')),
    'aceite',(select json_build_object('nome',t.responsavel_nome,'em',t.em,'versao',t.versao) from public.termos t where t.crianca_id=k.id and t.tipo='dados' order by t.em desc limit 1),
    'familia',(select coalesce(json_agg(json_build_object('id',p.id,'nome',p.nome,'whatsapp',p.whatsapp,'parentesco',v.parentesco,'descricao',v.descricao,'busca',v.pode_buscar,
        'irmaos',(select coalesce(json_agg(i.nome order by i.nome),'[]'::json) from public.vinculos w join public.criancas i on i.id=w.crianca_id where w.responsavel_id=p.id and i.id<>k.id)) order by v.parentesco desc, p.nome),'[]'::json)
      from public.vinculos v join public.responsaveis p on p.id=v.responsavel_id where v.crianca_id=k.id)) into r from public.criancas k where k.id=c;
  if r is null then raise exception 'Cadastro não encontrado.'; end if;
  insert into public.historico(alvo,tipo,autor_id,acao) select c,'crianca',e.id,'viu'
    where not exists(select 1 from public.historico h where h.alvo=c and h.autor_id=e.id and h.acao='viu' and h.em > now()-interval '1 hour');
  return r; end $$;

-- procura responsável já cadastrado, para juntar irmãos
create function public.k_responsavel(fone text) returns json language plpgsql stable security definer set search_path='' as $$
begin perform app.exige('admin','secretaria');
  if length(coalesce(app.fone(fone),'')) < 10 then return '[]'::json; end if;
  return (select coalesce(json_agg(json_build_object('id',r.id,'nome',r.nome,'filhos',(select coalesce(json_agg(c.nome order by c.nome),'[]'::json) from public.vinculos v join public.criancas c on c.id=v.crianca_id where v.responsavel_id=r.id))),'[]'::json)
    from public.responsaveis r where r.whatsapp = app.fone(fone)); end $$;

create function public.k_salvar_crianca(d json) returns uuid language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.exige('admin','secretaria'); c uuid := nullif(d->>'id','')::uuid; a public.criancas; f json; r uuid; fam text; quem text := trim(coalesce(d->>'aceite_nome','')); t text; novo boolean; ids uuid[] := '{}'; prof uuid := nullif(d->>'professor','')::uuid;
begin
  if coalesce(d->>'nascimento','') = '' then raise exception 'Falta a data de nascimento.'; end if;
  if (d->>'nascimento')::date > app.hoje() or (d->>'nascimento')::date < app.hoje() - interval '13 years' then raise exception 'Confira a data de nascimento.'; end if;
  if length(trim(coalesce(d->>'nome',''))) < 2 then raise exception 'Falta o nome da criança.'; end if;
  if coalesce(d->>'turno','') not in ('manha','tarde') then raise exception 'Escolha o horário da criança.'; end if;
  if not exists(select 1 from json_array_elements(coalesce(d->'familia','[]'::json)) x where x->>'parentesco' in ('mae','pai','responsavel') and length(trim(coalesce(x->>'nome','')))>1) then raise exception 'Falta o nome da mãe, do pai ou do responsável.'; end if;
  if prof is not null and not exists(select 1 from public.equipe where id=prof and situacao='aprovado') then raise exception 'Este professor ainda não foi aprovado.'; end if;
  novo := c is null;
  if not coalesce((d->'termos'->>'dados')::boolean,false) then raise exception 'Sem a autorização do responsável, os dados não podem ser guardados.'; end if;
  if novo then
    if length(quem) < 2 then raise exception 'Escreva o nome de quem autorizou.'; end if;
    insert into public.criancas(nome,nascimento,turno,professor_id,saude) values(trim(d->>'nome'),(d->>'nascimento')::date,d->>'turno',prof,trim(coalesce(d->>'saude',''))) returning id into c;
    insert into public.historico(alvo,tipo,autor_id,acao) values(c,'crianca',e.id,'criou');
  else
    select * into a from public.criancas where id=c for update;
    if a.id is null then raise exception 'Cadastro não encontrado.'; end if;
    fam := app.familia(c);
    update public.criancas set nome=trim(d->>'nome'),nascimento=(d->>'nascimento')::date,turno=d->>'turno',professor_id=prof,saude=trim(coalesce(d->>'saude','')) where id=c;
    perform app.anota(c,'crianca',e.id,'Nome',a.nome,trim(d->>'nome'));
    perform app.anota(c,'crianca',e.id,'Nascimento',to_char(a.nascimento,'DD/MM/YYYY'),to_char((d->>'nascimento')::date,'DD/MM/YYYY'));
    perform app.anota(c,'crianca',e.id,'Horário',case a.turno when 'manha' then 'Manhã' else 'Tarde' end,case d->>'turno' when 'manha' then 'Manhã' else 'Tarde' end);
    perform app.anota(c,'crianca',e.id,'Professor',(select nome from public.equipe where id=a.professor_id),(select nome from public.equipe where id=prof));
    perform app.anota(c,'crianca',e.id,'Alergia ou remédio',a.saude,trim(coalesce(d->>'saude','')));
  end if;
  for f in select * from json_array_elements(d->'familia') loop
    continue when length(trim(coalesce(f->>'nome',''))) < 2 and app.fone(f->>'whatsapp') is null;
    if length(trim(coalesce(f->>'nome',''))) < 2 then raise exception 'Há um contato sem nome.'; end if;
    if app.fone(f->>'whatsapp') is not null and app.fone(f->>'whatsapp') !~ '^[0-9]{10,13}$' then raise exception 'Confira o WhatsApp de %.', trim(f->>'nome'); end if;
    r := nullif(f->>'id','')::uuid;
    if r is not null and not exists(select 1 from public.responsaveis where id=r) then r := null; end if;
    if r is null then insert into public.responsaveis(nome,whatsapp) values(trim(f->>'nome'),app.fone(f->>'whatsapp')) returning id into r;
    else update public.responsaveis set nome=trim(f->>'nome'),whatsapp=app.fone(f->>'whatsapp') where id=r; end if;
    insert into public.vinculos(crianca_id,responsavel_id,parentesco,descricao,pode_buscar) values(c,r,f->>'parentesco',trim(coalesce(f->>'descricao','')),coalesce((f->>'busca')::boolean,true))
      on conflict (crianca_id,responsavel_id) do update set parentesco=excluded.parentesco,descricao=excluded.descricao,pode_buscar=excluded.pode_buscar;
    ids := ids || r;
  end loop;
  delete from public.vinculos where crianca_id=c and not (responsavel_id = any(ids));
  delete from public.responsaveis p where p.user_id is null and not exists(select 1 from public.vinculos v where v.responsavel_id=p.id);
  if not novo then perform app.anota(c,'crianca',e.id,'Família e contatos',fam,app.familia(c)); end if;
  foreach t in array array['dados','imagem','foto'] loop
    if novo or app.termo(c,t) is distinct from coalesce((d->'termos'->>t)::boolean,false) then
      if length(quem) < 2 then raise exception 'Escreva o nome de quem autorizou a mudança.'; end if;
      if not novo then perform app.anota(c,'crianca',e.id,case t when 'imagem' then 'Uso de imagem' when 'foto' then 'Foto no cadastro' else 'Guardar dados' end,case when app.termo(c,t) then 'Autorizado' else 'Não autorizado' end,case when (d->'termos'->>t)::boolean then 'Autorizado' else 'Não autorizado' end); end if;
      insert into public.termos(crianca_id,tipo,aceito,versao,responsavel_nome,registrado_por,em) values(c,t,coalesce((d->'termos'->>t)::boolean,false),app.versao_termo(),quem,e.id,clock_timestamp());
    end if; end loop;
  if not app.termo(c,'foto') then delete from public.fotos where dono=c;
  elsif d->>'foto' = '' then delete from public.fotos where dono=c;
  elsif d->>'foto' is not null then insert into public.fotos(dono,tipo,imagem) values(c,'crianca',d->>'foto') on conflict (dono) do update set imagem=excluded.imagem,em=now(); end if;
  return c; end $$;

create function public.k_mudar_sala(c uuid, s text, motivo text) returns void language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.exige('admin'); k public.criancas; n text; begin
  select * into k from public.criancas where id=c for update;
  if k.id is null then raise exception 'Cadastro não encontrado.'; end if;
  s := nullif(s,'');
  if s is not null and length(trim(coalesce(motivo,''))) < 3 then raise exception 'Escreva o motivo da mudança.'; end if;
  n := coalesce(s, app.sala_idade(k.nascimento,app.hoje()));
  perform app.anota(c,'crianca',e.id,'Sala',coalesce((select nome from public.salas where id=app.sala(k)),'Sem sala'),coalesce((select nome from public.salas where id=n),'Sem sala')||case when s is null then ' (pela idade)' else ' (exceção: '||trim(motivo)||')' end);
  update public.criancas set sala_excecao=s, excecao_ano=case when s is null then null else date_part('year',app.hoje()) end, excecao_motivo=case when s is null then null else trim(motivo) end where id=c; end $$;

create function public.k_ativar_crianca(c uuid, sim boolean) returns void language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.exige('admin','secretaria'); begin
  update public.criancas set ativa=sim where id=c and ativa is distinct from sim;
  if found then insert into public.historico(alvo,tipo,autor_id,acao) values(c,'crianca',e.id,case when sim then 'reativou' else 'arquivou' end); end if; end $$;
-- apaga de vez, a pedido da família: some a ficha, a foto, os termos e o histórico
create function public.k_apagar_crianca(c uuid, nome_confirma text) returns void language plpgsql security definer set search_path='' as $$
begin perform app.exige('admin');
  if not exists(select 1 from public.criancas where id=c and lower(trim(nome))=lower(trim(coalesce(nome_confirma,'')))) then raise exception 'O nome não confere.'; end if;
  delete from public.fotos where dono=c; delete from public.historico where alvo=c; delete from public.criancas where id=c;
  delete from public.responsaveis p where p.user_id is null and not exists(select 1 from public.vinculos v where v.responsavel_id=p.id); end $$;

create function public.k_historico(a uuid) returns json language plpgsql stable security definer set search_path='' as $$
begin
  if exists(select 1 from public.historico where alvo=a and tipo='equipe') then perform app.exige('admin'); else perform app.exige('admin','secretaria'); end if;
  return (select coalesce(json_agg(x),'[]'::json) from (select h.acao,h.campo,h.antes,h.depois,h.em,p.nome autor from public.historico h left join public.equipe p on p.id=h.autor_id where h.alvo=a order by h.em desc, h.id desc limit 200) x); end $$;

create function public.k_equipe() returns json language plpgsql stable security definer set search_path='' as $$
declare e public.equipe := app.eu(); begin
  return (select coalesce(json_agg(json_build_object('id',p.id,'nome',p.nome,'papel',p.papel,'sala',p.sala_id,'manha',p.manha,'tarde',p.tarde,'situacao',p.situacao,
     'whatsapp',case when e.papel='admin' then p.whatsapp end,'nascimento',case when e.papel in ('admin','secretaria') then p.nascimento end,'entrou',p.user_id is not null,
     'criancas',(select count(*) from public.criancas c where c.professor_id=p.id and c.ativa)) order by lower(p.nome)),'[]'::json)
   from public.equipe p where e.papel='admin' or (e.papel='secretaria' and p.situacao='aprovado') or p.id=e.id); end $$;
create function public.k_pessoa(p uuid) returns json language plpgsql stable security definer set search_path='' as $$
begin perform app.exige('admin');
  return (select json_build_object('id',x.id,'nome',x.nome,'whatsapp',x.whatsapp,'nascimento',x.nascimento,'papel',x.papel,'sala',x.sala_id,'manha',x.manha,'tarde',x.tarde,'situacao',x.situacao,'entrou',x.user_id is not null,'foto',(select imagem from public.fotos where dono=x.id)) from public.equipe x where x.id=p); end $$;
create function public.k_salvar_pessoa(d json) returns uuid language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.exige('admin'); p uuid := nullif(d->>'id','')::uuid; a public.equipe; n public.equipe; begin
  if length(trim(coalesce(d->>'nome',''))) < 2 then raise exception 'Falta o nome.'; end if;
  if app.fone(d->>'whatsapp') is not null and app.fone(d->>'whatsapp') !~ '^[0-9]{10,13}$' then raise exception 'Confira o WhatsApp.'; end if;
  if d->>'papel' = 'professor' and nullif(d->>'sala','') is null then raise exception 'Escolha a sala do professor.'; end if;
  if p is null then
    insert into public.equipe(nome,whatsapp,nascimento,papel,sala_id,manha,tarde) values(trim(d->>'nome'),app.fone(d->>'whatsapp'),nullif(d->>'nascimento','')::date,d->>'papel',nullif(d->>'sala',''),coalesce((d->>'manha')::boolean,false),coalesce((d->>'tarde')::boolean,false)) returning id into p;
    insert into public.historico(alvo,tipo,autor_id,acao) values(p,'equipe',e.id,'criou');
  else
    select * into a from public.equipe where id=p for update;
    if a.id is null then raise exception 'Cadastro não encontrado.'; end if;
    if a.papel='admin' and d->>'papel' <> 'admin' and a.situacao='aprovado' and (select count(*) from public.equipe where papel='admin' and situacao='aprovado' and user_id is not null) <= 1 then raise exception 'O sistema precisa de pelo menos um administrador.'; end if;
    update public.equipe set nome=trim(d->>'nome'),whatsapp=app.fone(d->>'whatsapp'),nascimento=nullif(d->>'nascimento','')::date,papel=d->>'papel',sala_id=nullif(d->>'sala',''),manha=coalesce((d->>'manha')::boolean,false),tarde=coalesce((d->>'tarde')::boolean,false) where id=p returning * into n;
    perform app.anota(p,'equipe',e.id,'Nome',a.nome,n.nome); perform app.anota(p,'equipe',e.id,'WhatsApp',a.whatsapp,n.whatsapp);
    perform app.anota(p,'equipe',e.id,'Aniversário',to_char(a.nascimento,'DD/MM/YYYY'),to_char(n.nascimento,'DD/MM/YYYY')); perform app.anota(p,'equipe',e.id,'Acesso',a.papel,n.papel);
    perform app.anota(p,'equipe',e.id,'Sala',(select nome from public.salas where id=a.sala_id),(select nome from public.salas where id=n.sala_id));
    perform app.anota(p,'equipe',e.id,'Horários',concat_ws(' e ',case when a.manha then 'manhã' end,case when a.tarde then 'tarde' end),concat_ws(' e ',case when n.manha then 'manhã' end,case when n.tarde then 'tarde' end));
  end if;
  if d->>'foto' = '' then delete from public.fotos where dono=p;
  elsif d->>'foto' is not null then insert into public.fotos(dono,tipo,imagem) values(p,'equipe',d->>'foto') on conflict (dono) do update set imagem=excluded.imagem,em=now(); end if;
  return p; end $$;
create function public.k_situacao(p uuid, s text) returns void language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.exige('admin'); begin
  if p = e.id and s <> 'aprovado' then raise exception 'Você não pode tirar o próprio acesso.'; end if;
  if s not in ('aprovado','inativo') then raise exception 'Pedido inválido.'; end if;
  if s='inativo' then update public.criancas set professor_id=null where professor_id=p; delete from app.convites where equipe_id=p and usado_em is null; end if;
  update public.equipe set situacao=s where id=p and situacao<>s;
  if found then insert into public.historico(alvo,tipo,autor_id,acao) values(p,'equipe',e.id,case when s='aprovado' then 'aprovou' else 'arquivou' end); end if; end $$;
create function public.k_entregar(c uuid, p uuid) returns void language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.exige('admin','secretaria'); a uuid; begin
  if p is not null and not exists(select 1 from public.equipe where id=p and situacao='aprovado') then raise exception 'Este professor ainda não foi aprovado.'; end if;
  select professor_id into a from public.criancas where id=c for update;
  perform app.anota(c,'crianca',e.id,'Professor',(select nome from public.equipe where id=a),(select nome from public.equipe where id=p));
  update public.criancas set professor_id=p where id=c; end $$;

create function public.k_convite(p uuid) returns text language plpgsql security definer set search_path='' as $$
declare t text := replace(gen_random_uuid()::text||gen_random_uuid()::text,'-',''); begin
  perform app.exige('admin');
  if not exists(select 1 from public.equipe where id=p and situacao='aprovado') then raise exception 'Aprove a pessoa antes de convidar.'; end if;
  delete from app.convites where equipe_id=p and usado_em is null;
  insert into app.convites values(sha256(t::bytea),p,now()+interval '7 days'); return t; end $$;
create function public.srv_convite(t text) returns json language sql stable security definer set search_path='' as
$$ select json_build_object('nome',e.nome,'user',e.user_id) from app.convites c join public.equipe e on e.id=c.equipe_id where c.hash=sha256(t::bytea) and c.usado_em is null and c.expira_em>now() and e.situacao='aprovado' $$;
create function public.srv_usar_convite(t text, u uuid) returns boolean language plpgsql security definer set search_path='' as $$
declare p uuid; begin
  update app.convites set usado_em=now() where hash=sha256(t::bytea) and usado_em is null and expira_em>now() returning equipe_id into p;
  if p is null then return false; end if;
  update public.equipe set user_id=u where id=p; return true; end $$;

-- cópia completa, para guardar e para migrar ao sistema geral da igreja
create function public.k_exportar() returns json language plpgsql stable security definer set search_path='' as $$
begin perform app.exige('admin');
  return json_build_object('gerado_em',now(),'versao',1,'salas',(select json_agg(x) from public.salas x),'equipe',(select coalesce(json_agg(to_jsonb(x)-'user_id'),'[]') from public.equipe x),'criancas',(select coalesce(json_agg(x),'[]') from public.criancas x),
   'responsaveis',(select coalesce(json_agg(to_jsonb(x)-'user_id'),'[]') from public.responsaveis x),'vinculos',(select coalesce(json_agg(x),'[]') from public.vinculos x),'termos',(select coalesce(json_agg(x),'[]') from public.termos x),'fotos',(select coalesce(json_agg(x),'[]') from public.fotos x),'historico',(select coalesce(json_agg(x),'[]') from public.historico x)); end $$;

-- quem pode chamar o quê
revoke all on all functions in schema app from public;
do $$ declare f record; begin
  for f in select p.oid::regprocedure s, p.proname n from pg_proc p where p.pronamespace='public'::regnamespace and (p.proname like 'k\_%' or p.proname like 'srv\_%') loop
    execute format('revoke all on function %s from public, anon, authenticated', f.s);
    if f.n like 'k\_%' then execute format('grant execute on function %s to authenticated', f.s); else execute format('grant execute on function %s to service_role', f.s); end if;
  end loop; end $$;
