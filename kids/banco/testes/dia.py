s=open('./pres.py').read();i=s.index("    for W,H in((1440,900),(1100,760)");j=s.index("  print('presença ponta")
s=s[:i]+'''    from PIL import Image,ImageDraw
    im=Image.effect_noise((3000,4000),40).convert('RGB');im.save('/tmp/f.jpg',quality=90);im.resize((300,400)).save('/tmp/p.jpg')
    def nova(url='',W=390):
        g=b.new_context(viewport=dict(width=W,height=844),locale='pt-BR').new_page();g.on('pageerror',lambda e:er.append(str(e)));g.on('dialog',lambda d:d.accept());g.route('**/fonts.g*',lambda r:r.abort());g.goto('http://localhost:8080/'+url);return g
    a=ent(1440,900,'adm@x.com');a.click('#nova');a.wait_for_selector('[name=t_dados]');a.check('[name=t_dados]');a.check('[name=t_imagem]');a.check('[name=t_foto]');a.fill('[name=aceite]','Rosa Exemplo');a.fill('[name=nome]','Nina Exemplo');a.fill('[name=nasc]','2020-05-05');a.click('[data-seg=turno] [data-v=manha]')
    a.set_input_files('#foto','/tmp/p.jpg');a.wait_for_selector('text=pode ficar borrada');a.set_input_files('#foto','/tmp/f.jpg');a.wait_for_function("document.querySelector('#fotoQ').textContent===''")
    R=a.locator('[data-f=responsavel]').first;R.locator('[name=fn]').fill('Rosa Exemplo');R.locator('[name=fd]').fill('Tia');R.locator('[name=fw]').fill('92 98888-7777');a.click('#maisR');a.locator('#maisResp [name=fn]').fill('Avó Zilda');a.locator('#maisResp [name=fd]').fill('Avó')
    a.click('form .fim .b');a.wait_for_selector('#irmao');a.set_viewport_size(dict(width=1440,height=1700));f(a,'dia-novo');assert a.locator('[data-dar]').count()==2;assert su("select lado from public.fotos_grandes")=='1400',su("select lado from public.fotos_grandes");print('foto KB',int(su("select length(imagem) from public.fotos_grandes"))//1024)
    with a.expect_download() as d: a.click('#bxF')
    d.value.save_as('/tmp/b.jpg');print(d.value.suggested_filename,Image.open('/tmp/b.jpg').size)
    a.click('#irmao');a.wait_for_selector('[data-limpa]');assert a.input_value('[data-f=responsavel] [name=fn]')=='Avó Zilda';a.locator('[data-limpa]').first.click();a.check('[name=t_dados]');a.fill('[name=aceite]','Rosa Exemplo');a.fill('[name=nome]','Igor Exemplo');a.fill('[name=nasc]','2017-05-05');a.click('form .fim .b');a.wait_for_selector('h1:has-text("Igor")');assert su("select count(*) from public.responsaveis where nome='Rosa Exemplo'")=='1'
    a.click('[data-vai]');a.wait_for_selector('.qrt canvas');a.wait_for_timeout(100);f(a,'dia-qr')
    import cv2,zxingcpp
    def le(g):
        g.wait_for_timeout(300);g.screenshot(path='/tmp/q.png');z=zxingcpp.read_barcodes(cv2.imread('/tmp/q.png'));return z[0].text if z else ''
    l=le(a);assert '#convite=' in l,l
    a.click('dialog [data-x]') if a.query_selector('dialog') else 0;k=nova(l.split('8080/')[1]);k.wait_for_selector('text=Nina e Igor')if 'Nina e Igor' in k.inner_text('main') else k.wait_for_selector('text=Igor e Nina');f(k,'dia-convite');k.fill('[name=email]','rosa@x.com');k.fill('[name=senha]','teste1234');k.click('form .b');k.wait_for_selector('.filho');assert k.locator('.filho').count()==2;f(k,'dia-tia')
    k.click('#nova');k.wait_for_selector('.sou');k.click('.sou [data-v=Tia]');f(k,'dia-pedido')
    # professor que é responsável: acha sozinho
    su("update public.equipe set whatsapp='92955551111' where nome='Elisa Exemplo'");su("with r as (insert into public.responsaveis(nome,whatsapp) values('Elisa E','92955551111') returning id) insert into public.vinculos(crianca_id,responsavel_id,parentesco) select c.id,r.id,'mae' from r,public.criancas c where c.nome='Theo Exemplo'")
    p1=ent(390,844,'elisa@x.com');p1.click('nav [data-r=meus]');p1.wait_for_selector('.filho:has-text("Theo")');f(p1,'dia-prof')
    # já tem acesso e recebe outro convite
    su("with r as (insert into public.responsaveis(nome,whatsapp) values('Rosa R','92911112222') returning id) insert into public.vinculos(crianca_id,responsavel_id,parentesco) select c.id,r.id,'responsavel' from r,public.criancas c where c.nome='Samuel Exemplo'")
    a.click('[data-r=criancas]');a.click('[data-c]:has-text("Samuel")');a.wait_for_selector('[data-f=responsavel] [data-dar]');a.click('[data-f=responsavel] [data-dar]');a.wait_for_selector('.qrt canvas');l=le(a)
    a.click('dialog [data-x]') if a.query_selector('dialog') else 0;k=nova(l.split('8080/')[1]);k.click('#ja');k.fill('[name=email]','rosa@x.com');k.fill('[name=senha]','teste1234');k.click('form .b');k.wait_for_selector('.filho');assert k.locator('.filho').count()==3
    a.set_viewport_size(dict(width=1440,height=900));a.click('[data-r=familias]');a.click('#ab');a.wait_for_selector('#car');a.click('#car');a.wait_for_selector('#a4:not([disabled])');f(a,'dia-cartaz')
'''+s[j:];exec(s.replace("print('presença","print('dia do cadastro"))
