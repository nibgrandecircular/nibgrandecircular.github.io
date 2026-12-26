import datetime,re
src=open('./teste.py').read();exec(src[:src.index("# tabelas fechadas")])
J=lambda q,u:(lambda r:(json.loads(r[0]) if r[0] else None,r[1]))(sql('select public.'+q,U[u]))
for tb in('registros','cultos','top_regras','top_fechados','top_resultados'):
    for r_,u in(('anon',None),('authenticated',U['adm'])): t('aberta '+tb,'permission denied' in sql(f'select * from public.{tb}',u,r_)[1])
su("create table app.rel(t timestamp);insert into app.rel values('2027-03-14 11:00')")
for f in json.loads(su("select json_agg(pg_get_functiondef(p.oid)) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname in('app','public') and p.prokind='f' and pg_get_functiondef(p.oid) ~* 'america/manaus'")): su(re.sub(r"now\(\) at time zone 'America/Manaus'","(select t from app.rel)",f,flags=re.I))
su("delete from public.top_periodos;insert into public.top_periodos values(2027,1,'2027-01-01','2027-03-31'),(2027,2,'2027-04-01','2027-06-30')")
R=lambda x:su(f"update app.rel set t='{x}'");su("update app.ajustes set inicio_chamadas='2027-01-03'")
def nova(n,p,nasc='2019-01-10'): c,e=crianca(U['adm'],nome=n,nasc=nasc,prof=E[p]);assert c,e;su(f"update public.criancas set professor_desde='2027-01-03' where id='{c}'");return c
a,b,c,d=nova('Ana Um','prof'),nova('Bia Dois','prof'),nova('Caio Tres','prof2'),nova('Davi Quatro','prof2');y=nova('Baby Um','prof2','2025-10-10')
D=['2027-02-28','2027-03-07','2027-03-14'];g0=lambda u,c,d,m='null',v='null':sql(f"select public.k_registrar('{c}','{d}',{m},{v})",U[u])[1]
def g(u,c,d,m='null',v='null'): # secretaria dá a nota
    if m!='null' and int(m)>3: return g0('sec',c,d,m,v)
    e=g0(u,c,d,m,v);return e if e or u not in('prof','prof2') or m=='null' else g0('sec',c,d,m,v)
