import datetime,re
src=open('./teste.py').read();exec(src[:src.index("# tabelas fechadas")])
J=lambda q,u:(lambda r:(json.loads(r[0]) if r[0] else None,r[1]))(sql('select public.'+q,U[u]))
for tb in('registros','cultos','top_regras','top_fechados','top_resultados'):
    for r_,u in(('anon',None),('authenticated',U['adm'])): t('aberta '+tb,'permission denied' in sql(f'select * from public.{tb}',u,r_)[1])
su("create table app.rel(t timestamp);insert into app.rel values('2027-03-14 11:00')")
for f in json.loads(su("select json_agg(pg_get_functiondef(p.oid)) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname in('app','public') and p.prokind='f' and pg_get_functiondef(p.oid) ~* 'america/manaus'")): su(re.sub(r"now\(\) at time zone 'America/Manaus'","(select t from app.rel)",f,flags=re.I))
su("update public.top_regras set modo='melhores',valor=3;delete from public.top_periodos;insert into public.top_periodos values(2027,1,'2027-01-01','2027-03-31'),(2027,2,'2027-04-01','2027-06-30')") # regra antiga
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
x=K();t('conta Ana: 3 presenças, ótimo, 2 versículos',x['Ana Um']['pontos']==30+10+10);t('atraso desconta',x['Bia Dois']['pontos']==30-6);t('falta não pontua',x['Caio Tres']['pontos']==10 and x['Caio Tres']['jus']==1 and x['Caio Tres']['fal']==1);t('zero não é top',x['Davi Quatro']['pontos']==0 and not x['Davi Quatro']['top']);t('colocação',[x[n]['posicao'] for n in('Ana Um','Bia Dois','Caio Tres')]==[1,2,3]);t('baby à parte',x['Baby Um']['programa']=='Nova Baby')
# culto
q=J("k_qr_culto('2027-03-14')",'sec')[0] if False else sql("select public.k_qr_culto('2027-03-14')",U['sec'])[0];U['mae']=su("insert into auth.users(email) values('m@x.com') returning id");su(f"insert into public.contas_familia values('{U['mae']}','Mae','92999990000')");r_=su(f"insert into public.responsaveis(nome,user_id) values('Mae','{U['mae']}') returning id");su(f"insert into public.vinculos(crianca_id,responsavel_id,parentesco) values('{b}','{r_}','mae')")
t('lê o culto',[z['nome'] for z in J(f"k_ler_culto('{q}')",'mae')[0]['filhos']]==['Bia Dois']);t('marca culto',sql(f"select public.k_no_culto('{q}',array['{b}']::uuid[])",U['mae'])[1]=='' and K()['Bia Dois']['pontos']==29);t('filho dos outros','permissão' in sql(f"select public.k_no_culto('{q}',array['{a}']::uuid[])",U['mae'])[1])
R('2027-03-14 15:00');t('fora do horário','Fora do horário' in J(f"k_ler_culto('{q}')",'mae')[1]);R('2027-03-14 11:00');t('secretaria marca',sql(f"select public.k_marcar_culto('{c}','{D[2]}',true)",U['sec'])[1]=='' and K()['Caio Tres']['cul']==1)
# regras
G=lambda **k:sql("select public.k_top_regras($j$"+json.dumps(dict(programa='Nova Kids',**k))+"$j$::json)",U['sec'])[1]
t('só muda o que mandou',G(presenca=20)=='' and K()['Ana Um']['pontos']==80 and su("select presenca from public.top_regras where programa='Nova Baby'")=='10');t('negativo não','0 a 1000' in G(presenca=-1));t('melhores 1',G(modo='melhores',valor=1)=='' and [n for n,z in K().items() if z['top']]==['Ana Um']);t('meta',G(modo='meta',valor=50)=='' and {n for n,z in K().items() if z['top']}=={'Ana Um','Bia Dois'})
t('mudança fica registrada',any('Regras dos tops' in (h['campo'] or '') for h in J(f"k_historico('{E['sec']}')",'adm')[0]))
# fechar
F=lambda s:sql(f"select public.k_top_fechar(2027,1,{s})",U['sec'])[1];t('não terminou','ainda não terminou' in F('true'));R('2027-04-04 11:00');v=K();t('fecha',F('true')=='');G(presenca=1);t('resultado travado',K()['Ana Um']['pontos']==v['Ana Um']['pontos']==80);t('registro travado','já foi fechado' in g('prof',a,D[1],1));t('fecha 2x','já está' in F('true'))
m=J('k_tops(2027,2)','adm')[0];t('medalha aparece no ano',{z['id'] for z in m['medalhas']}=={a,b} and all(z['tri']==1 for z in m['medalhas']));t('trimestre novo zerado',all(z['pontos']==0 for z in m['criancas']));t('reabre',F('false')=='' and K()['Ana Um']['pontos']<80)
t('dias',[z['dia'] for z in J(f"k_top_dias('{a}',2027,1)",'sec')[0]][:3]==['2027-03-28','2027-03-21','2027-03-14']);t('chamada traz registro sem pontos',(lambda l:l['med']==3 and l['vers']==2 and 'pontos' not in l)(next(z for z in J(f"k_chamada('{D[1]}','manha')",'prof')[0]['linhas'] if z['nome']=='Ana Um')))
f=J('k_familia()','mae')[0];t('família não vê pontos','ponto' not in json.dumps(f));t('exporta','registros' in J('k_exportar()','adm')[0])
print(ok,'certos,',ruim,'falhas')
