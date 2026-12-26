-- 027: campos pedidos pela secretaria: sexo da criança; grupo de amizade (GA) e culto do responsável e do professor; e-mail e redes sociais do professor
alter table public.criancas add column sexo text not null default '' check (sexo in ('','f','m'));
alter table public.cadastros_familia add column sexo text not null default '' check (sexo in ('','f','m'));
do $$ declare t text; begin foreach t in array array['equipe','responsaveis','contas_familia'] loop execute format('alter table public.%I add column ga text not null default '''' check (length(ga)<=80), add column culto text not null default '''' check (culto in ('''',''manha'',''noite'',''ambos''))', t); end loop; end $$;
alter table public.equipe add column email text check (email ~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$' and length(email)<=200), add column redes text not null default '' check (length(redes)<=160);
create or replace function app.versao_termo() returns text language sql immutable set search_path='' as $$ select 'rascunho-5' $$;
create function app.culto_ok(c text) returns text language plpgsql immutable set search_path='' as $$ begin if coalesce(c,'') not in ('','manha','noite','ambos') then raise exception 'Confira o culto.'; end if; return coalesce(c,''); end $$;
create function app.culto_txt(c text) returns text language sql immutable set search_path='' as $$ select case c when 'manha' then '10h30' when 'noite' then '19h' when 'ambos' then '10h30 e 19h' else '' end $$;
create function app.sexo_txt(c text) returns text language sql immutable set search_path='' as $$ select case c when 'f' then 'Feminino' when 'm' then 'Masculino' else '' end $$;
create function app.extras(d json) returns json language plpgsql immutable set search_path='' as $$ declare m text := nullif(lower(trim(coalesce(d->>'email',''))),''); begin
  if m is not null and (m !~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$' or length(m)>200) then raise exception 'Confira o e-mail.'; end if; if length(coalesce(d->>'redes',''))>160 or length(coalesce(d->>'ga',''))>80 then raise exception 'O texto ficou grande demais.'; end if;
  return json_build_object('ga',trim(coalesce(d->>'ga','')),'culto',app.culto_ok(d->>'culto'),'email',m,'redes',trim(coalesce(d->>'redes',''))); end $$;
create function app.anota_extras(autor uuid, a public.equipe, n public.equipe) returns void language plpgsql security definer set search_path='' as $$ begin
  perform app.anota(n.id,'equipe',autor,'Grupo de amizade',a.ga,n.ga); perform app.anota(n.id,'equipe',autor,'Culto',app.culto_txt(a.culto),app.culto_txt(n.culto)); perform app.anota(n.id,'equipe',autor,'E-mail',a.email,n.email); perform app.anota(n.id,'equipe',autor,'Redes sociais',a.redes,n.redes); end $$;
create or replace function app.familia(c uuid) returns text language sql stable security definer set search_path='' as
$$ select coalesce(string_agg(case v.parentesco when 'mae' then 'Mãe' when 'pai' then 'Pai' when 'responsavel' then 'Responsável' else 'Pode buscar' end||': '||r.nome||coalesce(' ('||nullif(v.descricao,'')||')','')||', '||coalesce(r.whatsapp,'sem contato')||case when r.ga<>'' then ', GA '||r.ga else '' end||case when r.culto<>'' then ', culto '||app.culto_txt(r.culto) else '' end, '; ' order by v.parentesco, r.nome),'') from public.vinculos v join public.responsaveis r on r.id=v.responsavel_id where v.crianca_id=c $$;

create or replace function public.k_pessoa(p uuid) returns json language plpgsql stable security definer set search_path='' as $$
begin perform app.exige('admin');
  return (select json_build_object('id',x.id,'nome',x.nome,'whatsapp',x.whatsapp,'ga',x.ga,'culto',x.culto,'email',x.email,'login',(select u.email from auth.users u where u.id=x.user_id),'redes',x.redes,'nascimento',x.nascimento,'papel',x.papel,'sala',x.sala_id,'manha',x.manha,'tarde',x.tarde,'situacao',x.situacao,'entrou',x.user_id is not null,'foto',(select imagem from public.fotos where dono=x.id)) from public.equipe x where x.id=p); end $$;

create or replace function public.k_salvar_pessoa(d json) returns uuid language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.exige('admin'); p uuid := nullif(d->>'id','')::uuid; a public.equipe; n public.equipe; ex json := app.extras(d); begin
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
  if d::jsonb ? 'ga' then select * into a from public.equipe where id=p; update public.equipe set ga=ex->>'ga',culto=ex->>'culto',email=ex->>'email',redes=ex->>'redes' where id=p returning * into n;
    perform app.anota_extras(e.id,a,n); end if;
  if d->>'foto' = '' then delete from public.fotos where dono=p;
  elsif d->>'foto' is not null then insert into public.fotos(dono,tipo,imagem) values(p,'equipe',d->>'foto') on conflict (dono) do update set imagem=excluded.imagem,em=now(); end if;
  return p; end $$;

-- cada pessoa da equipe corrige os próprios dados; nome, sala e acesso continuam com o administrador
create function public.k_meus_dados() returns json language sql stable security definer set search_path='' as $$ select json_build_object('nome',e.nome,'whatsapp',e.whatsapp,'nascimento',e.nascimento,'ga',e.ga,'culto',e.culto,'email',e.email,'login',(select u.email from auth.users u where u.id=e.user_id),'redes',e.redes) from app.eu() e $$;
create function public.k_salvar_meus_dados(d json) returns void language plpgsql security definer set search_path='' as $$ declare e public.equipe := app.eu(); n public.equipe; ex json := app.extras(d); w text := app.fone(d->>'whatsapp'); b date := nullif(d->>'nascimento','')::date; begin
  if w is not null and w !~ '^[0-9]{10,13}$' then raise exception 'Confira o WhatsApp, com DDD.'; end if; if b is not null and (b>app.hoje()-interval '10 years' or b<app.hoje()-interval '110 years') then raise exception 'Confira a data de nascimento.'; end if;
  update public.equipe q set whatsapp=w,nascimento=b,ga=ex->>'ga',culto=ex->>'culto',email=ex->>'email',redes=ex->>'redes' where q.id=e.id returning * into n;
  perform app.anota(e.id,'equipe',e.id,'WhatsApp',e.whatsapp,n.whatsapp); perform app.anota(e.id,'equipe',e.id,'Aniversário',to_char(e.nascimento,'DD/MM/YYYY'),to_char(n.nascimento,'DD/MM/YYYY')); perform app.anota_extras(e.id,e,n); end $$;

create or replace function public.k_salvar_crianca(d json) returns uuid language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.exige('admin','secretaria'); c uuid := nullif(d->>'id','')::uuid; a public.criancas; f json; r uuid; fam text; quem text := trim(coalesce(d->>'aceite_nome','')); t text; novo boolean; ids uuid[] := '{}'; prof uuid := nullif(d->>'professor','')::uuid; at boolean := coalesce((d->>'atipica')::boolean,false); ad text := case when coalesce((d->>'atipica')::boolean,false) then trim(coalesce(d->>'atipica_desc','')) else '' end;
begin
  if coalesce(d->>'nascimento','') = '' then raise exception 'Falta a data de nascimento.'; end if;
  if (d->>'nascimento')::date > app.hoje() or (d->>'nascimento')::date < app.hoje() - interval '13 years' then raise exception 'Confira a data de nascimento.'; end if;
  if length(trim(coalesce(d->>'nome',''))) < 2 then raise exception 'Falta o nome da criança.'; end if;
  if coalesce(d->>'turno','') not in ('manha','tarde') then raise exception 'Escolha o horário da criança.'; end if;
  if not exists(select 1 from json_array_elements(coalesce(d->'familia','[]'::json)) x where x->>'parentesco' in ('mae','pai','responsavel') and length(trim(coalesce(x->>'nome','')))>1) then raise exception 'Falta o nome da mãe, do pai ou do responsável.'; end if;
  if prof is not null and not exists(select 1 from public.equipe where id=prof and situacao='aprovado') then raise exception 'Este professor ainda não foi aprovado.'; end if;
  if length(ad)>500 then raise exception 'O texto sobre a criança atípica ficou grande demais.'; end if;
  novo := c is null;
  if not coalesce((d->'termos'->>'dados')::boolean,false) then raise exception 'Sem a autorização do responsável, os dados não podem ser guardados.'; end if;
  if novo then
    if length(quem) < 2 then raise exception 'Escreva o nome de quem autorizou.'; end if;
    insert into public.criancas(atipica,atipica_desc,nome,nascimento,turno,professor_id,saude) values(at,ad,trim(d->>'nome'),(d->>'nascimento')::date,d->>'turno',prof,trim(coalesce(d->>'saude',''))) returning id into c;
    insert into public.historico(alvo,tipo,autor_id,acao) values(c,'crianca',e.id,'criou');
  else
    select * into a from public.criancas where id=c for update;
    if a.id is null then raise exception 'Cadastro não encontrado.'; end if;
    fam := app.familia(c); if not (d::jsonb ? 'atipica') then at := a.atipica; ad := a.atipica_desc; end if;
    update public.criancas set atipica=at,atipica_desc=ad,nome=trim(d->>'nome'),nascimento=(d->>'nascimento')::date,turno=d->>'turno',professor_id=prof,saude=trim(coalesce(d->>'saude','')) where id=c;
    perform app.anota(c,'crianca',e.id,'Nome',a.nome,trim(d->>'nome'));
    perform app.anota(c,'crianca',e.id,'Nascimento',to_char(a.nascimento,'DD/MM/YYYY'),to_char((d->>'nascimento')::date,'DD/MM/YYYY'));
    perform app.anota(c,'crianca',e.id,'Horário',case a.turno when 'manha' then 'Manhã' else 'Tarde' end,case d->>'turno' when 'manha' then 'Manhã' else 'Tarde' end);
    perform app.anota(c,'crianca',e.id,'Professor',(select nome from public.equipe where id=a.professor_id),(select nome from public.equipe where id=prof));
    perform app.anota(c,'crianca',e.id,'Alergia ou remédio',a.saude,trim(coalesce(d->>'saude','')));
    perform app.anota(c,'crianca',e.id,'Criança atípica',app.atip_txt(a.atipica,a.atipica_desc),app.atip_txt(at,ad));
  end if;
  for f in select * from json_array_elements(d->'familia') loop
    continue when length(trim(coalesce(f->>'nome',''))) < 2 and app.fone(f->>'whatsapp') is null;
    if length(trim(coalesce(f->>'nome',''))) < 2 then raise exception 'Há um contato sem nome.'; end if;
    if app.fone(f->>'whatsapp') is not null and app.fone(f->>'whatsapp') !~ '^[0-9]{10,13}$' then raise exception 'Confira o WhatsApp de %.', trim(f->>'nome'); end if;
    r := nullif(f->>'id','')::uuid;
    if r is not null and not exists(select 1 from public.responsaveis where id=r) then r := null; end if;
    if r is null then insert into public.responsaveis(nome,whatsapp) values(trim(f->>'nome'),app.fone(f->>'whatsapp')) returning id into r;
    else update public.responsaveis set nome=trim(f->>'nome'),whatsapp=app.fone(f->>'whatsapp') where id=r; end if;
    if f::jsonb ? 'ga' then update public.responsaveis set ga=left(trim(coalesce(f->>'ga','')),80),culto=app.culto_ok(f->>'culto') where id=r; end if;
    insert into public.vinculos(crianca_id,responsavel_id,parentesco,descricao,pode_buscar) values(c,r,f->>'parentesco',trim(coalesce(f->>'descricao','')),coalesce((f->>'busca')::boolean,true))
      on conflict (crianca_id,responsavel_id) do update set parentesco=excluded.parentesco,descricao=excluded.descricao,pode_buscar=excluded.pode_buscar;
    ids := ids || r;
  end loop;
  if d::jsonb ? 'sexo' then if d->>'sexo' not in ('','f','m') then raise exception 'Confira o sexo.'; end if; if not novo then perform app.anota(c,'crianca',e.id,'Sexo',app.sexo_txt(a.sexo),app.sexo_txt(d->>'sexo')); end if; update public.criancas set sexo=d->>'sexo' where id=c; end if;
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

create or replace function public.k_crianca(c uuid) returns json language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.eu(); r json; begin
  if e.papel='professor' and not exists(select 1 from public.criancas x where x.id=c and x.professor_id=e.id and x.ativa) then raise exception 'Você não tem permissão para isso.' using errcode='42501'; end if;
  select json_build_object('id',k.id,'nome',k.nome,'nascimento',k.nascimento,'turno',k.turno,'sala',app.sala(k),'sala_idade',app.sala_idade(k.nascimento,app.hoje()),
    'excecao',case when k.excecao_ano=date_part('year',app.hoje()) then json_build_object('sala',k.sala_excecao,'motivo',k.excecao_motivo) end,
    'professor',k.professor_id,'saude',k.saude,'sexo',k.sexo,'atipica',k.atipica,'atipica_desc',k.atipica_desc,'ativa',k.ativa,'foto',(select imagem from public.fotos where dono=k.id),
    'foto_lado',(select g.lado from public.fotos_grandes g where g.dono=k.id),
    'termos',json_build_object('dados',app.termo(k.id,'dados'),'imagem',app.termo(k.id,'imagem'),'foto',app.termo(k.id,'foto')),
    'aceite',(select json_build_object('nome',t.responsavel_nome,'em',t.em,'versao',t.versao) from public.termos t where t.crianca_id=k.id and t.tipo='dados' order by t.em desc limit 1),
    'familia',(select coalesce(json_agg(json_build_object('id',p.id,'nome',p.nome,'whatsapp',p.whatsapp,'ga',p.ga,'culto',p.culto,'parentesco',v.parentesco,'descricao',v.descricao,'busca',v.pode_buscar,'acesso',p.user_id is not null,
        'irmaos',case when e.papel='professor' then '[]'::json else (select coalesce(json_agg(i.nome order by i.nome),'[]'::json) from public.vinculos w join public.criancas i on i.id=w.crianca_id where w.responsavel_id=p.id and i.id<>k.id) end) order by v.parentesco desc, p.nome),'[]'::json)
      from public.vinculos v join public.responsaveis p on p.id=v.responsavel_id where v.crianca_id=k.id)) into r from public.criancas k where k.id=c;
  if r is null then raise exception 'Cadastro não encontrado.'; end if;
  insert into public.historico(alvo,tipo,autor_id,acao) select c,'crianca',e.id,'viu'
    where not exists(select 1 from public.historico h where h.alvo=c and h.autor_id=e.id and h.acao='viu' and h.em > now()-interval '1 hour');
  return r; end $$;

create or replace function public.k_criancas() returns json language plpgsql stable security definer set search_path='' as $$
declare e public.equipe := app.eu(); begin
  return (select coalesce(json_agg(json_build_object('id',c.id,'nome',c.nome,'nascimento',c.nascimento,'turno',c.turno,'sala',app.sala(c),'excecao',c.excecao_ano = date_part('year',app.hoje()),
      'professor',c.professor_id,'saude',c.saude,'sexo',c.sexo,'atipica',c.atipica,'ativa',c.ativa,'imagem',app.termo(c.id,'imagem'),
      'falta',case when e.papel='professor' then null else array_remove(array[
        case when not exists(select 1 from public.vinculos v join public.responsaveis r on r.id=v.responsavel_id where v.crianca_id=c.id and v.parentesco<>'autorizado' and r.whatsapp is not null) then 'contato' end,
        case when c.professor_id is null then 'professor' end, case when app.sala(c) is null then 'sala' end],null) end) order by lower(c.nome)),'[]'::json)
    from public.criancas c where e.papel in ('admin','secretaria') or (c.professor_id = e.id and c.ativa)); end $$;

create or replace function public.k_responsavel(fone text) returns json language plpgsql stable security definer set search_path='' as $$
begin perform app.exige('admin','secretaria');
  if length(coalesce(app.fone(fone),'')) < 10 then return '[]'::json; end if;
  return (select coalesce(json_agg(json_build_object('id',r.id,'nome',r.nome,'ga',r.ga,'culto',r.culto,'filhos',(select coalesce(json_agg(c.nome order by c.nome),'[]'::json) from public.vinculos v join public.criancas c on c.id=v.crianca_id where v.responsavel_id=r.id))),'[]'::json)
    from public.responsaveis r where r.whatsapp = app.fone(fone)); end $$;

create or replace function public.k_pedir(d json) returns uuid language plpgsql security definer set search_path='' as $$
declare f public.contas_familia := app.fam(); i uuid := nullif(d->>'id','')::uuid; n date := nullif(d->>'nascimento','')::date; o jsonb := '[]'; x json; sx text := coalesce(d->>'sexo',''); at boolean := coalesce((d->>'atipica')::boolean,false); ad text := case when coalesce((d->>'atipica')::boolean,false) then trim(coalesce(d->>'atipica_desc','')) else '' end; begin
  if sx not in ('','f','m') then raise exception 'Confira o sexo.'; end if; if d::jsonb ? 'ga' then update public.contas_familia z set ga=left(trim(coalesce(d->>'ga','')),80),culto=app.culto_ok(d->>'culto') where z.user_id=f.user_id; end if;
  if length(ad)>500 then raise exception 'O texto sobre a criança atípica ficou grande demais.'; end if;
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
    insert into public.cadastros_familia(sexo,atipica,atipica_desc,conta,parentesco,descricao,nome,nascimento,turno,saude,outros,imagem,foto,versao) values(sx,at,ad,f.user_id,d->>'parentesco',left(trim(coalesce(d->>'descricao','')),60),trim(d->>'nome'),n,d->>'turno',trim(coalesce(d->>'saude','')),o,coalesce((d->>'imagem')::boolean,false),coalesce((d->>'foto')::boolean,false),app.versao_termo()) returning id into i;
  else
    update public.cadastros_familia p set sexo=sx,atipica=at,atipica_desc=ad,parentesco=d->>'parentesco',descricao=left(trim(coalesce(d->>'descricao','')),60),nome=trim(d->>'nome'),nascimento=n,turno=d->>'turno',saude=trim(coalesce(d->>'saude','')),outros=o,imagem=coalesce((d->>'imagem')::boolean,false),foto=coalesce((d->>'foto')::boolean,false),versao=app.versao_termo(),aceito_em=now(),situacao='pendente'
      where p.id=i and p.conta=f.user_id and p.situacao in ('pendente','ajuste');
    if not found then raise exception 'Este pedido já foi respondido.'; end if; end if; return i; end $$;

create or replace function public.k_pedidos() returns json language plpgsql stable security definer set search_path='' as $$
begin perform app.exige('admin','secretaria');
  return json_build_object('link',(select json_build_object('codigo',c.codigo,'aberto',c.aberto) from app.cadastro c),
   'pedidos',(select coalesce(json_agg(json_build_object('id',p.id,'situacao',p.situacao,'recado',p.recado,'em',p.criado_em,'quem',f.nome,'whatsapp',f.whatsapp,'conta',f.user_id,'equipe',exists(select 1 from public.equipe q where q.user_id=f.user_id),'filhos',(select coalesce(json_agg(k.nome),'[]'::json) from public.criancas k where app.meu_filho(f.user_id,k.id)),
      'parentesco',p.parentesco,'descricao',p.descricao,'nome',p.nome,'nascimento',p.nascimento,'sala',app.sala_idade(p.nascimento,app.hoje()),'turno',p.turno,'saude',p.saude,'sexo',p.sexo,'ga',f.ga,'culto',f.culto,'atipica',p.atipica,'atipica_desc',p.atipica_desc,'outros',p.outros,'imagem',p.imagem,'foto',p.foto,'parecidas',app.parecidas(p),
      'outro_pedido',(select g.nome from public.cadastros_familia y join public.contas_familia g on g.user_id=y.conta where y.id<>p.id and y.situacao in ('pendente','ajuste') and y.conta<>p.conta and y.nascimento=p.nascimento and split_part(app.liso(y.nome),' ',1)=split_part(app.liso(p.nome),' ',1) limit 1)) order by p.situacao='ajuste',p.criado_em),'[]'::json)
     from public.cadastros_familia p join public.contas_familia f on f.user_id=p.conta where p.situacao in ('pendente','ajuste'))); end $$;

create or replace function public.k_decidir(pedido uuid, acao text, crianca uuid default null, recado text default '', busca boolean default false) returns uuid language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.exige('admin','secretaria'); p public.cadastros_familia; f public.contas_familia; c uuid := crianca; k public.criancas; r uuid; x jsonb; y uuid; t text; v boolean; begin
  select * into p from public.cadastros_familia q where q.id=pedido for update;
  if p.id is null or p.situacao not in ('pendente','ajuste') then raise exception 'Este pedido já foi respondido.'; end if;
  select * into f from public.contas_familia g where g.user_id=p.conta;
  if acao in ('ajuste','recusar') then
    if acao='ajuste' and length(trim(coalesce($4,'')))<3 then raise exception 'Escreva o que a família precisa corrigir.'; end if;
    update public.cadastros_familia q set situacao=case acao when 'ajuste' then 'ajuste' else 'recusado' end,recado=trim(coalesce($4,'')),decidido_por=e.id,decidido_em=now() where q.id=p.id; return null; end if;
  if acao='nova' then
    insert into public.criancas(sexo,atipica,atipica_desc,nome,nascimento,turno,saude) values(p.sexo,p.atipica,p.atipica_desc,p.nome,p.nascimento,p.turno,p.saude) returning id into c; insert into public.historico(alvo,tipo,autor_id,acao) values(c,'crianca',e.id,'criou');
  elsif acao='ligar' then
    select * into k from public.criancas q where q.id=c for update; if k.id is null then raise exception 'Escolha a criança.'; end if;
    if not k.ativa then raise exception 'Este cadastro está arquivado. Reative antes de ligar.'; end if;
    if p.saude<>'' and position(app.liso(p.saude) in app.liso(k.saude))=0 then
      perform app.anota(c,'crianca',e.id,'Alergia ou remédio',k.saude,left(concat_ws('. ',nullif(k.saude,''),p.saude),500)); update public.criancas q set saude=left(concat_ws('. ',nullif(k.saude,''),p.saude),500) where q.id=c; end if;
    if p.atipica and not k.atipica then perform app.anota(c,'crianca',e.id,'Criança atípica',app.atip_txt(false,''),app.atip_txt(true,p.atipica_desc)); update public.criancas q set atipica=true,atipica_desc=p.atipica_desc where q.id=c; end if;
  else raise exception 'Escolha o que fazer.'; end if;
  -- quem é o responsável: o registro da conta, ou o contato desta criança com o mesmo telefone, ou um novo
  select q.id into r from public.responsaveis q where q.user_id=f.user_id;
  if r is null then select q.id into r from public.responsaveis q join public.vinculos w on w.responsavel_id=q.id where w.crianca_id=c and q.user_id is null and w.parentesco<>'autorizado' and app.fone11(q.whatsapp)=app.fone11(f.whatsapp) limit 1;
    if r is null then insert into public.responsaveis(nome,whatsapp,user_id) values(f.nome,f.whatsapp,f.user_id) returning id into r;
    else update public.responsaveis q set user_id=f.user_id,nome=f.nome,whatsapp=f.whatsapp where q.id=r; end if; end if;
  update public.responsaveis q set ga=coalesce(nullif(f.ga,''),q.ga),culto=coalesce(nullif(f.culto,''),q.culto) where q.id=r; update public.criancas q set sexo=p.sexo where q.id=c and q.sexo='' and p.sexo<>'';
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

create or replace function public.k_familia() returns json language plpgsql stable security definer set search_path='' as $$
declare f public.contas_familia := app.fam(); begin
  return json_build_object('nome',f.nome,'whatsapp',f.whatsapp,'ga',f.ga,'culto',f.culto,'hoje',app.hoje(),'inicio',(select inicio_chamadas from app.ajustes),'termo',app.versao_termo(),'salas',(select json_agg(s order by s.ordem) from public.salas s),
    'criancas',(select coalesce(json_agg(json_build_object('id',k.id,'nome',k.nome,'nascimento',k.nascimento,'turno',k.turno,'sala',app.sala(k),'saude',k.saude,'atipica',k.atipica,'atipica_desc',k.atipica_desc,'imagem',app.termo(k.id,'imagem'),'autoriza_foto',app.termo(k.id,'foto'),
        'professor',(select split_part(q.nome,' ',1) from public.equipe q where q.id=k.professor_id),
        'avisos',(select coalesce(json_agg(json_build_object('dia',v.dia,'veio',v.veio,'motivo',v.motivo,'obs',v.obs,'quem',v.quem) order by v.dia),'[]'::json) from public.avisos_falta v where v.crianca_id=k.id and v.dia>=app.hoje()-90),'chegadas',(select coalesce(json_agg(z.dia),'[]'::json) from public.chegadas z where z.crianca_id=k.id and z.dia>=app.hoje()-90),'diverge',(select coalesce(json_agg(v.dia),'[]'::json) from app.divergencias() v where v.crianca_id=k.id),
        'sem',(select coalesce(json_agg(s.dia),'[]'::json) from public.sem_programacao s where s.turno=k.turno and s.dia>=app.hoje()-90),
        'dias',(select coalesce(json_agg(json_build_object('dia',d.dia,'veio',d.veio,'atraso',d.atraso,'fora',d.fora) order by d.dia desc),'[]'::json) from (select * from app.dias z where z.crianca_id=k.id order by z.dia desc limit 12) d)) order by k.nascimento),'[]'::json)
      from public.criancas k where app.meu_filho(f.user_id,k.id)),
    'pedidos',(select coalesce(json_agg(json_build_object('id',p.id,'nome',p.nome,'nascimento',p.nascimento,'turno',p.turno,'saude',p.saude,'sexo',p.sexo,'atipica',p.atipica,'atipica_desc',p.atipica_desc,'parentesco',p.parentesco,'descricao',p.descricao,'outros',p.outros,'imagem',p.imagem,'foto',p.foto,'situacao',p.situacao,'recado',p.recado) order by p.criado_em),'[]'::json)
      from public.cadastros_familia p where p.conta=f.user_id and p.situacao<>'aprovado')); end $$;

drop function public.k_minha_conta(text,text);
create or replace function public.k_minha_conta(nome text, whatsapp text, ga text default null, culto text default null) returns void language plpgsql security definer set search_path='' as $$
declare f public.contas_familia := app.fam(); w text := app.fone(whatsapp); c uuid; begin
  if length(trim(coalesce(nome,'')))<2 then raise exception 'Escreva o seu nome completo.'; end if;
  if w is null or w !~ '^[0-9]{10,13}$' then raise exception 'Confira o WhatsApp, com DDD.'; end if;
  for c in select v.crianca_id from public.responsaveis r join public.vinculos v on v.responsavel_id=r.id where r.user_id=f.user_id loop
    perform app.anota(c,'crianca',null,'Contato, mudado pela família',f.nome||', '||f.whatsapp,trim($1)||', '||w); end loop;
  update public.contas_familia x set nome=trim($1),whatsapp=w where x.user_id=f.user_id; update public.responsaveis r set nome=trim($1),whatsapp=w where r.user_id=f.user_id;
  if $3 is not null then update public.contas_familia x set ga=left(trim($3),80),culto=app.culto_ok($4) where x.user_id=f.user_id; update public.responsaveis r set ga=left(trim($3),80),culto=app.culto_ok($4) where r.user_id=f.user_id; end if; end $$;

create or replace function public.srv_convite(t text) returns json language sql stable security definer set search_path='' as $$
  select json_build_object('nome',coalesce(e.nome,f.nome,r.nome),'user',coalesce(e.user_id,c.conta),'email',coalesce(u.email,e.email),'familia',c.responsavel_id is not null,
      'filhos',case when c.responsavel_id is not null then (select json_agg(split_part(k.nome,' ',1) order by k.nascimento) from public.vinculos v join public.criancas k on k.id=v.crianca_id where v.responsavel_id=r.id and v.parentesco<>'autorizado' and k.ativa) end)
  from app.convites c left join public.equipe e on e.id=c.equipe_id left join public.contas_familia f on f.user_id=c.conta left join public.responsaveis r on r.id=c.responsavel_id left join auth.users u on u.id=coalesce(e.user_id,c.conta)
  where c.hash=sha256(t::bytea) and c.usado_em is null and c.expira_em>now() and (c.conta is not null or e.situacao='aprovado' or (r.id is not null and r.user_id is null)) $$;

create or replace function public.srv_agenda() returns json language sql stable security definer set search_path='' as $$ select json_build_object(
  'eventos',(select coalesce(json_agg(z),'[]') from (select v.id,v.titulo,v.ini,v.fim,to_char(v.h_ini,'HH24:MI') h_ini,to_char(v.h_fim,'HH24:MI') h_fim,v.local,v.obs,v.tipo,v.apagado or v.interno tira,v.mudou from public.eventos v where (v.sinc is null or v.sinc<v.mudou) and not (v.sinc is null and (v.apagado or v.interno)) order by v.ini limit 80) z),
  'gente',(select coalesce(json_agg(distinct lower(coalesce(nullif(q.email,''),u.email))),'[]') from public.equipe q left join auth.users u on u.id=q.user_id where q.situacao='aprovado' and coalesce(nullif(q.email,''),u.email) is not null)) $$;

create or replace function public.k_agenda(ano int) returns json language plpgsql stable security definer set search_path='' as $$ declare e public.equipe := app.eu(); m text; begin
  if $1 not between 2020 and 2100 then raise exception 'Escolha o ano.'; end if; select lower(coalesce(nullif(e.email,''),u.email)) into m from auth.users u where u.id=e.user_id;
  return json_build_object('eventos',(select coalesce(json_agg(json_build_object('id',v.id,'titulo',v.titulo,'tipo',v.tipo,'ini',v.ini,'fim',v.fim,'h_ini',to_char(v.h_ini,'HH24:MI'),'h_fim',to_char(v.h_fim,'HH24:MI'),'local',v.local,'obs',v.obs,'interno',v.interno,'serie',v.serie) order by v.ini,v.h_ini nulls first,v.titulo),'[]')
      from public.eventos v where not v.apagado and v.ini<make_date($1+1,1,1) and v.fim>=make_date($1,1,1) and (not v.interno or e.papel in ('admin','secretaria'))),
    'google',(select json_build_object('ligado',a.cal is not null,'cal',a.cal,'ultimo',a.ultimo,'email',m,'convidado',exists(select 1 from app.agenda_gente g where g.email=m and g.erro=''),'erro',case when e.papel='admin' then a.erro else '' end,
      'gente',case when e.papel in ('admin','secretaria') then (select count(*) from app.agenda_gente g where g.erro='') end,'falhou',case when e.papel in ('admin','secretaria') then (select coalesce(json_agg(g.email order by g.email),'[]') from app.agenda_gente g where g.erro<>'') end) from app.agenda a)); end $$;

-- quem pode chamar o quê
revoke all on all functions in schema app from public;
do $$ declare f record; begin
  for f in select p.oid::regprocedure s, p.proname n from pg_proc p where p.pronamespace='public'::regnamespace and (p.proname like 'k\_%' or p.proname like 'srv\_%') loop
    execute format('revoke all on function %s from public, anon, authenticated', f.s);
    if f.n like 'k\_%' then execute format('grant execute on function %s to authenticated', f.s); else execute format('grant execute on function %s to service_role', f.s); end if;
  end loop; end $$;
