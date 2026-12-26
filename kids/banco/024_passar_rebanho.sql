-- 024: professor saiu ou trocou: passa todas as crianças dele de uma vez, com histórico, e tira o acesso no mesmo passo
create function public.k_passar(de uuid, para uuid default null, sair boolean default false) returns int language plpgsql security definer set search_path='' as $$
declare e public.equipe := app.exige('admin','secretaria'); a public.equipe; n public.equipe; k record; q int := 0; begin
  if $3 and e.papel<>'admin' then raise exception 'Só o administrador tira o acesso.' using errcode='42501'; end if;
  select * into a from public.equipe x where x.id=$1 for update; if a.id is null then raise exception 'Cadastro não encontrado.'; end if;
  if $2 is null and not $3 then raise exception 'Escolha quem vai ficar com as crianças.'; end if;
  if $2=$1 then raise exception 'Escolha outra pessoa.'; end if;
  if $2 is not null then select * into n from public.equipe x where x.id=$2 and x.situacao='aprovado'; if n.id is null then raise exception 'Esta pessoa ainda não foi aprovada.'; end if; end if;
  for k in select c.id from public.criancas c where c.professor_id=$1 for update loop
    perform app.anota(k.id,'crianca',e.id,'Professor',a.nome,n.nome); update public.criancas c set professor_id=n.id where c.id=k.id; q := q+1; end loop;
  if q>0 then perform app.anota(a.id,'equipe',e.id,'Crianças',q::text,coalesce('Passadas para '||n.nome,'Sem professor')); if n.id is not null then perform app.anota(n.id,'equipe',e.id,'Crianças',null,'Recebeu '||q||' de '||a.nome); end if; end if;
  if $3 then perform public.k_situacao($1,'inativo'); end if; return q; end $$;

-- régua do manual da secretaria: a questão também pode estar meio certa ou incompleta (vale meio erro)
create or replace function public.k_corrigir(c uuid, dia date, meditacao int, marcas json default null) returns void language plpgsql security definer set search_path='' as $$ declare e public.equipe := app.exige('admin','secretaria'); m jsonb := ($4->'lista')::jsonb; begin
  perform public.k_registrar($1,$2,$3,(select r.versiculos from public.registros r where r.crianca_id=$1 and r.dia=$2));
  if m is null or $3 is null then delete from public.correcoes k where k.crianca_id=$1 and k.dia=$2;
  else if jsonb_typeof(m)<>'array' or jsonb_array_length(m)>120 or exists(select 1 from jsonb_array_elements_text(m) x where x not in ('c','m','e','b')) then raise exception 'Confira a correção.'; end if;
    insert into public.correcoes values($1,$2,m,now(),e.id) on conflict on constraint correcoes_pkey do update set marcas=excluded.marcas,em=now(),por=excluded.por; end if; end $$;

-- quem pode chamar o quê
revoke all on all functions in schema app from public;
do $$ declare f record; begin
  for f in select p.oid::regprocedure s, p.proname n from pg_proc p where p.pronamespace='public'::regnamespace and (p.proname like 'k\_%' or p.proname like 'srv\_%') loop
    execute format('revoke all on function %s from public, anon, authenticated', f.s);
    if f.n like 'k\_%' then execute format('grant execute on function %s to authenticated', f.s); else execute format('grant execute on function %s to service_role', f.s); end if;
  end loop; end $$;
