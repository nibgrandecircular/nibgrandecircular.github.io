-- Pedido em 26/12/2026: o professor abre a ficha completa (família, telefones, alergias e foto), só para ler e só das crianças dele.
-- Cada abertura continua registrada no histórico. Os nomes de irmãos não aparecem para o professor.
create or replace function public.k_crianca(c uuid) returns json language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.eu(); r json; begin
  if e.papel='professor' and not exists(select 1 from public.criancas x where x.id=c and x.professor_id=e.id and x.ativa) then raise exception 'Você não tem permissão para isso.' using errcode='42501'; end if;
  select json_build_object('id',k.id,'nome',k.nome,'nascimento',k.nascimento,'turno',k.turno,'sala',app.sala(k),'sala_idade',app.sala_idade(k.nascimento,app.hoje()),
    'excecao',case when k.excecao_ano=date_part('year',app.hoje()) then json_build_object('sala',k.sala_excecao,'motivo',k.excecao_motivo) end,
    'professor',k.professor_id,'saude',k.saude,'ativa',k.ativa,'foto',(select imagem from public.fotos where dono=k.id),
    'termos',json_build_object('dados',app.termo(k.id,'dados'),'imagem',app.termo(k.id,'imagem'),'foto',app.termo(k.id,'foto')),
    'aceite',(select json_build_object('nome',t.responsavel_nome,'em',t.em,'versao',t.versao) from public.termos t where t.crianca_id=k.id and t.tipo='dados' order by t.em desc limit 1),
    'familia',(select coalesce(json_agg(json_build_object('id',p.id,'nome',p.nome,'whatsapp',p.whatsapp,'parentesco',v.parentesco,'descricao',v.descricao,'busca',v.pode_buscar,
        'irmaos',case when e.papel='professor' then '[]'::json else (select coalesce(json_agg(i.nome order by i.nome),'[]'::json) from public.vinculos w join public.criancas i on i.id=w.crianca_id where w.responsavel_id=p.id and i.id<>k.id) end) order by v.parentesco desc, p.nome),'[]'::json)
      from public.vinculos v join public.responsaveis p on p.id=v.responsavel_id where v.crianca_id=k.id)) into r from public.criancas k where k.id=c;
  if r is null then raise exception 'Cadastro não encontrado.'; end if;
  insert into public.historico(alvo,tipo,autor_id,acao) select c,'crianca',e.id,'viu'
    where not exists(select 1 from public.historico h where h.alvo=c and h.autor_id=e.id and h.acao='viu' and h.em > now()-interval '1 hour');
  return r; end $$;

-- a autorização de foto agora diz que o professor também vê: por isso, versão nova do termo
create or replace function app.versao_termo() returns text language sql immutable set search_path='' as $$ select 'rascunho-2' $$;
