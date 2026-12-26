-- Registros inventados (só crianças "Exemplo"), para a tela de Tops ter o que mostrar com a média 9. Depende de exemplo_presenca.sql.
do $$ declare k record; d record; i int; m int; v int; begin
  for k in select c.id,c.nome,s.versiculos vq,s.programa,c.professor_id p from public.criancas c join public.salas s on s.id=app.sala(c) where c.nome like '% Exemplo' and c.ativa and exists(select 1 from public.presencas x where x.crianca_id=c.id) loop i := 0;
    if k.nome in ('Alice Exemplo','Lucas Exemplo','Manuela Exemplo','Davi Lucas Exemplo','Laura Exemplo') then update public.presencas x set situacao='presente',chegou=null,motivo='',obs='' where x.crianca_id=k.id; end if;
    for d in select z.dia,z.veio from app.dias z where z.crianca_id=k.id order by z.dia loop i := i+1;
      if k.nome in ('Alice Exemplo','Lucas Exemplo','Manuela Exemplo','Davi Lucas Exemplo','Laura Exemplo','Pedro Exemplo') then m := case when i%4=0 and k.programa<>'Nova Baby' then 2 else 3 end; v := k.vq; else m := case when k.programa='Nova Baby' then 3 when i%3=0 then 1 else 2 end; v := greatest(k.vq-1,0); end if;
      if d.veio then
        insert into public.registros values(k.id,d.dia,m,case when k.vq>0 then v end,k.p) on conflict on constraint registros_pkey do update set meditacao=excluded.meditacao,versiculos=excluded.versiculos;
        if m>=2 and i%5<>0 then insert into public.cultos values(k.id,d.dia,true,null) on conflict on constraint cultos_pkey do nothing; end if; end if; end loop; end loop;
  update public.criancas c set atipica=true,atipica_desc='Autismo, nível 1. Se assusta com barulho alto.' where c.nome='Pedro Exemplo'; end $$;
-- professores: meditação, versículo e culto nos domingos em que vieram, e uma matéria do Senib
insert into public.registros_equipe(equipe_id,dia,meditacao,versiculo,culto) select p.equipe_id,p.dia,(ascii(q.nome)+extract(day from p.dia)::int)%5<>0 or q.nome like 'Davi%',(ascii(q.nome)+extract(day from p.dia)::int)%4<>0 or q.nome like 'Davi%',(ascii(q.nome)+extract(day from p.dia)::int)%3<>0 or q.nome like 'Davi%'
  from (select equipe_id,dia from public.presencas_equipe where situacao='presente' and extract(dow from dia)=0 group by 1,2) p join public.equipe q on q.id=p.equipe_id where q.nome like '% Exemplo' on conflict on constraint registros_equipe_pkey do nothing;
do $$ declare a uuid; begin if not exists(select 1 from public.atividades where nome='Senib, matéria de exemplo') then insert into public.atividades(tipo,nome,dia) values('senib','Senib, matéria de exemplo',app.hoje()-20) returning id into a;
  insert into public.participacoes(atividade_id,equipe_id,foi,nota) select a,q.id,true,8+(ascii(q.nome)%5)*0.5 from public.equipe q where q.nome like '% Exemplo' and q.situacao='aprovado'; end if; end $$;
