-- A família vê a meditação por 2 semanas (pedido de 26/12/2026). Depois ela continua guardada para a secretaria.
create or replace function public.k_minhas_meditacoes() returns json language plpgsql stable security definer set search_path='' as $$
declare f public.contas_familia := app.fam(); begin
  return (select coalesce(json_agg(json_build_object('id',m.id,'sala',m.sala_id,'semana',m.semana,'titulo',m.titulo,'arquivo',m.arquivo,'link',m.link,'baixou',exists(select 1 from public.meditacao_baixas b where b.meditacao_id=m.id and b.conta=f.user_id)) order by m.semana desc),'[]'::json)
    from public.meditacoes m where m.publicada_em is not null and m.semana>=app.hoje()-14 and app.familia_sala(f.user_id,m.sala_id)); end $$;
