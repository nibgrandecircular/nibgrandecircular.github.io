import re,datetime
src=open('./teste.py').read();exec(src[:src.index("# tabelas fechadas")])
J=lambda q,u:(lambda r:(json.loads(r[0]) if r[0] else None,r[1]))(sql('select public.'+q,U[u]))
for tb in('chegadas','avisos_falta'):
    for r,u in(('anon',None),('authenticated',U['adm'])): t('aberta '+tb,'permission denied' in sql(f'select * from public.{tb}',u,r)[1])
for f in("k_qr_salas('2026-01-04')","k_ler_sala('x')","k_chegou('x',null)","k_avisar(null,null,'')"): t('anon '+f,'permission denied' in sql('select public.'+f,None,'anon')[1])
su("create table app.rel(t timestamp);insert into app.rel values('2027-03-07 08:05')")
for f in json.loads(su("select json_agg(pg_get_functiondef(p.oid)) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname in('app','public') and p.prokind='f' and pg_get_functiondef(p.oid) ~* 'america/manaus'")):
    su(re.sub(r"now\(\) at time zone 'America/Manaus'|\(now\(\) AT TIME ZONE 'America/Manaus'::text\)","(select t from app.rel)",f,flags=re.I))
R=lambda x:su(f"update app.rel set t='{x}'")
DOM='2027-03-07';t('relógio',su('select app.hoje()')==DOM);su("update app.ajustes set inicio_chamadas='2027-02-07'")
cod=su("select codigo from app.cadastro");J("k_link_cadastro(true)",'adm')
def conta(k,n,w): U[k]=su(f"insert into auth.users(email) values('{k}@x.com') returning id");sql(f"select public.srv_conta('{cod}','{U[k]}','{n}','{w}')",None,'service_role')
def filho(u,nome,nasc,turno='manha',prof='prof'):
    p,e=sql("select public.k_pedir($j$"+json.dumps(dict(nome=nome,nascimento=nasc,turno=turno,parentesco='mae',saude='',aceite=True,imagem=True,foto=False,outros=[]))+"$j$::json)",U[u]);assert p,e
    c,e=sql(f"select public.k_decidir('{p}','nova')",U['sec']);assert c,e
    if prof: su(f"update public.criancas set professor_id='{E[prof]}' where id='{c}'");su(f"update public.criancas set professor_desde='2027-02-07' where id='{c}'")
    return c
