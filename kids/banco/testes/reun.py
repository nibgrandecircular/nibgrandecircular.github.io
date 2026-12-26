import re
s=open('./pres.py').read()
i=s.index("    for W,H in((1440,900),(1100,760)");j=s.index("  print('presença ponta")
novo='''    su('update public.equipe set simulacao=false')
    prox=su("select app.hoje()+7-extract(dow from app.hoje())::int")
    for W,H in((1440,900),(1100,760),(390,844)):
        g=ent(W,H,'adm@x.com');g.click('[data-r=presenca]');g.wait_for_selector('[data-v=reuniao]');g.click('[data-v=reuniao]');g.wait_for_selector('[data-l]');f(g,'reuniao')
    g=ent(1440,900,'adm@x.com');g.click('[data-r=presenca]');g.click('[data-v=reuniao]');g.wait_for_selector('[data-l]');g.click('[data-l]:has-text("Bruno") [data-s=faltou]');g.wait_for_selector('[data-l]:has-text("Bruno") [data-m]');g.select_option('[data-l]:has-text("Bruno") [data-m]','viagem');g.wait_for_timeout(300)
    g.click('[data-v=simulacao]');g.wait_for_selector('#quem');g.click('#quem');g.wait_for_selector('[data-k]');g.check('.li:has-text("Davi") input');g.check('.li:has-text("Carla") input');g.wait_for_selector('text=2 pessoas marcadas');f(g,'quem');g.click('#volta');g.wait_for_selector('[data-l]:has-text("Davi")');f(g,'simul')
    g.click('#vqr');g.wait_for_selector('#a4:not([disabled])');f(g,'folhas');g.select_option('#sm',index=1);g.wait_for_function("document.querySelectorAll('.cartazes canvas').length===3")
    for a in('a4','a3'):
        with g.expect_download() as d: g.click('#'+a)
        d.value.save_as(f'./tela/{a}.pdf');print(d.value.suggested_filename)
    g.select_option('#sm',index=0);g.wait_for_selector('#a4:not([disabled])')
    cod=su(f"select codigo from app.qr_reuniao where dia='{prox}' and turno='manha'")
    fn=su("select pg_get_functiondef('public.k_chegada(text)'::regprocedure)");su(re.sub(r"now\\(\\) at time zone 'America/Manaus'",f"timestamp '{prox} 07:04'",fn))
    k=b.new_context(viewport=dict(width=390,height=844),locale='pt-BR').new_page();k.on('pageerror',lambda e:er.append(str(e)));k.route('**/fonts.g*',lambda r:r.abort());k.goto('http://localhost:8080/#reuniao='+cod);k.fill('[name=email]','elisa@x.com');k.fill('[name=senha]','teste1234');k.click('form .b');k.wait_for_selector('text=Chegada registrada às 7h04');f(k,'chegou');assert '4 minutos depois das 7h' in k.inner_text('main');k.click('#ini');k.wait_for_selector('[data-r=presenca]');k.click('[data-r=presenca]');k.wait_for_selector('text=Presenças no ano');f(k,'minhas2')
    k.evaluate("location.hash='#reuniao="+'0'*32+"'");k.wait_for_selector('text=Este QR não vale');k.click('#ini')
    g.goto('http://localhost:8080/');g.wait_for_selector('#nova');g.click('[data-r=presenca]');g.click('[data-v=criancas]')if g.query_selector('[data-v=criancas]') else 0;g.wait_for_selector('.salas')
'''
s=s[:i]+novo+s[j:];s=s.replace("print('presença","print('reunião");s=s.replace("import subprocess,time","import subprocess,time,re");exec(s)
