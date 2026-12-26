import datetime
src=open('./teste.py').read();exec(src[:src.index("# tabelas fechadas")])
hoje=datetime.date.fromisoformat(su('select app.hoje()'));ult=hoje-datetime.timedelta((hoje.weekday()+1)%7);D=[str(ult-datetime.timedelta(7*k)) for k in(3,2,1)];prox=str(ult+datetime.timedelta(7));su(f"update app.ajustes set inicio_chamadas='{D[0]}'")
su("update public.equipe set manha=true where papel='professor'");su(f"update public.equipe set tarde=true where id='{E['prof2']}'")
for tb in('reunioes','presencas_equipe'):
    for r,u in(('anon',None),('authenticated',U['adm'])): t('aberta '+tb,'permission denied' in sql(f'select * from public.{tb}',u,r)[1])
J=lambda q,u:(lambda r:(json.loads(r[0]) if r[0] else None,r[1]))(sql('select public.'+q,U[u]))
R=lambda d,tn='manha':{x['nome']:x for x in J(f"k_reuniao('{d}','{tn}')",'sec')[0]['pessoas']}
t('professor não vê','permissão' in J(f"k_reuniao('{D[0]}','manha')",'prof')[1]);t('professor não gera QR','permissão' in sql(f"select public.k_qr_reuniao('{prox}','manha')",U['prof'])[1]);t('professor não marca','permissão' in sql(f"select public.k_marcar_reuniao('{D[0]}','manha','{E['prof']}','presente')",U['prof'])[1])
t('esperados manhã',set(R(D[0]))=={'Nome prof','Nome prof2'} and set(R(D[0],'tarde'))=={'Nome prof2'})
q,_=sql(f"select public.k_qr_reuniao('{prox}','manha')",U['sec']);q2=sql(f"select public.k_qr_reuniao('{prox}','manha')",U['adm'])[0];q3=sql(f"select public.k_qr_reuniao('{prox}','tarde')",U['adm'])[0];t('QR estável e diferente por horário',len(q)==32 and q==q2 and q3!=q);t('QR passado','já passou' in sql(f"select public.k_qr_reuniao('{D[0]}','manha')",U['adm'])[1])
C=lambda c,u='prof':J(f"k_chegada('{c}')",u);t('QR de outro dia','Leia no dia' in C(q)[1]);t('QR falso','não vale' in C('0'*32)[1]);t('sem login','permission denied' in sql(f"select public.k_chegada('{q}')",None,'anon')[1]);t('pendente','Entre de novo' in C(q,'pend')[1])
su(f"insert into app.qr_reuniao values('{D[1]}','manha','velho')");t('QR velho','não vale mais' in C('velho')[1])
# simula a hora: troca now() nas funções por um relógio de teste
def relogio(ts): 
    f=su("select pg_get_functiondef('public.k_chegada(text)'::regprocedure)");import re as r2
    su("set client_min_messages=error;create table if not exists app.rel(t timestamp)");su(f"truncate app.rel;insert into app.rel values('{ts}')")
    su(r2.sub(r"now\(\) at time zone 'America/Manaus'|\(now\(\) AT TIME ZONE 'America/Manaus'::text\)","(select t from app.rel)",f))
