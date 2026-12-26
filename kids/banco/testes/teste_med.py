import datetime
src=open('./teste.py').read();exec(src[:src.index("# tabelas fechadas")])
J=lambda q,u:(lambda r:(json.loads(r[0]) if r[0] else None,r[1]))(sql('select public.'+q,U[u]))
for tb in('meditacoes','meditacao_baixas'):
    for r_,u in(('anon',None),('authenticated',U['adm'])): t('aberta '+tb,'permission denied' in sql(f'select * from public.{tb}',u,r_)[1])
for f in("k_minhas_meditacoes()","k_publicar(null,true)","arquivo_ver('x')"): t('anon '+f,'permission denied' in sql('select public.'+f,None,'anon')[1])
h=datetime.date.fromisoformat(su('select app.hoje()'));D=str(h+datetime.timedelta((6-h.weekday())%7))
def fam(k,nasc):
    U[k]=su(f"insert into auth.users(email) values('{k}@x.com') returning id");su(f"insert into public.contas_familia values('{U[k]}','Fam {k}','92988880000')")
    r=su(f"insert into public.responsaveis(nome,whatsapp,user_id) values('Fam {k}','92988880000','{U[k]}') returning id")
    for n in nasc: c=su(f"insert into public.criancas(nome,nascimento,turno) values('C {n}','{n}','manha') returning id");su(f"insert into public.vinculos(crianca_id,responsavel_id,parentesco) values('{c}','{r}','mae')")
y=h.year;fam('a',[f'{y-5}-01-10',f'{y-9}-01-10']);fam('b',[f'{y-3}-01-10'])
sa=lambda n:su(f"select app.sala_idade('{n}',app.hoje())");s1,s2,s3=sa(f'{y-5}-01-10'),sa(f'{y-9}-01-10'),sa(f'{y-3}-01-10');t('3 salas',len({s1,s2,s3})==3)
A=lambda s,x='a'*12:f'{D}/{s}-{x}.pdf'
up=lambda u,n:sql(f"insert into storage.objects(bucket_id,name) values('meditacoes','{n}')",U[u])[1]
t('secretaria envia',up('sec',A(s1))=='' and up('sec',A(s2))=='');t('professor não envia','row-level' in up('prof',A(s3)));t('família não envia','row-level' in up('a',A(s3)));t('nome estranho','row-level' in up('sec','../x.pdf'))
Po=lambda u,s,ar='',li='':sql(f"select public.k_por_meditacao('{D}','{s}','Fé','{ar}','{li}')",U[u])
t('guarda',Po('sec',s1,A(s1))[1]=='');t('professor não','permissão' in Po('prof',s1,A(s1))[1]);t('link de fora','Google Drive' in Po('sec',s2,'','https://mau.com/x')[1]);t('link do Drive',Po('sec',s2,'','https://drive.google.com/file/d/abc/view')[1]=='');t('nada','Escolha' in Po('sec',s3)[1])
V=lambda u:int(sql("select count(*) from storage.objects",U[u])[0]);M=lambda u:J('k_minhas_meditacoes()',u)[0]
t('não publicada não aparece',M('a')==[] and V('a')==0 and V('sec')==2)
L=J(f"k_meditacoes('{D}')",'sec')[0];t('6 salas',len(L)==6);ids={x['sala']:x['id'] for x in L}
for s in(s1,s2): sql(f"select public.k_publicar('{ids[s]}',true)",U['sec'])
t('família vê as duas salas dela',{x['sala'] for x in M('a')}=={s1,s2} and V('a')==1);t('outra sala não vê',M('b')==[] and V('b')==0);t('professor só da sala dele',all(x['sala'] in su(f"select string_agg(x,',') from app.salas_do_prof('{E['prof']}') x") for x in J(f"k_meditacoes('{D}')",'prof')[0]))
sql(f"select public.k_baixei('{ids[s1]}')",U['a']);sql(f"select public.k_baixei('{ids[s1]}')",U['a']);sql(f"select public.k_baixei('{ids[s1]}')",U['b']);t('conta quem baixou',next(x for x in J(f"k_meditacoes('{D}')",'sec')[0] if x['sala']==s1)['baixaram']==1)
t('trocar devolve o antigo',Po('sec',s1,A(s1,'b'*12))[0]==A(s1));t('despublica',sql(f"select public.k_publicar('{ids[s1]}',false)",U['sec'])[1]=='' and {x['sala'] for x in M('a')}=={s2});t('família não apaga',sql(f"delete from storage.objects where name='{A(s1)}'",U['a'])[1]=='' and V('sec')==2);sql(f"delete from storage.objects where name='{A(s1)}'",U['sec']);t('secretaria apaga',V('sec')==1)
t('tira',sql(f"select public.k_tirar_meditacao('{ids[s1]}')",U['sec'])[0]==A(s1,'b'*12));t('sem acesso',V('pend')==0);t('exporta',len(J('k_exportar()','adm')[0]['meditacoes'])==1)
su(f"insert into public.meditacoes(semana,sala_id,arquivo,publicada_em) values('{h-datetime.timedelta((h.weekday()+1)%7+21)}','{s1}','2026-01-04/x-aaaaaaaaaaaa.pdf',now())");t('velha some da família',{x['sala'] for x in M('a')}=={s2})
print(ok,'certos,',ruim,'falhas')
