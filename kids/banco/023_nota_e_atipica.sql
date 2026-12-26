-- 023: nota de 0 a 10 por domingo, com o culto familiar; média 9 (7 para criança atípica); versículos por sala; criança atípica no cadastro

-- criança atípica: dado de saúde, coberto pela autorização do responsável
alter table public.criancas add column atipica boolean not null default false, add column atipica_desc text not null default '' check (length(atipica_desc)<=500);
alter table public.cadastros_familia add column atipica boolean not null default false, add column atipica_desc text not null default '' check (length(atipica_desc)<=500);
create function app.atip_txt(s boolean, d text) returns text language sql immutable set search_path='' as $$ select case when s then 'Sim'||case when d<>'' then ': '||d else '' end else 'Não' end $$;
create or replace function app.versao_termo() returns text language sql immutable set search_path='' as $$ select 'rascunho-4' $$;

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

create or replace function public.k_crianca(c uuid) returns json language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.eu(); r json; begin
  if e.papel='professor' and not exists(select 1 from public.criancas x where x.id=c and x.professor_id=e.id and x.ativa) then raise exception 'Você não tem permissão para isso.' using errcode='42501'; end if;
  select json_build_object('id',k.id,'nome',k.nome,'nascimento',k.nascimento,'turno',k.turno,'sala',app.sala(k),'sala_idade',app.sala_idade(k.nascimento,app.hoje()),
    'excecao',case when k.excecao_ano=date_part('year',app.hoje()) then json_build_object('sala',k.sala_excecao,'motivo',k.excecao_motivo) end,
    'professor',k.professor_id,'saude',k.saude,'atipica',k.atipica,'atipica_desc',k.atipica_desc,'ativa',k.ativa,'foto',(select imagem from public.fotos where dono=k.id),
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

create or replace function public.k_criancas() returns json language plpgsql stable security definer set search_path='' as $$
declare e public.equipe := app.eu(); begin
  return (select coalesce(json_agg(json_build_object('id',c.id,'nome',c.nome,'nascimento',c.nascimento,'turno',c.turno,'sala',app.sala(c),'excecao',c.excecao_ano = date_part('year',app.hoje()),
      'professor',c.professor_id,'saude',c.saude,'atipica',c.atipica,'ativa',c.ativa,'imagem',app.termo(c.id,'imagem'),
      'falta',case when e.papel='professor' then null else array_remove(array[
        case when not exists(select 1 from public.vinculos v join public.responsaveis r on r.id=v.responsavel_id where v.crianca_id=c.id and v.parentesco<>'autorizado' and r.whatsapp is not null) then 'contato' end,
        case when c.professor_id is null then 'professor' end, case when app.sala(c) is null then 'sala' end],null) end) order by lower(c.nome)),'[]'::json)
    from public.criancas c where e.papel in ('admin','secretaria') or (c.professor_id = e.id and c.ativa)); end $$;

create or replace function public.k_pedir(d json) returns uuid language plpgsql security definer set search_path='' as $$
declare f public.contas_familia := app.fam(); i uuid := nullif(d->>'id','')::uuid; n date := nullif(d->>'nascimento','')::date; o jsonb := '[]'; x json; at boolean := coalesce((d->>'atipica')::boolean,false); ad text := case when coalesce((d->>'atipica')::boolean,false) then trim(coalesce(d->>'atipica_desc','')) else '' end; begin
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
    insert into public.cadastros_familia(atipica,atipica_desc,conta,parentesco,descricao,nome,nascimento,turno,saude,outros,imagem,foto,versao) values(at,ad,f.user_id,d->>'parentesco',left(trim(coalesce(d->>'descricao','')),60),trim(d->>'nome'),n,d->>'turno',trim(coalesce(d->>'saude','')),o,coalesce((d->>'imagem')::boolean,false),coalesce((d->>'foto')::boolean,false),app.versao_termo()) returning id into i;
  else
    update public.cadastros_familia p set atipica=at,atipica_desc=ad,parentesco=d->>'parentesco',descricao=left(trim(coalesce(d->>'descricao','')),60),nome=trim(d->>'nome'),nascimento=n,turno=d->>'turno',saude=trim(coalesce(d->>'saude','')),outros=o,imagem=coalesce((d->>'imagem')::boolean,false),foto=coalesce((d->>'foto')::boolean,false),versao=app.versao_termo(),aceito_em=now(),situacao='pendente'
      where p.id=i and p.conta=f.user_id and p.situacao in ('pendente','ajuste');
    if not found then raise exception 'Este pedido já foi respondido.'; end if; end if; return i; end $$;

drop function public.k_familia_mudar(uuid,text,boolean,boolean);
create or replace function public.k_familia_mudar(c uuid, saude text, imagem boolean, foto boolean, atipica boolean default null, atipica_desc text default null) returns void language plpgsql security definer set search_path='' as $$
declare f public.contas_familia := app.fam(); k public.criancas; t text; v boolean; ad text := case when $5 then trim(coalesce($6,'')) else '' end; begin
  if not app.meu_filho(f.user_id,c) then raise exception 'Você não tem permissão para isso.' using errcode='42501'; end if;
  if length(coalesce(saude,''))>500 then raise exception 'O texto de saúde ficou grande demais.'; end if;
  select * into k from public.criancas x where x.id=c for update;
  perform app.anota(c,'crianca',null,'Alergia ou remédio, mudado por '||f.nome,k.saude,trim(coalesce($2,''))); update public.criancas x set saude=trim(coalesce($2,'')) where x.id=c;
  if length(ad)>500 then raise exception 'O texto sobre a criança atípica ficou grande demais.'; end if;
  if $5 is not null then perform app.anota(c,'crianca',null,'Criança atípica, mudado por '||f.nome,app.atip_txt(k.atipica,k.atipica_desc),app.atip_txt($5,ad)); update public.criancas x set atipica=$5,atipica_desc=ad where x.id=c; end if;
  foreach t in array array['imagem','foto'] loop v := coalesce(case t when 'imagem' then $3 else $4 end,false);
    if app.termo(c,t) is distinct from v then
      perform app.anota(c,'crianca',null,case t when 'imagem' then 'Uso de imagem' else 'Foto no cadastro' end||', mudado por '||f.nome,case when v then 'Não autorizado' else 'Autorizado' end,case when v then 'Autorizado' else 'Não autorizado' end);
      insert into public.termos(crianca_id,tipo,aceito,versao,responsavel_nome,em) values(c,t,v,app.versao_termo(),f.nome,clock_timestamp()); end if; end loop;
  if not app.termo(c,'foto') then delete from public.fotos where dono=c; end if; end $$;

create or replace function public.k_pedidos() returns json language plpgsql stable security definer set search_path='' as $$
begin perform app.exige('admin','secretaria');
  return json_build_object('link',(select json_build_object('codigo',c.codigo,'aberto',c.aberto) from app.cadastro c),
   'pedidos',(select coalesce(json_agg(json_build_object('id',p.id,'situacao',p.situacao,'recado',p.recado,'em',p.criado_em,'quem',f.nome,'whatsapp',f.whatsapp,'conta',f.user_id,'equipe',exists(select 1 from public.equipe q where q.user_id=f.user_id),'filhos',(select coalesce(json_agg(k.nome),'[]'::json) from public.criancas k where app.meu_filho(f.user_id,k.id)),
      'parentesco',p.parentesco,'descricao',p.descricao,'nome',p.nome,'nascimento',p.nascimento,'sala',app.sala_idade(p.nascimento,app.hoje()),'turno',p.turno,'saude',p.saude,'atipica',p.atipica,'atipica_desc',p.atipica_desc,'outros',p.outros,'imagem',p.imagem,'foto',p.foto,'parecidas',app.parecidas(p),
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
    insert into public.criancas(atipica,atipica_desc,nome,nascimento,turno,saude) values(p.atipica,p.atipica_desc,p.nome,p.nascimento,p.turno,p.saude) returning id into c; insert into public.historico(alvo,tipo,autor_id,acao) values(c,'crianca',e.id,'criou');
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
  return json_build_object('nome',f.nome,'whatsapp',f.whatsapp,'hoje',app.hoje(),'inicio',(select inicio_chamadas from app.ajustes),'termo',app.versao_termo(),'salas',(select json_agg(s order by s.ordem) from public.salas s),
    'criancas',(select coalesce(json_agg(json_build_object('id',k.id,'nome',k.nome,'nascimento',k.nascimento,'turno',k.turno,'sala',app.sala(k),'saude',k.saude,'atipica',k.atipica,'atipica_desc',k.atipica_desc,'imagem',app.termo(k.id,'imagem'),'autoriza_foto',app.termo(k.id,'foto'),
        'professor',(select split_part(q.nome,' ',1) from public.equipe q where q.id=k.professor_id),
        'avisos',(select coalesce(json_agg(json_build_object('dia',v.dia,'veio',v.veio,'motivo',v.motivo,'obs',v.obs,'quem',v.quem) order by v.dia),'[]'::json) from public.avisos_falta v where v.crianca_id=k.id and v.dia>=app.hoje()-90),'chegadas',(select coalesce(json_agg(z.dia),'[]'::json) from public.chegadas z where z.crianca_id=k.id and z.dia>=app.hoje()-90),'diverge',(select coalesce(json_agg(v.dia),'[]'::json) from app.divergencias() v where v.crianca_id=k.id),
        'sem',(select coalesce(json_agg(s.dia),'[]'::json) from public.sem_programacao s where s.turno=k.turno and s.dia>=app.hoje()-90),
        'dias',(select coalesce(json_agg(json_build_object('dia',d.dia,'veio',d.veio,'atraso',d.atraso) order by d.dia desc),'[]'::json) from (select * from app.dias z where z.crianca_id=k.id order by z.dia desc limit 12) d)) order by k.nascimento),'[]'::json)
      from public.criancas k where app.meu_filho(f.user_id,k.id)),
    'pedidos',(select coalesce(json_agg(json_build_object('id',p.id,'nome',p.nome,'nascimento',p.nascimento,'turno',p.turno,'saude',p.saude,'atipica',p.atipica,'atipica_desc',p.atipica_desc,'parentesco',p.parentesco,'descricao',p.descricao,'outros',p.outros,'imagem',p.imagem,'foto',p.foto,'situacao',p.situacao,'recado',p.recado) order by p.criado_em),'[]'::json)
      from public.cadastros_familia p where p.conta=f.user_id and p.situacao<>'aprovado')); end $$;

-- quantos versículos cada sala fala por domingo
alter table public.salas add column versiculos smallint not null default 0 check (versiculos between 0 and 10);
update public.salas s set versiculos=case s.id when 'verde' then 1 when 'azul' then 2 when 'amarela' then 3 when 'vermelha' then 4 when 'laranja' then 5 else 0 end where s.id<>'';

-- pontos: cada item vale o máximo dele num domingo perfeito, e o domingo soma 10
drop function app.regra_txt(public.top_regras); drop function app.top_conta(int,int);
alter table public.top_regras drop constraint top_regras_modo_check, drop column modo, drop column versiculos_dia;
alter table public.top_regras alter column presenca type numeric(6,2),alter column atraso type numeric(6,2),alter column justificada type numeric(6,2),alter column med_regular type numeric(6,2),alter column med_bom type numeric(6,2),alter column med_otimo type numeric(6,2),alter column versiculo type numeric(6,2),alter column culto type numeric(6,2),alter column valor type numeric(6,2),
  add column pontualidade numeric(6,2) not null default 2, add column valor_atipica numeric(6,2) not null default 7, add column exata boolean not null default false;
update public.top_regras r set presenca=2,pontualidade=2,atraso=1,justificada=0,med_regular=1.2,med_bom=1.6,med_otimo=2,versiculo=2,culto=2,valor=9,valor_atipica=7 where r.programa<>'Nova Baby';
update public.top_regras r set presenca=2.5,pontualidade=2.5,atraso=1,justificada=0,med_regular=0,med_bom=0,med_otimo=2.5,versiculo=0,culto=2.5,valor=9,valor_atipica=7 where r.programa='Nova Baby';

-- meditação, versículo e culto só contam nos domingos em que houve registro deles; falta não soma nada
create function app.top_conta(a int, t int) returns table(id uuid, nome text, sala text, programa text, dados jsonb, nota numeric, top boolean) language sql stable security definer set search_path='' as $$
  with per as (select ini,fim from app.periodo(a,t)),
  b as (select c.id,c.nome,c.professor_id,c.atipica,s.id sala,s.programa,s.versiculos vq,r.presenca,r.pontualidade,r.atraso,r.justificada,r.med_regular,r.med_bom,r.med_otimo,case when s.versiculos>0 then r.versiculo else 0 end versiculo,r.culto,r.minimo,r.exata,case when c.atipica then r.valor_atipica else r.valor end lim
    from public.criancas c join public.salas s on s.id=app.sala(c) join public.top_regras r on r.programa=s.programa where c.ativa),
  ap as (select s.programa,g.dia,bool_or(g.meditacao is not null) m,bool_or(g.versiculos is not null) v from public.registros g join public.criancas c on c.id=g.crianca_id join public.salas s on s.id=app.sala(c),per where g.dia>=per.ini and g.dia<per.fim group by 1,2),
  cp as (select distinct u.dia from public.cultos u,per where u.dia>=per.ini and u.dia<per.fim),
  p as (select b.*,d.*,coalesce(g.m0,0) m0,coalesce(g.m1,0) m1,coalesce(g.m2,0) m2,coalesce(g.m3,0) m3,coalesce(g.v,0) v,u.cul from b
    cross join lateral (select count(*) nd,count(*) filter (where d.veio) pres,count(*) filter (where d.veio and d.atraso>0) atr,count(*) filter (where not d.veio and d.motivo='') fal,count(*) filter (where not d.veio and d.motivo<>'') jus,
        count(*) filter (where ap.m) nm,count(*) filter (where ap.v) nv,count(*) filter (where cp.dia is not null) nc from per,app.dias d left join ap on ap.programa=b.programa and ap.dia=d.dia left join cp on cp.dia=d.dia where d.crianca_id=b.id and d.dia>=per.ini and d.dia<per.fim) d
    cross join lateral (select count(*) filter (where g.meditacao=0) m0,count(*) filter (where g.meditacao=1) m1,count(*) filter (where g.meditacao=2) m2,count(*) filter (where g.meditacao=3) m3,sum(least(g.versiculos,b.vq)) v from public.registros g,per where g.crianca_id=b.id and g.dia>=per.ini and g.dia<per.fim) g
    cross join lateral (select count(*) cul from public.cultos u,per where u.crianca_id=b.id and u.dia>=per.ini and u.dia<per.fim) u),
  s as (select p.*,pres*presenca+pres*pontualidade-atr*least(atraso,pontualidade)+jus*justificada+m1*med_regular+m2*med_bom+m3*med_otimo+case when vq>0 then v*versiculo/vq else 0 end+least(cul,nc)*culto pts,nd*(presenca+pontualidade)+nm*med_otimo+nv*versiculo+nc*culto maxi from p),
  o as (select s.*,case when maxi>0 then least(10,round(10*pts/maxi,2)) else 0 end nt from s)
  select o.id,o.nome,o.sala,o.programa,jsonb_build_object('pres',pres,'atr',atr,'fal',fal,'jus',jus,'m0',m0,'m1',m1,'m2',m2,'m3',m3,'v',v,'cul',cul,'nd',nd,'nm',nm,'nv',nv,'nc',nc,'vq',vq,'lim',lim,'pts',round(pts,2),'max',round(maxi,2),'professor',(select q.nome from public.equipe q where q.id=o.professor_id)),nt,nd>=minimo and nt>0 and (nt>lim or (exata and nt=lim)) from o $$;

create or replace function public.k_tops(ano int, tri int) returns json language plpgsql stable security definer set search_path='' as $$
declare f public.top_fechados; begin perform app.exige('admin','secretaria');
  if $1 not between 2020 and 2100 or $2 not between 1 and 4 then raise exception 'Escolha o trimestre.'; end if;
  select * into f from public.top_fechados x where x.ano=$1 and x.tri=$2;
  return json_build_object('periodos',(select json_agg(json_build_object('tri',g,'ini',p.ini,'fim',p.fim-1) order by g) from generate_series(1,4) g, app.periodo($1,g) p where p.ini is not null),'abertos',(select coalesce(json_agg(g order by g),'[]') from generate_series(1,$2-1) g, app.periodo($1,g) p where p.fim<=app.hoje() and not exists(select 1 from public.top_fechados x where x.ano=$1 and x.tri=g) and exists(select 1 from app.dias d where d.dia>=p.ini and d.dia<p.fim)),'fechado',case when f.ano is not null then json_build_object('em',f.em,'por',(select nome from public.equipe where id=f.por)) end,'regras',case when f.ano is not null then f.regras::json else (select json_agg(r) from public.top_regras r) end,'terminou',(select p.fim from app.periodo($1,$2) p)<=app.hoje(),
    'criancas',case when f.ano is not null then (select coalesce(json_agg(r.dados||jsonb_build_object('id',r.crianca_id,'imagem',app.termo(r.crianca_id,'imagem')) order by (r.dados->>'nota')::numeric desc),'[]') from public.top_resultados r where r.ano=$1 and r.tri=$2)
      else (select coalesce(json_agg(c.dados||jsonb_build_object('id',c.id,'nome',c.nome,'sala',c.sala,'programa',c.programa,'nota',c.nota,'top',c.top,'imagem',app.termo(c.id,'imagem')) order by c.nota desc,lower(c.nome)),'[]') from app.top_conta($1,$2) c) end,
    'medalhas',(select coalesce(json_agg(json_build_object('id',r.crianca_id,'tri',r.tri)),'[]') from public.top_resultados r where r.ano=$1 and (r.dados->>'top')::boolean)); end $$;

create function app.regra_txt(r public.top_regras) returns text language sql stable set search_path='' as $$ select format('presença %s, pontualidade %s, atraso -%s, falta com motivo %s, meditação %s/%s/%s, versículos %s (por domingo: %s), culto %s, top: %s de %s, atípica %s, mínimo de %s domingos',
  r.presenca,r.pontualidade,r.atraso,r.justificada,r.med_regular,r.med_bom,r.med_otimo,r.versiculo,(select string_agg(s.versiculos::text,'/' order by s.ordem) from public.salas s where s.programa=r.programa),r.culto,case when r.exata then 'a partir' else 'acima' end,r.valor,r.valor_atipica,r.minimo) $$;
create or replace function public.k_top_regras(d json) returns void language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.exige('admin','secretaria'); a public.top_regras; n public.top_regras; antes text; begin
  select * into a from public.top_regras r where r.programa=d->>'programa' for update; if a.programa is null then raise exception 'Programação não encontrada.'; end if;
  antes := app.regra_txt(a); n := json_populate_record(a,d);
  if num_nulls(n.presenca,n.pontualidade,n.atraso,n.justificada,n.med_regular,n.med_bom,n.med_otimo,n.versiculo,n.culto,n.valor,n.valor_atipica,n.minimo,n.exata)>0 or least(n.presenca,n.pontualidade,n.atraso,n.justificada,n.med_regular,n.med_bom,n.med_otimo,n.versiculo,n.culto)<0 or greatest(n.presenca,n.pontualidade,n.atraso,n.justificada,n.med_regular,n.med_bom,n.med_otimo,n.versiculo,n.culto)>10 then raise exception 'Use pontos de 0 a 10.'; end if;
  if abs(n.presenca+n.pontualidade+n.med_otimo+n.versiculo+n.culto-10)>0.02 then raise exception 'O domingo perfeito precisa somar 10. Agora soma %.', replace(trim_scale(n.presenca+n.pontualidade+n.med_otimo+n.versiculo+n.culto)::text,'.',','); end if;
  if n.atraso>n.pontualidade then raise exception 'O atraso não pode tirar mais do que vale a pontualidade.'; end if;
  if n.justificada>n.presenca or greatest(n.med_regular,n.med_bom)>n.med_otimo then raise exception 'Confira os pontos: o melhor resultado precisa valer mais.'; end if;
  if n.valor not between 0.1 and 10 or n.valor_atipica not between 0.1 and 10 or n.minimo not between 1 and 20 then raise exception 'Confira quem é top: a média vai de 0,1 a 10.'; end if;
  if exists(select 1 from json_each_text(coalesce(d->'versiculos','{}'::json)) x where x.value !~ '^([1-9]|10)$') then raise exception 'Os versículos por domingo vão de 1 a 10.'; end if;
  update public.salas s set versiculos=x.value::int from json_each_text(coalesce(d->'versiculos','{}'::json)) x where s.id=x.key and s.programa=a.programa and s.id<>'baby';
  update public.top_regras r set presenca=n.presenca,pontualidade=n.pontualidade,atraso=n.atraso,justificada=n.justificada,med_regular=n.med_regular,med_bom=n.med_bom,med_otimo=n.med_otimo,versiculo=n.versiculo,culto=n.culto,valor=n.valor,valor_atipica=n.valor_atipica,exata=n.exata,minimo=n.minimo where r.programa=a.programa;
  perform app.anota(e.id,'equipe',e.id,'Regras dos tops, '||a.programa,antes,app.regra_txt(n)); end $$;
create or replace function public.k_top_fechar(ano int, tri int, fechar boolean) returns void language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.exige('admin','secretaria'); begin
  if (select p.ini from app.periodo($1,$2) p) is null then raise exception 'Este trimestre não existe neste ano.'; end if;
  if $3 then
    if (select p.fim from app.periodo($1,$2) p)>app.hoje() then raise exception 'Este trimestre ainda não terminou.'; end if;
    insert into public.top_fechados(ano,tri,por,regras) select $1,$2,e.id,jsonb_agg(r) from public.top_regras r on conflict on constraint top_fechados_pkey do nothing; if not found then raise exception 'Este trimestre já está fechado.'; end if;
    insert into public.top_resultados select $1,$2,c.id,c.dados||jsonb_build_object('nome',c.nome,'sala',c.sala,'programa',c.programa,'nota',c.nota,'top',c.top) from app.top_conta($1,$2) c;
  else delete from public.top_fechados f where f.ano=$1 and f.tri=$2; if not found then return; end if; end if;
  perform app.anota(e.id,'equipe',e.id,'Tops, '||$2||'º trimestre de '||$1,case when $3 then 'Aberto' else 'Fechado' end,case when $3 then 'Fechado' else 'Aberto' end); end $$;

-- quem pode chamar o quê
revoke all on all functions in schema app from public;
do $$ declare f record; begin
  for f in select p.oid::regprocedure s, p.proname n from pg_proc p where p.pronamespace='public'::regnamespace and (p.proname like 'k\_%' or p.proname like 'srv\_%') loop
    execute format('revoke all on function %s from public, anon, authenticated', f.s);
    if f.n like 'k\_%' then execute format('grant execute on function %s to authenticated', f.s); else execute format('grant execute on function %s to service_role', f.s); end if;
  end loop; end $$;
