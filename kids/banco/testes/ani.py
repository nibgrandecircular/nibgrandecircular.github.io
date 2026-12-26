s=open('./topsui.py').read();i=s.index("    k=ent(390,844,'elisa");j=s.index("'''+s[j:]")
s=s[:i]+'''    a=ent(1440,900,'adm@x.com');a.click('[data-r=aniv]');a.wait_for_selector('#m');n=lambda:int(re.sub('[^0-9]','',a.inner_text('#n')) or 0);R=[]
    for me in range(1,13):
        a.select_option('#m',str(me));tot=n();som=0
        for sl in('baby','verde','azul','amarela','vermelha','laranja'):
            a.click(f'[data-seg=asala] [data-v={sl}]');som+=n();a.click(f'[data-seg=asala] [data-v={sl}]')
        assert som<=tot==n();R.append((me,tot,som))
    print(R);me=max(R,key=lambda x:x[2])[0];a.select_option('#m',str(me));f(a,'aniv');a.click('[data-seg=aturno] [data-v=manha]');x=n();a.click('[data-seg=aturno] [data-v=tarde]');print(x,n(),R[me-1]);a.click('#alimpa');a.wait_for_selector('#alimpa',state='hidden');assert n()==R[me-1][1]
    with a.expect_download() as d: a.click('#acsv')
    d.value.save_as('/tmp/an.csv');print(open('/tmp/an.csv',encoding='utf-8-sig').read()[:300])
    g=ent(390,844,'adm@x.com');g.evaluate('ROTA.aniv()');g.wait_for_selector('#m');f(g,'aniv')
'''+s[j:]
exec(s.replace("print('tops","print('aniv"))
