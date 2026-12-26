# nota do domingo: a conta da secretaria (planilha), com o culto; criança atípica; quem vê o quê
src=open('./teste_tops.py').read();exec(src[:src.index("x=K();print")])
ok=ruim=0;su("delete from public.registros where true;delete from public.presencas where true;delete from public.chamadas where true;delete from public.cultos where true;update public.top_regras set minimo=1 where true")
R('2027-05-30 11:00');su("delete from public.top_periodos where true;insert into public.top_periodos values(2027,1,'2027-02-14','2027-05-30')")
DD=[str(datetime.date(2027,3,7)+datetime.timedelta(7*i)) for i in range(12)]
def limpa(): su("delete from public.registros where true;delete from public.presencas where true;delete from public.chamadas where true;delete from public.cultos where true")
def monta(c,falta=0,atraso=0,med=(12,0,0),vers=48,culto=12,prof='prof',vq=4):
    su('update public.chamadas set fechada_em=null where true')
    M=[3]*med[0]+[2]*med[1]+[1]*med[2]+[0]*12
    for i,dd in enumerate(DD):
        f=i>=12-falta;pres(prof,c,dd,'faltou' if f else 'presente','08:10' if i<atraso else '')
        n=min(vq,vers);vers-=n;e=g0('sec',c,dd,'0' if f else str(M[i]),str(n) if vq else 'null');assert not e,e
        if i<culto: assert sql(f"select public.k_marcar_culto('{c}','{dd}',true)",U['sec'])[1]=='' 
    su("update public.chamadas set fechada_em=now()")
N1=lambda:{x['nome']:x for x in J('k_tops(2027,1)','sec')[0]['criancas']}
def caso(txt,esp,top,**k):
    limpa();monta(b,culto=12);monta(a,**k);z=N1()['Ana Um'];t(f"{txt}: {z['nota']} top={z['top']}",abs(z['nota']-esp)<.011 and z['top']==top)
for v in[dict(txt='tudo perfeito',esp=10,top=True),dict(txt='1 falta',esp=9.17,top=True,falta=1,vers=44,culto=11),dict(txt='2 faltas',esp=8.33,top=False,falta=2,vers=40,culto=10),dict(txt='nunca foi ao culto',esp=8,top=False,culto=0),dict(txt='5 domingos sem culto',esp=9.17,top=True,culto=7),dict(txt='9,0 exato é top',esp=9,top=True,culto=6),dict(txt='só meditação boa',esp=9.6,top=True,med=(0,12,0)),dict(txt='só regular',esp=9.2,top=True,med=(0,0,12)),dict(txt='12 atrasos',esp=9,top=True,atraso=12),dict(txt='metade dos versículos',esp=9,top=True,vers=24)]: caso(**v)
G=lambda p='Nova Kids',**k:sql("select public.k_top_regras($j$"+json.dumps(dict(programa=p,**k))+"$j$::json)",U['sec'])[1]
limpa();monta(b);monta(a,culto=6);t('9,0 exato sai se desmarcar',G(exata=False)=='' and not N1()['Ana Um']['top']);G(exata=True)
# igual à planilha de 2026: 4 itens de 2,5, sem culto, meditação 2,5/2/1,5
t('dá para voltar à regra de 2026',G(presenca=2.5,pontualidade=2.5,med_otimo=2.5,med_bom=2,med_regular=1.5,versiculo=2.5,culto=0)=='')
limpa();monta(b);monta(a,atraso=1,vers=46,med=(4,8,0));t('mesma nota da planilha',abs(N1()['Ana Um']['nota']-(2.5+(30-1)/12+46*2.5/4/12+4*2.5/12+8*2/12))<.011);G(presenca=2,pontualidade=2,med_otimo=2,med_bom=1.6,med_regular=1.2,versiculo=2,culto=2)
# mês de 5 domingos (maio) e de 4 (março): a conta acompanha
limpa();monta(b);monta(a);Me=lambda m:J(f'k_mes(2027,{m})','sec')[0];z5=Me(5);z4=Me(3);c5=next(x for x in z5['criancas'] if x['nome']=='Ana Um');c4=next(x for x in z4['criancas'] if x['nome']=='Ana Um')
t('maio tem 5 domingos',len(z5['domingos'])==5 and c5['nd']==4 and c5['nm']==4);t('março tem 4',len(z4['domingos'])==4 and c4['nd']==4 and c4['nm']==4 and c4['nota']==10);su("delete from public.registros where dia='2027-03-28'");c4=next(x for x in Me(3)['criancas'] if x['nome']=='Ana Um');t('domingo sem meditação não tira ponto',c4['nm']==3 and c4['nota']==10);t('professor não vê a folha','permissão' in J('k_mes(2027,3)','prof')[1])
# atípica
q=json.loads(sql(f"select public.k_crianca('{a}')",U['adm'])[0]);t('começa não atípica',q['atipica'] is False and q['atipica_desc']=='')
def salva(u='sec',**k):
    o=dict(id=a,nome=q['nome'],nascimento=q['nascimento'],turno=q['turno'],professor=q['professor'],saude=q['saude'],aceite_nome='Mae',termos=q['termos'],familia=[dict(x,busca=True) for x in q['familia']]);o.update(k);return sql("select public.k_salvar_crianca($j$"+json.dumps(o)+"$j$::json)",U[u])[1]
