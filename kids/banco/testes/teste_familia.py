src=open('./teste.py').read();exec(src[:src.index("# tabelas fechadas")])
J=lambda q,u:(lambda r:(json.loads(r[0]) if r[0] else None,r[1]))(sql('select public.'+q,U[u]))
S=lambda q:sql('select public.'+q,None,'service_role')
for tb in('contas_familia','cadastros_familia'):
    for r,u in(('anon',None),('authenticated',U['adm'])): t('aberta '+tb,'permission denied' in sql(f'select * from public.{tb}',u,r)[1])
for f in("k_pedidos()","k_familia()","k_quem()","k_pedir('{}')"): t('anon '+f,'permission denied' in sql('select public.'+f,None,'anon')[1])
t('srv_conta fechada','permission denied' in sql("select public.srv_conta('x',gen_random_uuid(),'a','b')",U['adm'])[1])
cod=su("select codigo from app.cadastro");t('começa fechado',S(f"srv_cadastro('{cod}')")[0]=='f');t('professor não abre','permissão' in sql("select public.k_link_cadastro(true)",U['prof'])[1] and 'permissão' in sql("select public.k_link_cadastro(true)",U['sec'])[1])
J("k_link_cadastro(true)",'adm');t('abre',S(f"srv_cadastro('{cod}')")[0]=='t' and S("srv_cadastro('x')")[0]=='f')
def conta(k,n,w):
    U[k]=su(f"insert into auth.users(email) values('{k}@x.com') returning id");return S(f"srv_conta('{cod}','{U[k]}','{n}','{w}')")
t('conta',conta('mae','Marta Lima','(92) 98888-1111')[0]=='t');conta('pai','João Lima','92 98888-2222');conta('est','Zé Estranho','92 97777-0000');t('sem DDD','DDD' in conta('x1','Fulana Tal','9888')[1])
t('família não entra na equipe',all('Entre de novo' in J(q,'mae')[1] for q in('k_criancas()','k_pedidos()','k_faltas()','k_avisos()','k_equipe()')));t('quem',J('k_quem()','mae')[0]=={'equipe':False,'familia':True,'achados':[]} and J('k_quem()','prof')[0]=={'equipe':True,'familia':False,'achados':[]})
def pede(u,nome='Pedro Lima',nasc='2018-02-10',par='mae',**x):
    d=dict(nome=nome,nascimento=nasc,turno='manha',parentesco=par,saude='',aceite=True,imagem=True,foto=True,outros=[]);d.update(x);return sql("select public.k_pedir($j$"+json.dumps(d)+"$j$::json)",U[u])
