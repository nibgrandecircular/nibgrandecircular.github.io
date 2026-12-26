src=open('./teste.py').read();exec(src[:src.index("# tabelas fechadas")])
J=lambda q,u:(lambda r:(json.loads(r[0]) if r[0] else None,r[1]))(sql('select public.'+q,U[u]))
a,_=crianca(U['adm'],nome='Ana Um',nasc='2019-01-10',prof=E['prof']);b_,_=crianca(U['adm'],nome='Bia Dois',nasc='2019-01-10',prof=E['prof2'])
K=lambda:{x['nome']:x for x in J('k_crachas()','sec')[0]['lista']}
k=K();ca=k['Ana Um']['codigo'];import re
t('código de 6 sem letra confusa',all(re.fullmatch('[A-HJKMNP-Z2-9]{6}',x['codigo']) for x in k.values()) and len({x['codigo'] for x in k.values()})==len(k));t('falta imprimir',k['Ana Um']['sit']=='falta')
for u in('prof',): t('professor não lista',J('k_crachas()',u)[1]!='');t('professor não muda medida',sql('select public.k_cracha_medida(91,87)',U[u])[1]!='')
F=lambda i,u='sec':sql(f"select public.k_crachas_feitos(array['{i}']::uuid[])",U[u])[1]
t('marca feito',F(a)=='' and K()['Ana Um']['sit']=='feito');t('professor não marca',F(a,'prof')!='');su(f"update public.criancas set professor_id='{E['prof2']}' where id='{a}'");t('trocou de professor: refazer',K()['Ana Um']['sit']=='mudou' and K()['Ana Um']['codigo']==ca)
F(a);su(f"insert into public.termos(crianca_id,tipo,aceito,versao,responsavel_nome,em) values('{a}','imagem',not app.termo('{a}','imagem'),'x','Mae',clock_timestamp()+interval '1 s')");t('mudou a imagem: refazer',K()['Ana Um']['sit']=='mudou')
t('código não muda','não muda' in subprocess.run(['psql','-h','localhost','-p','5433','-U','postgres','-c',f"update public.criancas set codigo='AAAAAA' where id='{a}'",'kids'],capture_output=True,text=True).stderr)
t('professor dela abre',sql(f"select public.k_cracha('{ca}')",U['prof2'])[1]=='');t('outro não','permissão' in sql(f"select public.k_cracha('{ca}')",U['prof'])[1])
t('código errado','não vale' in sql("select public.k_cracha('ZZZZZZ')",U['sec'])[1]);t('sem login não',sql(f"select public.k_cracha('{ca}')",None,'anon')[1]!='')
t('medida',sql('select public.k_cracha_medida(91,87)',U['sec'])[1]=='' and J('k_crachas()','sec')[0]['a']==87);t('medida maluca','Use de' in sql('select public.k_cracha_medida(9,87)',U['sec'])[1]);t('um só',len(J(f"k_crachas(array['{a}']::uuid[])",'sec')[0]['lista'])==1);t('exporta',"crachas" in J('k_exportar()','adm')[0]);t('fechada','permission denied' in sql('select * from public.crachas',U['adm'],'authenticated')[1])
su(f"update public.criancas set ativa=false where id='{b_}'");t('quem saiu não entra','Bia Dois' not in K())
print(ok,'certos,',ruim,'falhas')
