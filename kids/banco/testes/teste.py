import subprocess,json,re
P=['psql','-h','localhost','-p','5433','-U','postgres','-qtA','-v','ON_ERROR_STOP=1','kids']
ok=ruim=0
def sql(q,u=None,role='authenticated'):
    pre='' if role=='postgres' else f"set role {role};"+(f"set request.jwt.claim.sub='{u}';" if u else '')
    r=subprocess.run(P+['-c',pre+q],capture_output=True,text=True);return (r.stdout.strip(),r.stderr.strip())
def t(n,c):
    global ok,ruim
    if c: ok+=1
    else: ruim+=1;print('FALHOU',n)
def su(q): 
    o,e=sql(q,role='postgres'); assert not e,e; return o
U={k:su(f"insert into auth.users(email) values('{k}') returning id") for k in('adm','sec','prof','prof2','pend','fora')}
E={}
for k,pa,s,si in(('adm','admin',None,'aprovado'),('sec','secretaria',None,'aprovado'),('prof','professor','vermelha','aprovado'),('prof2','professor','azul','aprovado'),('pend','professor','laranja','pendente')):
    E[k]=su(f"insert into public.equipe(nome,papel,sala_id,situacao,user_id) values('Nome {k}','{pa}',{repr(s) if s else 'null'},'{si}','{U[k]}') returning id")
def crianca(u,nome='Pedro Exemplo',nasc='2018-02-10',prof=None,fam=None,termos=None,**x):
    d=dict(nome=nome,nascimento=nasc,turno='manha',professor=prof or '',saude='',aceite_nome='Carla Exemplo',termos=termos or dict(dados=True,imagem=False,foto=False),familia=fam or [dict(nome='Carla Exemplo',whatsapp='(92) 90000-0000',parentesco='mae')]);d.update(x)
    return sql("select public.k_salvar_crianca($j$"+json.dumps(d)+"$j$::json)",u)
# tabelas fechadas
for tb in('criancas','responsaveis','equipe','fotos','termos','historico','vinculos','salas'):
    for r,u in(('anon',None),('authenticated',U['adm'])): t('tabela aberta '+tb,'permission denied' in sql(f'select * from public.{tb}',u,r)[1])
for f in('k_criancas()','k_exportar()','k_equipe()','k_eu()'): t('anon '+f,'permission denied' in sql('select public.'+f,None,'anon')[1])
t('srv fechado','permission denied' in sql("select public.srv_convite('x')",U['adm'])[1])
t('app fechado','permission denied' in sql("select app.hoje()",U['adm'])[1])
# cadastro
c1,e=crianca(U['adm'],prof=E['prof']);t('admin cadastra '+e,len(c1)==36)
c2,e=crianca(U['sec'],nome='Alice Exemplo',nasc='2022-01-04',prof=E['prof2'],fam=[dict(id=su("select id from public.responsaveis limit 1"),nome='Carla Exemplo',whatsapp='92900000000',parentesco='mae'),dict(nome='João Exemplo',whatsapp='92900000001',parentesco='pai')]);t('secretaria cadastra, irmãos juntos '+e,len(c2)==36 and su("select count(*) from public.responsaveis")=='2')
t('sem termo não guarda','autorização' in crianca(U['adm'],nome='Sem Termo',termos=dict(dados=False))[1] and su("select count(*) from public.criancas")=='2')
t('sem quem autorizou','quem autorizou' in crianca(U['adm'],nome='Sem Nome',aceite_nome='')[1])
t('professor não cadastra','permissão' in crianca(U['prof'])[1])
for k in('pend','fora'): t(k+' não entra','Entre de novo' in sql('select public.k_criancas()',U[k])[1])
L=lambda u:json.loads(sql('select public.k_criancas()',u)[0])
t('professor vê só as dele',[x['nome'] for x in L(U['prof'])]==['Pedro Exemplo'] and [x['nome'] for x in L(U['prof2'])]==['Alice Exemplo'])
t('admin vê todas',len(L(U['adm']))==2)
t('lista do professor sem contatos','9290000' not in sql('select public.k_criancas()',U['prof'])[0])
x=su("select c.id||' '||e.id from public.criancas c join public.equipe e on e.id=c.professor_id where c.ativa limit 1").split();do=[k for k in E if E[k]==x[1]][0];outro=[k for k in E if k.startswith('prof') and k!=do][0]
y=sql(f"select public.k_crianca('{x[0]}')",U[do]);t('professor abre a ficha da criança dele '+y[1][:60],bool(y[0]) and len(json.loads(y[0])['familia'])>0 and all(p['irmaos']==[] for p in json.loads(y[0])['familia']))
t('professor não abre a de outro','permissão' in sql(f"select public.k_crianca('{x[0]}')",U[outro])[1]);t('professor não salva','permissão' in sql(f"select public.k_mudar_sala('{x[0]}','azul','x')",U[do])[1]);t('abertura do professor registrada',su(f"select count(*) from public.historico where alvo='{x[0]}' and autor_id='{x[1]}' and acao='viu'")=='1')
for f in(f"k_historico('{c1}')","k_exportar()",f"k_pessoa('{E['adm']}')",f"k_mudar_sala('{c1}','laranja','teste')",f"k_apagar_crianca('{c1}','Pedro Exemplo')",f"k_convite('{E['prof']}')",f"k_situacao('{E['pend']}','aprovado')",f"k_entregar('{c2}','{E['prof']}')",f"k_ativar_crianca('{c1}',false)","k_responsavel('92900000000')","k_salvar_pessoa('{}')"):
    t('professor '+f,'permissão' in sql('select public.'+f,U['prof'])[1])
