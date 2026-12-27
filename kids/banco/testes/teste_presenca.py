import re,datetime
src=open('./teste.py').read();exec(src[:src.index("# tabelas fechadas")])
for tb in('sem_programacao','chamadas','presencas','acompanhamentos'):
    for r,u in(('anon',None),('authenticated',U['adm'])): t('tabela aberta '+tb,'permission denied' in sql(f'select * from public.{tb}',u,r)[1])
for f in("k_faltas()","k_avisos()","k_minhas_chamadas()","k_presenca('2026-01-04','manha')"): t('anon '+f,'permission denied' in sql('select public.'+f,None,'anon')[1])
hoje=datetime.date.fromisoformat(su('select app.hoje()'));D=[hoje-datetime.timedelta((hoje.weekday()+1)%7+7*k) for k in range(4,-1,-1)]
if D[-1]==hoje: D=[d-datetime.timedelta(7) for d in D]
D=[str(d) for d in D]
su(f"update app.ajustes set inicio_chamadas='{D[0]}'")
def nova(n,p,nasc,turno='manha'): 
    c,e=crianca(U['adm'],nome=n,nasc=nasc,prof=E[p],turno=turno);assert c,e;return c
ano=hoje.year;V=f'{ano-8}-01-10';A=f'{ano-4}-01-10'
a,b,c=nova('Ana Exemplo','prof',V),nova('Bia Exemplo','prof',V),nova('Caio Exemplo','prof2',A);x=nova('Vitor Exemplo','prof2',V,'tarde')
su(f"update public.criancas set professor_desde='{D[0]}'")
J=lambda q,u:(lambda r:(json.loads(r[0]) if r[0] else None,r[1]))(sql('select public.'+q,U[u]))
M=lambda u,d,c,s,tn='manha',pr=None,ch='null',mo='',ob='':sql(f"select public.k_marcar('{d}','{tn}',{repr(E[pr]) if pr else 'null'},'{c}','{s}',{ch},'{mo}','{ob}')",U[u])[1]
F=lambda u,d,f=True,tn='manha',pr=None:sql(f"select public.k_fechar('{d}','{tn}',{repr(E[pr]) if pr else 'null'},{f})",U[u])[1]
falta=lambda n,u='adm':next((k for k in J('k_faltas()',u)[0] if k['nome']==n),None)
q,_=J('k_minhas_chamadas()','prof');t('5 domingos pendentes',len(q)>=5 and not any(k['fechada'] for k in q) and q[0]['total']==2)
t('sábado não','domingo' in M('prof',str(datetime.date.fromisoformat(D[0])-datetime.timedelta(1)),a,'presente'));t('futuro não','ainda não chegou' in M('prof',str(datetime.date.fromisoformat(D[4])+datetime.timedelta(14)),a,'presente'))
zz=M('prof',D[0],a,'presente');print(zz)
t('marca '+D[0],M('prof',D[0],a,'presente')=='');t('fora do dia não inventa hora',su(f"select chegou is null and atraso=0 from public.presencas where crianca_id='{a}'")=='t')
t('não fecha faltando','Falta marcar 1' in F('prof',D[0]));t('falta aberta não conta',M('prof',D[0],b,'faltou',mo='doenca')=='' and falta('Bia Exemplo') is None)
t('fecha',F('prof',D[0])=='' and falta('Bia Exemplo')['seguidas']==1 and falta('Bia Exemplo')['justificadas']==1)
t('fechada não muda','Reabra' in M('prof',D[0],b,'presente'));t('reabre',F('prof',D[0],False)=='' and falta('Bia Exemplo') is None);t('corrige',M('prof',D[0],b,'presente')=='' and F('prof',D[0])=='')
hh=json.loads(sql(f"select public.k_historico('{b}')",U['adm'])[0]);t('correção no histórico',any(k['campo'] and k['campo'].startswith('Presença') and k['antes']=='Faltou, com motivo' and k['depois']=='Presente' for k in hh))
hh=json.loads(sql(f"select public.k_historico('{E['prof']}')",U['adm'])[0]);t('reabertura no histórico',any(k['depois']=='Reaberta' for k in hh))
# atraso
for h,r in(("'08:00'",0),("'08:01'",1),("'08:17'",17),("'07:40'",0),("''",0)): M('prof',D[1],a,'presente',ch=h);t('atraso '+h,su(f"select atraso from public.presencas where crianca_id='{a}' and dia='{D[1]}'")==str(r))
t('atraso tarde',su("select app.atraso('tarde','16:31')")=='1' and su("select app.atraso('tarde','16:30:59')")=='0');t('hora absurda','dentro da programação' in M('prof',D[1],a,'presente',ch="'13:00'"));t('hora torta','Confira' in M('prof',D[1],a,'presente',ch="'xx'"))
M('prof',D[1],a,'presente',ch="'08:05'",ob='Trânsito');t('observação no atraso',falta('Ana Exemplo')['atrasos']==1)
# permissões
t('professor não vê chamada de outro','permissão' in J(f"k_chamada('{D[0]}','manha','{E['prof2']}')",'prof')[1]);t('professor não marca de outro','permissão' in M('prof',D[1],c,'presente',pr='prof2'))
t('criança de outra sala não entra','não encontrada' in M('prof',D[1],c,'presente'));t('professor não vê visão geral','permissão' in J(f"k_presenca('{D[0]}','manha')",'prof')[1]);t('professor não marca sem programação','permissão' in sql(f"select public.k_sem_programacao('{D[0]}','manha',true)",U['prof'])[1])
t('professor só vê faltas dele',falta('Ana Exemplo','prof2') is None and 'permissão' in J(f"k_frequencia('{a}',{ano})",'prof2')[1] and 'permissão' in sql(f"select public.k_anotar('{a}',null,'oi oi')",U['prof2'])[1]);t('pendente fora','Entre de novo' in J('k_faltas()','pend')[1])
# sequência
for d in D[1:]: M('prof',d,b,'faltou');M('prof',d,a,'presente') if d!=D[1] else 0;F('prof',d)
t('4 seguidas, 4 no ano',(falta('Bia Exemplo')['seguidas'],falta('Bia Exemplo')['ultima'])==(4,D[0]));t('aviso professor',{k:v for k,v in J('k_avisos()','prof')[0].items() if k not in('mudar','trocas','visitas3','fora','desafio','escala','desafio_falta','niver','prox')}=={'familias':0,'chamadas':su(f"select count(*) from app.esperadas() where fechada_em is null and professor_id='{E['prof']}'") and int(su(f"select count(*) from app.esperadas() where fechada_em is null and professor_id='{E['prof']}'")),'atencao':1})
sql(f"select public.k_sem_programacao('{D[3]}','manha',true,'Congresso')",U['sec']);t('sem programação não conta',falta('Bia Exemplo')['seguidas']==3 and all(k['dia']!=D[3] for k in J('k_minhas_chamadas()','prof')[0]));t('não marca sem programação','não houve' in M('prof',D[3],a,'presente'));sql(f"select public.k_sem_programacao('{D[3]}','manha',false)",U['adm']);t('volta',falta('Bia Exemplo')['seguidas']==4)
# outro horário: veio à tarde com a sala dela
su(f"update public.equipe set sala_id='vermelha' where id='{E['prof2']}'")
o=J(f"k_outras('{D[4]}','tarde',null)",'prof2')[0];t('lista só nome da mesma sala',{k['nome'] for k in o}=={'Ana Exemplo','Bia Exemplo','Caio Exemplo'} and set(o[0])=={'id','nome','turno','sala'})
t('inclui de outro horário',M('prof2',D[4],b,'presente',tn='tarde',ch="'16:31'")=='');z=falta('Bia Exemplo');t('outro horário conta falta, mas não é sumiço',z['seguidas']==0 and z['ano']==4)
f=J(f"k_frequencia('{b}',{int(D[4][:4])})",'prof')[0];sf=J("k_fora()",'sec')[0];t('secretaria é avisada',[(x['id'],x['aceita']) for x in sf]==[(b,None)] and J('k_avisos()','sec')[0]['fora']==1 and J('k_avisos()','prof')[0]['fora']==0);dc=lambda u,ok,m='':sql(f"select public.k_fora_decidir('{b}','{D[4]}','tarde',{ok},'{m}')",U[u])[1];t('professor não decide','permissão' in dc('prof','true','viagem'));t('aceitar pede motivo','motivo' in dc('sec','true'));t('aceita vale presença',dc('sec','true','Consulta médica')=='' and falta('Bia Exemplo')['ano']==3 and J('k_avisos()','sec')[0]['fora']==0);t('volta atrás',dc('sec','false')=='' and falta('Bia Exemplo')['ano']==4);t('mostra outro horário',[k for k in f['dias'] if k['dia']==D[4]][0]['outro'] and [k for k in f['dias'] if k['dia']==D[4]][0]['fora'])
l=J(f"k_chamada('{D[4]}','tarde',null)",'prof2')[0]['linhas'];t('extra na chamada',[(k['nome'],k['extra']) for k in l]==[('Vitor Exemplo',False),('Bia Exemplo',True)])
t('tira a extra',M('prof2',D[4],b,'',tn='tarde')=='' and falta('Bia Exemplo')['seguidas']==4)
# visão geral
v=J(f"k_presenca('{D[4]}','manha')",'sec')[0];t('geral',{k['nome']:(k['presentes'],k['faltas'],bool(k['fechada_em'])) for k in v['professores']}=={'Nome prof':(1,1,True),'Nome prof2':(0,0,False)});t('pendentes',all(k['nome']=='Nome prof2' for k in v['pendentes'] if k['dia'] in D) and sum(k['dia'] in D for k in v['pendentes'])==10)
t('secretaria faz pelo professor',M('sec',D[4],c,'presente',pr='prof2')=='' and F('sec',D[4],pr='prof2')=='')
# troca de professor não cria pendência antiga
sql(f"select public.k_entregar('{x}','{E['prof']}')",U['adm']);t('professor novo não herda domingos',not any(k['turno']=='tarde' and k['dia'] in D for k in J('k_minhas_chamadas()','prof')[0]))
# anotações
sql(f"select public.k_anotar('{b}',null,'Falei com a mãe')",U['prof']);n=J(f"k_frequencia('{b}',{ano})",'sec')[0]['notas'][0];t('anotação',n['texto']=='Falei com a mãe' and not n['minha']);t('secretaria não muda a de outro','Só quem' in sql(f"select public.k_anotar('{b}','{n['id']}','x')",U['sec'])[1]);sql(f"select public.k_anotar('{b}','{n['id']}','')",U['prof']);t('apaga anotação',J(f"k_frequencia('{b}',{ano})",'prof')[0]['notas']==[])
x=json.loads(sql('select public.k_exportar()',U['adm'])[0]);t('exporta presenças',len(x['presencas'])>5 and len(x['chamadas'])>4)
sql(f"select public.k_ativar_crianca('{a}',false)",U['adm']);r=sql(f"select public.k_apagar_crianca('{a}','Ana Exemplo')",U['adm']);t('apaga criança com presenças '+r[1],su(f"select count(*) from public.presencas where crianca_id='{a}'")=='0')
print(ok,'certos,',ruim,'falhas')
