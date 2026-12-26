s=open('./pres.py').read();i=s.index("    for W,H in((1440,900),(1100,760)");j=s.index("  print('presença ponta")
s=s[:i]+'''    open('/tmp/copia.json','w').write(su('select public.srv_copia()'));subprocess.run(['node','/tmp/c.cjs'],check=True);print('cópia bytes',len(open('/tmp/teste.copia','rb').read()))
    a=ent(1440,900,'adm@x.com');a.click('#copia');a.wait_for_selector('text=ainda não está ligado');su("update app.backup set marca=repeat('a',64),ultimo=now(),criancas=16");a.click('#volta');a.wait_for_selector('#copia');a.click('#copia');a.wait_for_selector('text=Backup em dia')
    a.set_input_files('[name=a]','/tmp/teste.copia');a.fill('[name=s]','errada');a.click('form .b');a.wait_for_selector('text=A senha não confere');a.fill('[name=s]','senha de teste 1');a.click('form .b');a.wait_for_selector('text=A cópia abriu certo');f(a,'backup');t=a.inner_text('#rs');assert '16 crianças' in t,t
    with a.expect_download() as d: a.click('#pl1')
    d.value.save_as('/tmp/c.csv');c=open('/tmp/c.csv',encoding='utf-8-sig').read();assert c.count('Exemplo')>16;print(c.splitlines()[1])
    su("update app.backup set ultimo=now()-interval '3 days'");a.click('#volta');a.wait_for_selector('#avB');k=ent(390,844,'adm@x.com');k.click('#copia');k.wait_for_selector('form');f(k,'backup')
'''+s[j:];exec(s.replace("print('presença","print('backup"))