t('marca atípica',salva(atipica=True,atipica_desc='Autismo, nível 1')=='');z=json.loads(sql(f"select public.k_crianca('{a}')",U['prof'])[0]);t('professor dela vê',z['atipica'] and z['atipica_desc']=='Autismo, nível 1');t('outro professor não','permissão' in sql(f"select public.k_crianca('{a}')",U['prof2'])[1])
t('lista tem só o sinal',(lambda l:next(x for x in l if x['id']==a)['atipica'] and 'Autismo' not in json.dumps(l))(J('k_criancas()','sec')[0]));t('professor não muda','permissão' in salva('prof',atipica=False))
t('histórico',any(x['campo']=='Criança atípica' and x['depois']=='Sim: Autismo, nível 1' for x in J(f"k_historico('{a}')",'adm')[0]));t('salvar sem o campo não apaga',salva()=='' and su(f"select atipica from public.criancas where id='{a}'")=='t')
limpa();monta(b);monta(a,falta=3,vers=36,culto=9);z=N1()['Ana Um'];t(f"atípica com 3 faltas {z['nota']}",z['nota']==7.5 and z['top'] and z['lim']==7);limpa();monta(b);monta(a,falta=4,vers=32,culto=8);t('atípica abaixo de 7 não',not N1()['Ana Um']['top'])
t('desmarcar limpa o texto',salva(atipica=False,atipica_desc='x')=='' and su(f"select atipica_desc from public.criancas where id='{a}'")=='')
t('exporta',all(k in J('k_exportar()','adm')[0]['criancas'][0] for k in('atipica','atipica_desc')))
# baby: presença, pontualidade, meditação completa e culto
G('Nova Baby',minimo=1);limpa();monta(y,prof='prof2',vers=0,vq=0);t('baby perfeito',N1()['Baby Um']['nota']==10 and N1()['Baby Um']['top']);limpa();monta(y,prof='prof2',vers=0,vq=0,med=(9,0,0));t('baby sem 3 meditações',N1()['Baby Um']['nota']==9.38)
# família informa pelo link
i=su("insert into auth.users(email) values('at@x.com') returning id");su(f"insert into public.contas_familia values('{i}','Mae At','92999993333')");U['at']=i
o=dict(nome='Neto Um',nascimento='2020-01-10',turno='manha',parentesco='mae',aceite=True,atipica=True,atipica_desc='Paralisia cerebral');pd=sql("select public.k_pedir($j$"+json.dumps(o)+"$j$::json)",U['at']);t('família informa',pd[1]=='');p=next(x for x in J('k_pedidos()','sec')[0]['pedidos'] if x['nome']=='Neto Um');t('secretaria vê no pedido',p['atipica'] and p['atipica_desc']=='Paralisia cerebral')
n=sql(f"select public.k_decidir('{p['id']}','nova')",U['sec'])[0];t('aprovada leva o campo',su(f"select atipica_desc from public.criancas where id='{n}'")=='Paralisia cerebral');t('família corrige',sql(f"select public.k_familia_mudar('{n}','',false,false,true,'Autismo')",U['at'])[1]=='' and J('k_familia()','at')[0]['criancas'][0]['atipica_desc']=='Autismo');t('sem mandar, não muda',sql(f"select public.k_familia_mudar('{n}','',false,false)",U['at'])[1]=='' and su(f"select atipica from public.criancas where id='{n}'")=='t');t('de outro não','permissão' in sql(f"select public.k_familia_mudar('{a}','',false,false,false,'')",U['at'])[1])
print(ok,'certos,',ruim,'falhas')