t('professor registra o dele',g('prof',a,D[1],3,2)=='');t('não o dos outros','permissão' in g('prof',c,D[1],3));t('futuro','já chegou' in g('prof',a,'2027-03-21',1));t('nota maluca',g('prof',a,D[1],9)!='')
for f in("k_tops(2027,1)","k_top_regras('{}')","k_top_fechar(2027,1,true)",f"k_top_dias('{a}',2027,1)","k_top_fotos(null)"): t('professor não vê '+f[:12],'permissão' in sql('select public.'+f,U['prof'])[1])
def pres(p,cr,d,s,ch='',mo=''): e=sql(f"select public.k_marcar('{d}','manha',null,'{cr}','{s}','{ch}','{mo}')",U[p])[1];assert not e,e
for x in D: pres('prof',a,x,'presente');pres('prof',b,x,'presente','08:10')
pres('prof2',c,D[0],'presente');pres('prof2',c,D[1],'faltou',mo='doenca');pres('prof2',c,D[2],'faltou')
su("update public.chamadas set fechada_em=now()")
K=lambda tr=1,u='sec':{x['nome']:x for x in J(f'k_tops(2027,{tr})',u)[0]['criancas']}
x=K();print({n:(z['nota'],z['pts'],z['max'],z['nd'],z['top']) for n,z in x.items()})
# vermelha fala 4 versículos: Ana fez 3x(2+2) + ótimo 2 + 2/4 de 2 = 15 de 16
t('conta Ana',x['Ana Um']['pts']==15 and x['Ana Um']['max']==16 and x['Ana Um']['nota']==9.38);t('atraso tira 1',x['Bia Dois']['pts']==9);t('falta não pontua',x['Caio Tres']['pts']==4 and x['Caio Tres']['jus']==1 and x['Caio Tres']['fal']==1);t('zero não é top',x['Davi Quatro']['nota']==0 and not x['Davi Quatro']['top'])
# culto
q=J("k_qr_culto('2027-03-14')",'sec')[0] if False else sql("select public.k_qr_culto('2027-03-14')",U['sec'])[0];U['mae']=su("insert into auth.users(email) values('m@x.com') returning id");su(f"insert into public.contas_familia values('{U['mae']}','Mae','92999990000')");r_=su(f"insert into public.responsaveis(nome,user_id) values('Mae','{U['mae']}') returning id");su(f"insert into public.vinculos(crianca_id,responsavel_id,parentesco) values('{b}','{r_}','mae')")
t('lê o culto',[z['nome'] for z in J(f"k_ler_culto('{q}')",'mae')[0]['filhos']]==['Bia Dois']);t('marca culto',sql(f"select public.k_no_culto('{q}',array['{b}']::uuid[])",U['mae'])[1]=='' and K()['Bia Dois']['pts']==11);t('filho dos outros','permissão' in sql(f"select public.k_no_culto('{q}',array['{a}']::uuid[])",U['mae'])[1])
R('2027-03-14 15:00');t('fora do horário','Fora do horário' in J(f"k_ler_culto('{q}')",'mae')[1]);R('2027-03-14 11:00');t('secretaria marca',sql(f"select public.k_marcar_culto('{c}','{D[2]}',true)",U['sec'])[1]=='' and K()['Caio Tres']['cul']==1)
# regras
G=lambda **k:sql("select public.k_top_regras($j$"+json.dumps(dict(programa='Nova Kids',**k))+"$j$::json)",U['sec'])[1]
t('soma diferente de 10 não','somar 10' in G(presenca=3) and 'Agora soma 11' in G(presenca=3));t('só muda o que mandou',G(presenca=3,culto=1)=='' and K()['Ana Um']['pts']==18 and su("select presenca from public.top_regras where programa='Nova Baby'")=='2.50');t('negativo não','0 a 10' in G(presenca=-1));t('atraso maior que pontualidade não','atraso' in G(atraso=3))
t('versículos por sala',G(versiculos={'vermelha':2})=='' and K()['Ana Um']['pts']==19 and G(versiculos={'vermelha':4})=='');t('versículo zero não','1 a 10' in G(versiculos={'vermelha':0}));t('sala de outro programa não muda',G(versiculos={'azul':9})=='' and su("select versiculos from public.salas where id='azul'")=='2')
t('média e mínimo',G(valor=5,minimo=3)=='' and 'Ana Um' in {n for n,z in K().items() if z['top']} and 'Caio Tres' not in {n for n,z in K().items() if z['top']})
G(presenca=2,culto=2,valor=4.5)
t('mudança fica registrada',any('Regras dos tops' in (h['campo'] or '') for h in J(f"k_historico('{E['sec']}')",'adm')[0]))
# fechar
F=lambda s:sql(f"select public.k_top_fechar(2027,1,{s})",U['sec'])[1];t('não terminou','ainda não terminou' in F('true'));R('2027-04-04 11:00');v=K();t('fecha',F('true')=='');G(valor=10);t('resultado travado',K()['Ana Um']==v['Ana Um'] and v['Ana Um']['top']);t('registro travado','já foi fechado' in g('prof',a,D[1],1));t('fecha 2x','já está' in F('true'))
m=J('k_tops(2027,2)','adm')[0];t('medalha aparece no ano',{z['id'] for z in m['medalhas']}=={z['id'] for z in v.values() if z['top']}!=set() and all(z['tri']==1 for z in m['medalhas']));t('trimestre novo zerado',all(z['nota']==0 for z in m['criancas']));t('reabre',F('false')=='' and not K()['Ana Um']['top'])
t('dias',[z['dia'] for z in J(f"k_top_dias('{a}',2027,1)",'sec')[0]][:3]==['2027-03-28','2027-03-21','2027-03-14']);t('chamada traz registro sem pontos',(lambda l:l['med']==3 and l['vers']==2 and 'nota' not in l)(next(z for z in J(f"k_chamada('{D[1]}','manha')",'prof')[0]['linhas'] if z['nome']=='Ana Um')))
f=J('k_familia()','mae')[0];t('família não vê pontos','ponto' not in json.dumps(f));t('exporta','registros' in J('k_exportar()','adm')[0])
print(ok,'certos,',ruim,'falhas')