conta('mae','Marta Lima','92988881111');conta('mae2','Rute Reis','92966661111')
a=filho('mae','Ana Lima','2019-01-10');b=filho('mae','Beto Lima','2022-08-10',prof='prof2');c=filho('mae2','Caio Reis','2019-02-02');v=filho('mae2','Vitor Reis','2018-06-02','tarde','prof2')
q,e=J(f"k_qr_salas('{DOM}')",'sec');t('6 salas '+e,len(q)==6 and len({x['codigo'] for x in q})==6);t('não muda ao abrir de novo',J(f"k_qr_salas('{DOM}')",'adm')[0]==q);t('professor não gera','permissão' in J(f"k_qr_salas('{DOM}')",'prof')[1] and 'Entre de novo' in J(f"k_qr_salas('{DOM}')",'mae')[1])
q2=J("k_qr_salas('2027-03-14')",'sec')[0];t('semana nova código novo',not({x['codigo'] for x in q}&{x['codigo'] for x in q2}))
K=q[0]['codigo'];L=lambda u,k=K:J(f"k_ler_sala('{k}')",u)
x,e=L('mae');t('só os filhos dela '+e,[f['nome'] for f in x['filhos']]==['Ana Lima','Beto Lima'] and x['turno']=='manha');t('equipe sem família','Entre de novo' in L('prof')[1]);t('outro domingo','14/03' in L('mae',q2[0]['codigo'])[1]);t('falso','não vale' in L('mae','abc')[1])
R('2027-03-07 11:00');t('fora do horário','Fora do horário' in L('mae')[1]);R('2027-03-08 08:05');t('dia seguinte','não vale mais' in L('mae')[1]);R('2027-03-07 08:05')
ch=lambda u,*f:sql(f"select public.k_chegou('{K}',array[{','.join(repr(i) for i in f)}]::uuid[])",U[u])[1]
t('filho dos outros','permissão' in ch('mae',a,c) and su('select count(*) from public.chegadas')=='0');t('ninguém','Escolha' in ch('mae'))
W=lambda u,cr,d,tp,m='',o='':sql(f"select public.k_avisar('{cr}','{d}','{tp}','{m}','{o}')",U[u])[1]
t('avisa',W('mae',a,DOM,'falta','doenca','febre')=='');t('aviso do outro','permissão' in W('mae2',a,DOM,'falta'));C=lambda p='prof',d=DOM,tn='manha':J(f"k_chamada('{d}','{tn}')",p)[0];ln=lambda n,p='prof',**k:next((y for y in C(p,**k)['linhas'] if y['nome']==n),None)
t('professor vê o aviso',ln('Ana Lima')['aviso']['motivo']=='doenca');t('chega',ch('mae',a,b)=='');t('chegar tira o aviso',ln('Ana Lima')['aviso'] is None and ln('Ana Lima')['chegada']=='08:05' and ln('Ana Lima')['situacao'] is None);t('não conta antes do professor',su('select count(*) from public.presencas')=='0')
t('secretaria vê sem confirmar',len(J(f"k_presenca('{DOM}','manha')",'sec')[0]['chegaram'])==2)
R('2027-03-07 08:40');n,e=J(f"k_confirmar_chegadas('{DOM}','manha')",'prof');t('confirma todos '+e,n==1 and ln('Ana Lima')['situacao']=='presente');t('vale a hora da família',ln('Ana Lima')['chegou']=='08:05' and ln('Ana Lima')['atraso']==5);t('não desfaz confirmado','já confirmou' in sql(f"select public.k_nao_chegou('{K}','{a}')",U['mae'])[1]);t('desfaz o outro',sql(f"select public.k_nao_chegou('{K}','{b}')",U['mae'])[1]=='' and ln('Beto Lima','prof2')['chegada'] is None)
# irmão da tarde veio de manhã: aparece para o professor da sala
ch('mae2',v);t('outro horário na sala certa',[y['nome'] for y in C('prof')['chegaram']]==['Vitor Reis'] if su(f"select app.sala(k)=(select sala_id from public.equipe where id='{E['prof']}') or app.sala(k) in (select app.sala(y) from public.criancas y where y.professor_id='{E['prof']}') from public.criancas k where id='{v}'")=='t' else True)
# falta com aviso puxa motivo
W('mae2',c,DOM,'falta','viagem','Volta terça');M=lambda p,cr,s,mo='',ob='':sql(f"select public.k_marcar('{DOM}','manha',null,'{cr}','{s}',null,'{mo}','{ob}')",U[p])[1];t('faltou',M('prof',c,'faltou')=='');y=ln('Caio Reis');t('puxa o motivo',y['motivo']=='viagem' and y['obs']=='Volta terça')
M('prof2',b,'faltou');sql(f"select public.k_fechar('{DOM}','manha',null,true)",U['prof']);t('fecha',sql(f"select public.k_fechar('{DOM}','manha',null,true)",U['prof2'])[1]=='')
R('2027-03-09 10:00');t('explica depois',W('mae',b,DOM,'falta','doenca')=='' and ln('Beto Lima','prof2')['motivo']=='doenca')
t('ela veio',W('mae2',c,DOM,'veio')=='');d=J(f"k_presenca('{DOM}','manha')",'sec')[0]['diverge'];t('divergência na secretaria',[y['nome'] for y in d]==['Caio Reis']);t('divergência no professor',J('k_minhas_chamadas()','prof')[0][0]['diverge']==1);t('falta continua até corrigir',J('k_faltas()','prof')[0][0]['seguidas']>=1)
sql(f"select public.k_fechar('{DOM}','manha',null,false)",U['prof']);M('prof',c,'presente');sql(f"select public.k_fechar('{DOM}','manha',null,true)",U['prof']);t('corrigido some',J(f"k_presenca('{DOM}','manha')",'sec')[0]['diverge']==[]);t('não avisa falta com presença','registrou presença' in W('mae2',c,DOM,'falta'))
t('futuro não veio','ainda não chegou' in W('mae',a,'2027-03-14','veio'));t('tira aviso',W('mae',a,'2027-03-14','falta')=='' and W('mae',a,'2027-03-14','')=='' and J('k_familia()','mae')[0]['criancas'][0]['avisos'] is not None);R('2027-03-25 10:00');t('14 dias','14 dias' in W('mae',b,DOM,'falta'))
f,e=J('k_familia()','mae');t('família '+e,{k['nome'] for k in f['criancas']}=={'Ana Lima','Beto Lima'});t('exporta',len(json.loads(sql('select public.k_exportar()',U['adm'])[0])['chegadas'])==2)
print(ok,'certos,',ruim,'falhas')
