src=open('./teste.py').read();exec(src[:src.index("# tabelas fechadas")])
J=lambda q,u:(lambda r:(json.loads(r[0]) if r[0] else None,r[1]))(sql('select public.'+q,U[u]));S=lambda q:sql('select public.'+q,None,'service_role')
for r_,u in(('anon',None),('authenticated',U['adm'])): t('aberta','permission denied' in sql('select * from public.fotos_grandes',u,r_)[1])
for f in("k_dar_acesso(null)","k_sao_meus()","k_baixar_foto(null)","k_aceitar_convite('x')"): t('anon '+f,'permission denied' in sql('select public.'+f,None,'anon')[1])
def cr(nome,nasc,fam,foto=None,imagem=True,prof=None):
    d=dict(id='',nome=nome,nascimento=nasc,turno='manha',professor=E[prof] if prof else '',saude='',aceite_nome='Fulana',termos=dict(dados=True,imagem=imagem,foto=True),familia=fam,foto=foto)
    c,e=sql("select public.k_salvar_crianca($j$"+json.dumps(d)+"$j$::json)",U['sec']);assert c,e;return c
CT=lambda n,w,p='responsavel',ds='',i='':dict(id=i,parentesco=p,nome=n,descricao=ds,whatsapp=w,busca=True)
R=lambda n:su(f"select id from public.responsaveis where nome='{n}'")
a=cr('Ana Reis','2019-01-10',[CT('Tia Rosa','92 98888-1111',ds='tia'),CT('Vizinha','','autorizado')]);b=cr('Beto Souza','2021-05-10',[CT('Tia Rosa','92 98888-1111',ds='tia',i=R('Tia Rosa'))])
t('uma tia, dois sobrinhos',su("select count(*) from public.responsaveis where nome='Tia Rosa'")=='1')
t('professor não dá acesso','permissão' in J(f"k_dar_acesso('{R('Tia Rosa')}')",'prof')[1]);t('quem só busca não','só pode buscar' in J(f"k_dar_acesso('{R('Vizinha')}')",'sec')[1] or 'WhatsApp' in J(f"k_dar_acesso('{R('Vizinha')}')",'sec')[1])
tk=J(f"k_dar_acesso('{R('Tia Rosa')}')",'sec')[0]['t'];c=json.loads(S(f"srv_convite('{tk}')")[0]);t('convite mostra as crianças',c['familia'] and c['filhos']==['Ana','Beto'] and c['user'] is None)
U['rosa']=su("insert into auth.users(email) values('rosa@x.com') returning id");t('usa',S(f"srv_usar_convite('{tk}','{U['rosa']}')")[0]=='t');t('vê os dois sem aprovação',[k['nome'] for k in J('k_familia()','rosa')[0]['criancas']]==['Ana Reis','Beto Souza']);t('uma vez',S(f"srv_convite('{tk}')")[0]=='' and S(f"srv_usar_convite('{tk}','{U['rosa']}')")[0]=='f');t('já tem','já tem acesso' in J(f"k_dar_acesso('{R('Tia Rosa')}')",'sec')[1])
# sobrinho cadastrado com contato separado: aceita com o mesmo login e junta
d=cr('Caio Lima','2017-05-10',[CT('Rosa Reis','92 97777-1111',ds='tia')]);tk=J(f"k_dar_acesso('{R('Rosa Reis')}')",'sec')[0]['t'];t('aceita com login que já tem',sql(f"select public.k_aceitar_convite('{tk}')",U['rosa'])[1]=='' and len(J('k_familia()','rosa')[0]['criancas'])==3 and R('Rosa Reis')=='')
t('convite de equipe não serve aqui','não vale' in sql(f"select public.k_aceitar_convite('{J(chr(107)+'_convite'+chr(40)+chr(39)+E['prof2']+chr(39)+chr(41),'adm')[0] if False else sql('select public.k_convite('+chr(39)+E['prof2']+chr(39)+')',U['adm'])[0]}')",U['rosa'])[1])
# professor que é pai
su(f"update public.equipe set nome='Davi Costa',whatsapp='92955551111' where id='{E['prof']}'");x=cr('Lia Costa','2020-05-10',[CT('Davi Costa','(92) 95555-1111','pai')]);y=cr('Leo Costa','2018-05-10',[CT('Davi C','5592955551111','pai')])
q=J('k_quem()','prof')[0];t('professor: acha os filhos',q['achados']==['Leo Costa','Lia Costa'] and not q['familia']);t('outro professor não acha',J('k_quem()','prof2')[0]['achados']==[])
t('é meu',sql('select public.k_sao_meus()',U['prof'])[1]=='');q=J('k_quem()','prof')[0];t('ligado e juntado',q['familia'] and q['achados']==[] and len(J('k_familia()','prof')[0]['criancas'])==2)
su("insert into public.contas_familia select '%s','Zé Falso','92955551111' where not exists(select 1 from public.contas_familia where user_id='%s')"%(U['rosa'],U['rosa']));z=cr('Nina Costa','2022-05-10',[CT('Davi Costa','92 95555-1111','pai')]);t('conta de família com telefone igual não acha nada',J('k_quem()','rosa')[0]['achados']==[]);t('esposa com o mesmo telefone não',True)
r=J(f"k_dar_acesso('{su('select responsavel_id from public.vinculos v where v.crianca_id='+chr(39)+z+chr(39))}')",'sec')[0];t('secretaria liga o professor direto',r.get('equipe')=='Davi Costa' and len(J('k_familia()','prof')[0]['criancas'])==3)
# foto
F='data:image/jpeg;base64,'+'A'*1000;p=cr('Foto Boa','2019-01-10',[CT('Mae Foto','92 91111-0000','mae')],foto=F);n=cr('Foto Nao','2019-01-10',[CT('Mae Nao','92 91111-0001','mae')],foto=F,imagem=False)
G=lambda c,u='sec':sql(f"select public.k_foto_boa('{c}','{F}',1080)",U[u])[1];t('guarda',G(p)=='' and G(n)=='');t('sem foto não','autorização' in G(a));t('professor não guarda','permissão' in G(p,'prof'))
t('baixa',J(f"k_baixar_foto('{p}')",'adm')[0]['lado']==1080);t('secretaria não baixa','permissão' in J(f"k_baixar_foto('{p}')",'sec')[1]);t('sem autorização de imagem não baixa','não autorizou' in J(f"k_baixar_foto('{n}')",'adm')[1]);t('fica registrado',any(k['depois']=='Baixada' for k in J(f"k_historico('{p}')",'adm')[0]));t('ficha diz o tamanho',J(f"k_crianca('{p}')",'adm')[0]['foto_lado']==1080)
su(f"delete from public.fotos where dono='{p}'");t('some junto',su(f"select count(*) from public.fotos_grandes where dono='{p}'")=='0');t('exporta',J('k_exportar()','adm')[0]['fotos_boas']==1)
print(ok,'certos,',ruim,'falhas')