t('sem aceite','autorizar' in pede('mae',aceite=False)[1]);t('nome só','completo' in pede('mae',nome='Pedro')[1]);t('data','Confira' in pede('mae',nasc='1990-01-01')[1]);t('parentesco','parentesco' in pede('mae',par='responsavel')[1])
p1=pede('mae',saude='Alergia a leite',outros=[dict(nome='João Lima',whatsapp='92988882222',parentesco='pai'),dict(nome='Vó Ana',whatsapp='',parentesco='autorizado',descricao='avó')]);t('pede '+p1[1],len(p1[0])==36);t('repetido','já enviou' in pede('mae',nome='PEDRO  lima')[1])
F=lambda u:J('k_familia()',u)[0];t('pendente não vê criança',F('mae')['criancas']==[] and F('mae')['pedidos'][0]['situacao']=='pendente')
PD=lambda:{(x['quem'],x['nome']):x for x in J('k_pedidos()','sec')[0]['pedidos']};t('professor não vê pedidos','permissão' in J('k_pedidos()','prof')[1]);t('aviso',J('k_avisos()','sec')[0]['familias']==1 and J('k_avisos()','prof')[0]['familias']==0)
D=lambda p,a,c=None,rec='',b=False,u='sec':sql(f"select public.k_decidir('{p}','{a}',{repr(c) if c else 'null'},'{rec}',{b})",U[u]);t('professor não decide','permissão' in D(p1[0],'nova',u='prof')[1]);t('família não decide','Entre de novo' in D(p1[0],'nova',u='mae')[1])
t('ajuste pede texto','Escreva' in D(p1[0],'ajuste')[1]);D(p1[0],'ajuste',rec='Confira o sobrenome');t('mãe vê recado',F('mae')['pedidos'][0]['recado']=='Confira o sobrenome');pede('mae',id=p1[0],saude='Alergia a leite',outros=[dict(nome='João Lima',whatsapp='92988882222',parentesco='pai'),dict(nome='Vó Ana',whatsapp='',parentesco='autorizado',descricao='avó')]);t('voltou',F('mae')['pedidos'][0]['situacao']=='pendente')
t('não mexe no pedido do outro','respondido' in pede('pai',id=p1[0])[1])
c1,e=D(p1[0],'nova');t('nova '+e,len(c1)==36);f=F('mae');t('mãe vê o filho',[k['nome'] for k in f['criancas']]==['Pedro Lima'] and f['pedidos']==[]);t('mãe não vê contatos','988882222' not in json.dumps(f));t('não decide 2x','já foi' in D(p1[0],'nova')[1])
k=json.loads(sql(f"select public.k_crianca('{c1}')",U['adm'])[0]);t('ficha completa',{(x['nome'],x['parentesco'],x['acesso']) for x in k['familia']}=={('Marta Lima','mae',True),('João Lima','pai',False),('Vó Ana','autorizado',False)} and k['termos']=={'dados':True,'imagem':True,'foto':True} and k['aceite']['versao']=='rascunho-3')
# o pai cadastra o mesmo filho: não duplica, e o não vale
p2=pede('pai',nome='Pedro Lima',par='pai',imagem=False,saude='Asma')[0];x=PD()[('João Lima','Pedro Lima')]['parecidas'];t('acha parecida pelo telefone',len(x)==1 and x[0]['id']==c1 and x[0]['fone'] and x[0]['data'] and x[0]['nome_igual'])
r=D(p2,'ligar',c1);t('liga '+r[1],r[0]==c1 and su("select count(*) from public.criancas")=='1');k=json.loads(sql(f"select public.k_crianca('{c1}')",U['adm'])[0]);t('sem contato duplicado',len(k['familia'])==3 and [x['acesso'] for x in k['familia'] if x['nome']=='João Lima']==[True]);t('vale o não',k['termos']['imagem'] is False and k['termos']['foto'] is True);t('junta saúde',k['saude']=='Alergia a leite. Asma')
# estranho: nome certo, telefone não bate
p3=pede('est',nome='Pedro Lima',par='responsavel',descricao='tio')[0];x=PD()[('Zé Estranho','Pedro Lima')]['parecidas'][0];t('alerta telefone não bate',x['fone'] is False);t('estranho não vê nada',F('est')['criancas']==[]);D(p3,'recusar');t('recusado',F('est')['pedidos'][0]['situacao']=='recusado' and F('est')['criancas']==[])
p4=pede('est',nome='Pedro Lima',par='responsavel',descricao='tio')[0];D(p4,'ligar',c1);t('ligado sem poder buscar',[x['busca'] for x in json.loads(sql(f"select public.k_crianca('{c1}')",U['adm'])[0])['familia'] if x['nome']=='Zé Estranho']==[False])
rid=su(f"select id from public.responsaveis where user_id='{U['est']}'");sql(f"select public.k_tirar_acesso('{rid}')",U['sec']);t('tira acesso',F('est')['criancas']==[])
# mudanças pela família
m=sql(f"select public.k_familia_mudar('{c1}','Só asma',false,false)",U['mae']);t('mãe muda '+m[1],F('mae')['criancas'][0]['saude']=='Só asma' and F('mae')['criancas'][0]['autoriza_foto'] is False);t('estranho não muda','permissão' in sql(f"select public.k_familia_mudar('{c1}','x',true,true)",U['est'])[1])
hh=json.loads(sql(f"select public.k_historico('{c1}')",U['adm'])[0]);t('histórico da família',any('mudado por Marta Lima' in (z['campo'] or '') for z in hh))
sql("select public.k_minha_conta('Marta Lima','92 98888-9999')",U['mae']);t('telefone novo na ficha',any(z['whatsapp']=='92988889999' for z in json.loads(sql(f"select public.k_crianca('{c1}')",U['adm'])[0])['familia']))
# irmã
p5=pede('mae',nome='Alice Lima',nasc='2022-01-04')[0];D(p5,'nova');t('irmã, um responsável só',len(F('mae')['criancas'])==2 and su(f"select count(*) from public.responsaveis where user_id='{U['mae']}'")=='1')
pede('pai',nome='Alice Lima',nasc='2022-01-04',par='pai');pede('est',nome='Bento Reis',nasc='2020-05-05',par='responsavel',descricao='tio');conta('mae2','Rute Reis','92 96666-1111');pede('mae2',nome='Bento dos Reis',nasc='2020-05-05');t('avisa dois pedidos da mesma criança',PD()[('Rute Reis','Bento dos Reis')]['outro_pedido']=='Zé Estranho')
sql(f"select public.k_ativar_crianca('{c1}',false)",U['adm']);t('arquivada some da família',len(F('mae')['criancas'])==1)
# professor que também é pai
t('conta da equipe sem código',sql("select public.k_conta('','Nome prof','92 95555-1111')",U['prof'])[1]=='' and J('k_quem()','prof')[0]=={'equipe':True,'familia':True,'achados':[]});t('conta sem código de fora','fechado' in sql("select public.k_conta('zz','Fora X','92 95555-1111')",U['fora'])[1])
# senha
z=S("srv_esqueci('MAE@x.com')")[0];tk=json.loads(z)['t'];c=json.loads(S(f"srv_convite('{tk}')")[0]);t('esqueci da família',c['nome']=='Marta Lima' and c['user']==U['mae'] and c['email']=='mae@x.com');t('usa',S(f"srv_usar_convite('{tk}','{U['mae']}')")[0]=='t' and S(f"srv_usar_convite('{tk}','{U['mae']}')")[0]=='f');t('5 min',S("srv_esqueci('mae@x.com')")[0]=='')
su(f"update auth.users set email='adm@x.com' where id='{U['adm']}'");t('admin fora',S("srv_esqueci('adm@x.com')")[0]=='');rm=su(f"select id from public.responsaveis where user_id='{U['mae']}'");tk=sql(f"select public.k_senha_familia('{rm}')",U['sec'])[0];t('link de senha pela secretaria',json.loads(S(f"srv_convite('{tk}')")[0])['nome']=='Marta Lima')
k,_=sql(f"select public.k_convite('{E['prof2']}')",U['adm']);t('convite da equipe continua',json.loads(S(f"srv_convite('{k}')")[0])['nome']=='Nome prof2')
sql("select public.k_link_cadastro(true,true)",U['adm']);t('link antigo morre',S(f"srv_cadastro('{cod}')")[0]=='f');x=json.loads(sql('select public.k_exportar()',U['adm'])[0]);t('exporta',len(x['contas_familia'])==5 and 'conta' not in x['cadastros_familia'][0])
r=sql(f"select public.k_apagar_crianca('{c1}','Pedro Lima')",U['adm']);t('apaga criança '+r[1],su(f"select count(*) from public.criancas where id='{c1}'")=='0');t('apagar tira o pedido guardado',su("select count(*) from public.cadastros_familia where nome='Pedro Lima' and situacao='aprovado'")=='0')
print(ok,'certos,',ruim,'falhas')
