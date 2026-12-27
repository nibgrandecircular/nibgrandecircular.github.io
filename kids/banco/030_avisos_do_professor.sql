-- 030: três avisos a mais para o professor
create or replace function public.k_avisos() returns json language plpgsql stable security definer set search_path='' as $$
declare e public.equipe := app.eu(); begin
  return json_build_object('mudar',case when e.papel='professor' then 0 else (select count(*) from app.mudancas()) end,'trocas',(select count(*) from app.trocas_de(e) x where x.em>coalesce(e.viu_trocas,e.criado_em) and x.por is distinct from e.id),
    'visitas3',(select count(*) from public.visitantes v where app.pode_visita(e,case when e.papel='professor' then e.id end,v.sala_id) and app.visita_seguida(v.id)>=3 and (select max(x.dia) from public.visitas x where x.visitante_id=v.id)>=app.hoje()-13),'familias',(select count(*) from public.cadastros_familia p where p.situacao='pendente' and e.papel<>'professor'),'chamadas',(select count(*) from app.esperadas() x where x.fechada_em is null and (e.papel<>'professor' or x.professor_id=e.id)),
    'fora',case when e.papel='professor' then 0 else (select count(*) from app.fora() x where x.aceita is null) end,'desafio',(select d.id from public.desafios d where d.ligado order by d.ini desc limit 1),
    -- só para o professor: semana do Super Desafio sem registro, aniversário das crianças dele e o próximo compromisso
    'desafio_falta',case when e.papel='professor' then (select json_build_object('n',count(*),'s',max(z.s)) from (select d.id,least(d.semanas,(app.hoje()-d.ini)/7) s from public.desafios d where d.ligado and app.hoje()>=d.ini+7 and app.hoje()<=coalesce(d.resultado,d.ini+7*d.semanas+14)) z
        join public.criancas c on c.ativa and c.professor_id=e.id and app.sala(c) is not null left join public.desafio_semana w on w.desafio_id=z.id and w.crianca_id=c.id and w.semana=z.s where w.med is null) end,
    'niver',case when e.papel='professor' then (select coalesce(json_agg(json_build_object('id',c.id,'nome',c.nome,'dia',g::date) order by g,lower(c.nome)),'[]') from generate_series(app.hoje(),app.hoje()+6,interval '1 day') g join public.criancas c on c.ativa and c.professor_id=e.id and (to_char(c.nascimento,'MMDD')=to_char(g,'MMDD') or (to_char(c.nascimento,'MMDD')='0229' and to_char(g,'MMDD')='0228' and to_char(g+interval '1 day','MMDD')='0301'))) end,
    'prox',case when e.papel='professor' then (select json_build_object('titulo',v.titulo,'ini',v.ini,'fim',v.fim,'h_ini',to_char(v.h_ini,'HH24:MI'),'h_fim',to_char(v.h_fim,'HH24:MI'),'local',v.local) from public.eventos v where not v.apagado and not v.interno and v.fim>=app.hoje() and v.ini<=app.hoje()+14 order by v.ini,v.h_ini nulls first limit 1) end,
    'escala',(select coalesce(json_agg(json_build_object('id',s.id,'tipo',s.tipo,'dia',s.dia,'turno',s.turno,'vaga',s.vaga,'feito',s.feito_em is not null) order by s.dia),'[]') from public.escalas s where s.equipe_id=e.id and s.dia between app.hoje() and app.hoje()+8),'atencao',(select count(*) from json_array_elements(public.k_faltas()) j where (j->>'seguidas')::int>=2)); end $$;

-- quem pode chamar o quê
revoke all on all functions in schema app from public;
do $$ declare f record; begin
  for f in select p.oid::regprocedure s, p.proname n from pg_proc p where p.pronamespace='public'::regnamespace and (p.proname like 'k\_%' or p.proname like 'srv\_%') loop
    execute format('revoke all on function %s from public, anon, authenticated', f.s);
    if f.n like 'k\_%' then execute format('grant execute on function %s to authenticated', f.s); else execute format('grant execute on function %s to service_role', f.s); end if;
  end loop; end $$;
