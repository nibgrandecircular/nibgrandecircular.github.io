-- Apaga só as pessoas inventadas (sobrenome Exemplo).
delete from public.fotos where dono in (select id from public.criancas where nome like '% Exemplo' union select id from public.equipe where nome like '% Exemplo');
delete from public.historico where alvo in (select id from public.criancas where nome like '% Exemplo' union select id from public.equipe where nome like '% Exemplo');
delete from public.criancas where nome like '% Exemplo';
delete from public.responsaveis where nome like '% Exemplo';
delete from public.equipe where nome like '% Exemplo';
delete from public.sem_programacao;
delete from public.reunioes;
delete from app.qr_reuniao;
delete from app.qr_sala;
delete from app.qr_culto;
delete from public.top_fechados;
delete from public.visitantes;
delete from public.gabaritos;
delete from public.atividades where nome like '%exemplo%';
delete from auth.users where id in (select user_id from public.contas_familia where nome like '% Exemplo') and id not in (select user_id from public.equipe where user_id is not null);
delete from public.contas_familia where nome like '% Exemplo';
update app.ajustes set inicio_chamadas=(date_trunc('week', app.hoje())::date + 6);