for h,r in(('05:59','cedo'),('08:01','já passou')): relogio(f'{prox} {h}');t('QR às '+h,r in C(q)[1])
for h,a in(('07:00:40',0),('07:01',1),('07:18',18),('06:40',0)): relogio(f'{prox} {h}');su('delete from public.presencas_equipe');t('chegou '+h,C(q)[0]['atraso']==a)
relogio(f'{prox} 07:30');t('ler de novo não muda a hora',C(q)[0]['chegou']=='06:40');t('tarde às 7h','cedo' in C(q3)[1])
su('delete from public.presencas_equipe')
Mk=lambda d,p,s,ch='',mo='',tn='manha',u='sec':sql(f"select public.k_marcar_reuniao('{d}','{tn}','{E[p]}','{s}','{ch}','{mo}','')",U[u])[1]
t('marca à mão',Mk(D[0],'prof','presente','07:05')=='' and R(D[0])['Nome prof']['atraso']==5);t('futuro','ainda não chegou' in Mk(prox,'prof','presente'))
r=sql(f"select public.k_encerrar_reuniao('{D[0]}','manha')",U['sec']);t('encerra e dá falta a quem não veio '+r[1],r[0]=='1' and R(D[0])['Nome prof2']['situacao']=='faltou');t('não encerra 2x','já foi' in sql(f"select public.k_encerrar_reuniao('{D[0]}','manha')",U['sec'])[1])
sql(f"select public.k_encerrar_reuniao('{D[1]}','manha')",U['sec']);t('faltas seguidas e no ano',R(D[1])['Nome prof2']['ano']['seguidas']==2 and R(D[1])['Nome prof']['ano']=={'faltas':1,'justificadas':0,'atrasos':1,'presentes':1,'seguidas':1})
t('justifica depois',Mk(D[1],'prof2','faltou',mo='doenca')=='' and R(D[1])['Nome prof2']['ano']['justificadas']==1);hh=json.loads(sql(f"select public.k_historico('{E['prof2']}')",U['adm'])[0]);t('histórico',any(k['depois']=='Faltou, com motivo' for k in hh))
sql(f"select public.k_sem_programacao('{D[1]}','manha',true)",U['adm']);t('sem programação não conta',R(D[0])['Nome prof2']['ano']['faltas']==1)
sql(f"select public.k_sem_programacao('{D[1]}','manha',false)",U['adm']);sql(f"select public.k_encerrar_reuniao('{D[2]}','manha')",U['sec']);a0=R(D[2])['Nome prof2']['ano'];Mk(D[2],'prof2','presente',tn='tarde');a1=R(D[2])['Nome prof2'];t('dois horários: ir a uma basta',a0['faltas']==3 and a1['ano']['faltas']==2 and a1['ano']['seguidas']==0 and a1['outra'])
t('horário que não é o dele também vale',Mk(D[2],'prof','presente',tn='tarde')=='' and 'Nome prof' in R(D[2],'tarde'));t('vê as próprias',len(J('k_minhas_reunioes()','prof')[0]['dias'])==4);x=json.loads(sql('select public.k_exportar()',U['adm'])[0]);t('exporta',len(x['presencas_equipe'])==8 and 'presencas' in x)
# simulação de sexta
t('todos participam',su('select bool_and(simulacao) from public.equipe')=='t');su('update public.equipe set simulacao=false')
sx=str(ult-datetime.timedelta(2));psx=str(hoje+datetime.timedelta((4-hoje.weekday())%7 or 7))
t('simulação só na sexta','sexta' in Mk(D[2],'prof','presente',tn='simulacao') and 'domingo' in Mk(sx,'prof','presente'));t('ninguém na lista',R(sx,'simulacao')=={})
t('professor não mexe na lista','permissão' in sql(f"select public.k_simula('{E['prof']}',true)",U['prof'])[1]);sql(f"select public.k_simula('{E['prof']}',true)",U['sec']);t('lista da simulação',set(R(sx,'simulacao'))=={'Nome prof'} and [x['nome'] for x in J('k_quem_simula()','adm')[0] if x['simulacao']]==['Nome prof'])
qs=sql(f"select public.k_qr_reuniao('{psx}','simulacao')",U['sec'])[0]
for h,a in(('19:30:50',0),('19:31',1)): relogio(f'{psx} {h}');su(f"delete from public.presencas_equipe where turno='simulacao'");t('simulação '+h,C(qs)[0]['atraso']==a)
t('fora da lista também registra',C(qs,'prof2')[0] is not None);relogio(f'{psx} 18:10');t('simulação cedo','18h30' in C(qs,'sec')[1]);relogio(f'{psx} 20:31');t('simulação tarde demais','já passou' in C(qs,'sec')[1])
af=R(D[0])['Nome prof']['ano']['faltas'];r=sql(f"select public.k_encerrar_reuniao('{sx}','simulacao')",U['sec']);t('encerra simulação',r[0]=='1' and R(sx,'simulacao')['Nome prof']['ano']['faltas']==1 and R(D[0])['Nome prof']['ano']['faltas']==af);t('conta separada',J('k_minhas_reunioes()','prof')[0]['ano_simulacao']['faltas']==1)
print(ok,'certos,',ruim,'falhas')