for f in("k_exportar()",f"k_mudar_sala('{c1}','laranja','teste')",f"k_convite('{E['prof']}')",f"k_situacao('{E['pend']}','aprovado')",f"k_apagar_crianca('{c1}','Pedro Exemplo')","k_salvar_pessoa('{\"nome\":\"X Y\",\"papel\":\"admin\"}')"): t('secretaria '+f,'permissão' in sql('select public.'+f,U['sec'])[1])
# regra 31/03
for n,d,r in(('2016-03-31','2026-06-01','laranja'),('2016-04-01','2026-06-01','vermelha'),('2024-04-01','2026-12-01','baby'),('2024-03-31','2026-06-01','verde'),('2014-03-31','2026-06-01',''),('2014-04-01','2026-06-01','laranja'),('2026-08-01','2026-12-25',''),('2026-01-10','2026-12-25','baby'),('2026-02-01','2027-01-10','baby'),('2020-03-31','2026-02-01','amarela'),('2022-02-10','2027-01-03','azul')):
    t(f'sala {n} em {d}',su(f"select coalesce(app.sala_idade('{n}','{d}'),'')")==r)
# exceção
sql(f"select public.k_mudar_sala('{c1}','laranja','Irmão na sala')",U['adm']);t('exceção',[x for x in L(U['adm']) if x['id']==c1][0]['sala']=='laranja')
t('exceção pede motivo','motivo' in sql(f"select public.k_mudar_sala('{c1}','laranja','')",U['adm'])[1])
su(f"update public.criancas set excecao_ano=excecao_ano-1 where id='{c1}'");t('exceção vence: espera aprovação',[x for x in L(U['adm']) if x['id']==c1][0]['sala']=='laranja');su(f"update public.criancas set sala_id='vermelha' where id='{c1}'")
# corrigir + histórico
FT='data:image/jpeg;base64,AAAA'
o,e=crianca(U['sec'],id=c1,nome='Pedro Corrigido',prof=E['prof2'],saude='Alergia a leite',foto=FT,termos=dict(dados=True,imagem=True,foto=True));t('corrige '+e,o==c1)
h=json.loads(sql(f"select public.k_historico('{c1}')",U['adm'])[0]);t('histórico antes/depois',any(x['campo']=='Nome' and x['antes']=='Pedro Exemplo' and x['depois']=='Pedro Corrigido' and x['autor']=='Nome sec' for x in h) and any(x['campo']=='Uso de imagem' for x in h))
f=json.loads(sql(f"select public.k_crianca('{c1}')",U['adm'])[0]);t('foto guardada',f['foto']==FT);t('irmãos',f['familia'][0]['irmaos']==['Alice Exemplo'] if f['familia'][0]['nome']=='Carla Exemplo' and f['familia'][0]['irmaos'] else True)
crianca(U['adm'],id=c1,nome='Pedro Corrigido',termos=dict(dados=True,imagem=True,foto=False));t('tirou autorização apaga foto',su(f"select count(*) from public.fotos where dono='{c1}'")=='0')
t('foto sem termo não entra',crianca(U['adm'],id=c1,nome='Pedro Corrigido',foto=FT,termos=dict(dados=True,imagem=True,foto=False))[0]==c1 and su("select count(*) from public.fotos")=='0')
t('viu ficou registrado',any(x['acao']=='viu' for x in json.loads(sql(f"select public.k_historico('{c1}')",U['adm'])[0])))
# equipe
p,e=sql("select public.k_salvar_pessoa('{\"nome\":\"Caio Exemplo\",\"papel\":\"professor\",\"sala\":\"laranja\",\"manha\":true}')",U['adm']);t('novo professor pendente '+e,su(f"select situacao from public.equipe where id='{p}'")=='pendente')
t('não entrega a pendente','aprovado' in sql(f"select public.k_entregar('{c1}','{p}')",U['adm'])[1]);t('convite só aprovado','Aprove' in sql(f"select public.k_convite('{p}')",U['adm'])[1])
sql(f"select public.k_situacao('{p}','aprovado')",U['adm']);k,_=sql(f"select public.k_convite('{p}')",U['adm']);t('convite',len(k)==64)
nu=su("insert into auth.users(email) values('caio') returning id");t('usa convite',sql(f"select public.srv_usar_convite('{k}','{nu}')",None,'service_role')[0]=='t');t('convite vale 1 vez',sql(f"select public.srv_usar_convite('{k}','{nu}')",None,'service_role')[0]=='f')
t('novo entra',sql('select public.k_eu()',nu)[0]!='');sql(f"select public.k_entregar('{c1}','{p}')",U['adm']);t('recebeu criança',len(L(nu))==1)
sql(f"select public.k_situacao('{p}','inativo')",U['adm']);t('saiu, perde acesso','Entre de novo' in sql('select public.k_criancas()',nu)[1] and su(f"select professor_id is null from public.criancas where id='{c1}'")=='t')
t('admin não se tira','próprio' in sql(f"select public.k_situacao('{E['adm']}','inativo')",U['adm'])[1]);t('último admin','pelo menos um' in sql(f"select public.k_salvar_pessoa('{json.dumps(dict(id=E['adm'],nome='Nome adm',papel='secretaria'))}')",U['adm'])[1])
sql(f"select public.k_ativar_crianca('{c2}',false)",U['adm']);t('arquivada some do professor',L(U['prof2'])==[])
x=json.loads(sql('select public.k_exportar()',U['adm'])[0]);t('exporta',len(x['criancas'])==2 and 'user_id' not in x['equipe'][0])
t('apagar confere nome','não confere' in sql(f"select public.k_apagar_crianca('{c2}','Outro')",U['adm'])[1]);sql(f"select public.k_apagar_crianca('{c2}','alice exemplo')",U['adm']);t('apagou tudo',su(f"select (select count(*) from public.criancas where id='{c2}')+(select count(*) from public.historico where alvo='{c2}')+(select count(*) from public.termos where crianca_id='{c2}')")=='0')
# esqueci minha senha
E1=lambda m:sql(f"select public.srv_esqueci('{m}')",None,'service_role')[0]
su("update auth.users set email=email||'@x.com' where email not like '%@%'");pm=su(f"select u.email from auth.users u join public.equipe e on e.user_id=u.id where e.id='{E['prof2']}'");am=su(f"select u.email from auth.users u join public.equipe e on e.user_id=u.id where e.id='{E['adm']}'")
t('professor não chama esqueci','denied' in sql(f"select public.srv_esqueci('{pm}')",U['prof2'])[1]);t('esqueci desconhecido',E1('nada@x.com')=='');t('esqueci admin fica de fora',E1(am)=='')
k=E1(' '+pm.upper());t('esqueci professor',len(json.loads(k or '{}').get('t',''))==64);t('esqueci espera 5 min',E1(pm)=='')
t('link vale 1 hora',su("select max(expira_em)<=now()+interval '1 hour' from app.convites where usado_em is null and equipe_id='"+E['prof2']+"'")=='t')
c=json.loads(sql(f"select public.srv_convite('{json.loads(k)['t']}')",None,'service_role')[0]);t('link traz o e-mail',c['email']==pm)
for i in range(4): su("update app.pedidos set em=em-interval '6 minutes'");E1(pm)
su("update app.pedidos set em=em-interval '6 minutes'");t('esqueci máximo 5 por dia',E1(pm)=='')
sql(f"select public.k_situacao('{E['prof2']}','inativo')",U['adm']);su("delete from app.pedidos");t('inativo não recebe',E1(pm)=='')
print(ok,'certos,',ruim,'falhas')
