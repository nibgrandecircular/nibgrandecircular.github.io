-- Apaga só as pessoas inventadas (sobrenome Exemplo).
delete from public.fotos where dono in (select id from public.criancas where nome like '% Exemplo' union select id from public.equipe where nome like '% Exemplo');
delete from public.historico where alvo in (select id from public.criancas where nome like '% Exemplo' union select id from public.equipe where nome like '% Exemplo');
delete from public.criancas where nome like '% Exemplo';
delete from public.responsaveis where nome like '% Exemplo';
delete from public.equipe where nome like '% Exemplo';
delete from public.sem_programacao;
delete from public.reunioes;
delete from app.qr_reuniao;
update app.ajustes set inicio_chamadas=(date_trunc('week', app.hoje())::date + 6);
