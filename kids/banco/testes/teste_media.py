src=open('./teste_tops.py').read();exec(src[:src.index("# culto\n")].replace("set modo='melhores',valor=3;delete from","set valor=70;delete from"))
ok=ruim=0
T=lambda tr=1:J(f'k_tops(2027,{tr})','sec')[0];N=lambda tr=1:{x['nome']:x for x in T(tr)['criancas']}
x=N();print({n:(z['pct'],z['nd'],z['top']) for n,z in x.items()})
# possível da Ana: 3 presenças + 1 dia com meditação (10) e versículo (5) = 45; fez 30+10+5(só 1 versículo conta)=45
t('Ana 100%, versículo extra não passa',x['Ana Um']['pct']==100);t('Bia atrasou e não entregou',x['Bia Dois']['pct']==53);t('faltas baixam, com ou sem motivo',x['Caio Tres']['pct']==22)
t('poucos domingos não é top',not x['Ana Um']['top']);G=lambda **k:sql("select public.k_top_regras($j$"+json.dumps(dict(programa='Nova Kids',**k))+"$j$::json)",U['sec'])[1]
t('mínimo 3',G(minimo=3)=='' and [n for n,z in N().items() if z['top']]==['Ana Um']);t('média 50 aceita duas',G(valor=50)=='' and {n for n,z in N().items() if z['top']}=={'Ana Um','Bia Dois'});t('acima de 100 não',G(valor=101)!='');t('mínimo zero não',G(minimo=0)!='')
# datas
su("delete from public.top_periodos where ano=2027");Pp=lambda a=2027:[(z['ini'],z['fim']) for z in J(f'k_tops({a},1)','sec')[0]['periodos']]
t('padrão 2028: 3 trimestres',Pp(2028)==[('2028-02-01','2028-04-30'),('2028-05-01','2028-07-31'),('2028-08-01','2028-11-30')]);t('4º de 2027 não existe','não existe' in sql('select public.k_top_fechar(2027,4,true)',U['sec'])[1]);t('2026 comum',Pp(2026)[3]==('2026-10-01','2026-12-31'))
def Dt(L,u='sec'): return sql("select public.k_top_periodos(2027,$j$"+json.dumps(dict(lista=[dict(tri=i+1,ini=a,fim=b) for i,(a,b) in enumerate(L)]))+"$j$::json)",U[u])[1]
B=[('2027-02-07','2027-05-02'),('2027-05-03','2027-07-31'),('2027-08-01','2027-10-31')]
t('professor não muda datas','permissão' in Dt(B,'prof'));t('datas mudam',Dt(B)=='' and Pp()==B);t('sobrepor não','antes de o anterior' in Dt([B[0],('2027-05-02','2027-07-31'),*B[2:]]));t('vazia não','Confira' in Dt([('','2027-05-02'),*B[1:]]))
F=lambda tr,s='true':sql(f"select public.k_top_fechar(2027,{tr},{s})",U['sec'])[1];t('ainda não terminou','não terminou' in F(1));R('2027-05-02 11:00');t('último dia ainda conta','não terminou' in F(1));R('2027-05-03 11:00');t('avisa aberto',T(2)['abertos']==[1]);t('fecha',F(1)=='' and T(2)['abertos']==[]);t('data de fechado não muda','fechado' in Dt([('2027-02-01','2027-05-02'),*B[1:]]));t('registro travado','já foi fechado' in g('prof',a,D[1],1))
# visitantes
R('2027-03-14 09:00');V=lambda u,p=None,d=D[2]:J(f"k_visitas('{d}','manha',{'null' if not p else chr(39)+p+chr(39)})",u)
def Vi(u,d=D[2],p=None,**k):
    o=dict(nome='Visita Um',idade='6',sala='amarela',responsavel='Tia Rosa',whatsapp='(92) 98888-7777',aceite=True);o.update(k);return sql(f"select public.k_visitar('{d}','manha',{'null' if not p else chr(39)+p+chr(39)},$j${json.dumps(o)}$j$::json)",U[u])[1]
S=V('prof')[0]['salas'];print(S);s0=S[0];outra=next(z for z in('amarela','vermelha','laranja','azul') if z not in S)
t('sem autorização não guarda','autorização' in Vi('prof',sala=s0,aceite=False));t('sem responsável não','responsável' in Vi('prof',sala=s0,responsavel=''));t('idade','idade' in Vi('prof',sala=s0,idade='40'));t('zap','WhatsApp' in Vi('prof',sala=s0,whatsapp='123'))
t('professor registra na sala dele',Vi('prof',sala=s0)=='');t('noutra não','permissão' in Vi('prof',sala=outra));t('noutro professor não','permissão' in Vi('prof',sala=s0,p=E['prof2']));t('secretaria em qualquer',Vi('sec',sala=outra,nome='Visita Dois')=='')
v=V('prof')[0];t('vê só a dele',[z['nome'] for z in v['vieram']]==['Visita Um'] and v['vieram'][0]['vezes']==1);i=v['vieram'][0]['id'];w=V('sec')[0];t('secretaria vê as duas',len(w['vieram'])==2 and len(w['salas'])==6);k2=next(z['id'] for z in w['vieram'] if z['nome']=='Visita Dois')
t('volta com um toque',Vi('prof',d=D[1],id=i)=='' and V('prof')[0]['vieram'][0]['vezes']==2);t('visitante de outra sala não','permissão' in Vi('prof',d=D[1],id=k2));t('futuro não',Vi('prof',d='2027-03-21',sala=s0)!='')
t('não vira chamada nem top','Visita' not in json.dumps(J(f"k_chamada('{D[2]}','manha')",'prof')[0])+json.dumps(T()));t('lista geral só coordenação','permissão' in J('k_visitantes()','prof')[1] and len(J('k_visitantes()','adm')[0])==2)
t('desfaz uma',sql(f"select public.k_desfaz_visita('{i}','{D[1]}','manha')",U['prof'])[1]=='' and su('select count(*) from public.visitantes')=='2');t('não desfaz a dos outros','permissão' in sql(f"select public.k_desfaz_visita('{k2}','{D[2]}','manha')",U['prof'])[1])
t('professor não apaga','permissão' in sql(f"select public.k_apagar_visitante('{i}')",U['prof'])[1]);t('virou aluno',sql(f"select public.k_visitante_aluno('{i}','{a}')",U['sec'])[1]=='' and su(f"select count(*) from public.visitantes where id='{i}'")=='0' and any(z['depois']=='Visitou em 14/03/2027' for z in J(f"k_historico('{a}')",'adm')[0]))
t('desfazer a única apaga os dados',sql(f"select public.k_desfaz_visita('{k2}','{D[2]}','manha')",U['sec'])[1]=='' and su('select count(*) from public.visitantes')=='0');t('exporta',all(z in J('k_exportar()','adm')[0] for z in('visitantes','visitas','top_periodos')))
for tb in('visitantes','visitas','top_periodos'): t('fechada '+tb,'permission denied' in sql(f'select * from public.{tb}',U['adm'],'authenticated')[1])
su(f"insert into auth.users(email) values('f@x.com')");uf=su("select id from auth.users where email='f@x.com'");su(f"insert into public.contas_familia values('{uf}','Fam','92999991111')");U['fam']=uf;t('família não vê visitante',V('fam')[1]!='')
print(ok,'certos,',ruim,'falhas')
