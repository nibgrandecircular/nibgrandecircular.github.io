-- Agendamento dos avisos: a cada 5 minutos o banco chama a função do servidor. Rode depois do 006 e de criar a função "avisos".
create extension if not exists pg_net;
create extension if not exists pg_cron;
select cron.schedule('avisos-escalas', '*/5 * * * *', 'select app.dispara()');
select cron.schedule('limpa-registros', '30 7 * * *', $$delete from cron.job_run_details where end_time < now() - interval '3 days'$$);
