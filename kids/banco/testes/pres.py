import subprocess,time
from playwright.sync_api import sync_playwright
Q=['psql','-h','localhost','-p','5433','-U','postgres','-qtA','kids']
subprocess.run(['sh','./zera.sh'],capture_output=True)
for f in('exemplo','exemplo_presenca'): subprocess.run(Q+['-f',f'./kids/teste/{f}.sql'])
su=lambda q:subprocess.run(Q+['-c',q],capture_output=True,text=True).stdout.strip()
u=su("insert into auth.users(email) values('adm@x.com') returning id");su(f"insert into public.equipe(nome,papel,situacao,user_id) values('Gustavo Castro','admin','aprovado','{u}')")
for n in('Elisa','Carla'):
    v=su(f"insert into auth.users(email) values('{n.lower()}@x.com') returning id");su(f"update public.equipe set user_id='{v}' where nome='{n} Exemplo'")
s=subprocess.Popen(['node','srv.js'],cwd='.');time.sleep(1);er=[]
VZ="[...document.querySelectorAll('*')].filter(e=>e.scrollWidth>e.clientWidth+1&&!['hidden','auto'].includes(getComputedStyle(e).overflowX)&&getComputedStyle(e).display!=='inline'&&getComputedStyle(e).display!=='none').map(e=>e.tagName+'.'+e.className+' '+e.textContent.slice(0,30))"
try:
  with sync_playwright() as p:
    b=p.chromium.launch()
    def ent(W,H,m):
        g=b.new_context(viewport=dict(width=W,height=H),locale='pt-BR',timezone_id='America/Manaus').new_page();g.on('pageerror',lambda e:er.append(str(e)));g.on('dialog',lambda d:d.accept(getattr(g,'resp','') or ''));g.route('**/fonts.g*',lambda r:r.abort())
        g.goto('http://localhost:8080/');g.fill('[name=email]',m);g.fill('[name=senha]','teste1234');g.click('form .b');g.wait_for_selector('[data-r=presenca]');return g
    def f(g,n): g.wait_for_timeout(350);g.screenshot(path=f'./tela/z{g.viewport_size["width"]}-{n}.png',full_page=g.viewport_size['width']<500);[print(g.viewport_size['width'],n,'vaza',q) for q in g.evaluate(VZ)[:5]]
    for W,H in((1440,900),(1100,760),(390,844),(360,740)):
        g=ent(W,H,'adm@x.com');f(g,'inicio');g.click('[data-r=presenca]');g.wait_for_selector('#gd');f(g,'geral');g.click('[data-r=atencao]');g.wait_for_selector('#min');f(g,'atencao');g.click('[data-c]:has-text("Isaque")');g.wait_for_selector('.meses');f(g,'freq')
    g=ent(1440,900,'adm@x.com');g.click('[data-r=atencao]');g.click('[data-v=ano]');g.wait_for_selector('#min option[value="8"]',state='attached');g.select_option('#min','5');t=g.inner_text('#lista');assert 'Samuel' in t and 'Sofia' not in t,t
    g.click('[data-v=atrasos]');g.wait_for_function("document.querySelector('#min').selectedOptions[0].text==='Qualquer atraso'");t=g.inner_text('#lista');assert 'Manuela' in t and 'Laura' in t,t
    # professora com pendências
    for W,H in((1440,900),(390,844)):
        k=ent(W,H,'elisa@x.com');f(k,'prof');k.click('[data-r=presenca]');k.wait_for_selector('[data-i]');f(k,'minhas');k.click('[data-i]');k.wait_for_selector('[data-l]')
        if W==390: k.click('#reabre')if k.query_selector('#reabre') else 0;k.wait_for_selector('#fecha')
        k.click('[data-l]:has-text("Manuela") [data-s=presente]');k.wait_for_selector('[data-l]:has-text("Manuela") [data-h]');k.fill('[data-h]','16:42');k.locator('[data-h]').blur();k.wait_for_selector('.at');assert 'Atrasou 12 min' in k.inner_text('#linhas');k.fill('[data-o]','Pneu furou');k.locator('[data-o]').blur();k.wait_for_timeout(300)
        k.click('[data-l]:has-text("Isaque") [data-s=faltou]');k.wait_for_selector('[data-m]');k.select_option('[data-m]','doenca');k.wait_for_timeout(400);k.click('#outra');k.wait_for_selector('#bq');k.fill('#bq','pedro');f(k,'busca');k.click('[data-a]');k.wait_for_selector('[data-x]');f(k,'chamada');assert 'Pneu furou'==k.input_value('[data-l]:has-text("Manuela") [data-o]')
        k.click('[data-x]');k.wait_for_function("!document.querySelector('[data-x]')");k.click('#fecha');k.wait_for_selector('#reabre');f(k,'fechada');assert '16h42, Atrasou 12 min' in k.inner_text('#linhas')
        k.click('#volta');k.wait_for_selector('[data-i]')
    k.click('[data-r=atencao]');k.click('[data-c]:has-text("Isaque")');k.wait_for_selector('[name=tx]');k.fill('[name=tx]','Teste de nota');k.click('form .b2');k.wait_for_selector('.h:has-text("Teste de nota")');k.click('.h:has-text("Teste de nota") [data-ed]');k.fill('.h textarea','Nota corrigida');k.click('text=Salvar correção');k.wait_for_selector('.h:has-text("corrigida depois")');k.click('.h:has-text("Nota corrigida") [data-ap]');k.wait_for_function("!document.body.innerText.includes('Nota corrigida')");k.click('#fic');k.wait_for_selector('.fam');k.click('#frq');k.wait_for_selector('.meses')
    g.click('[data-r=presenca]');g.wait_for_selector('#gd');g.resp='Congresso';g.click('#sem');g.wait_for_selector('text=Congresso');g.click('#sem');g.wait_for_selector('.kp');g.click('[data-r=criancas]');g.click('[data-c]:has-text("Isaque")');g.click('#frq');g.wait_for_selector('.meses');g.click('#volta');g.wait_for_selector('#hist')
  print('presença ponta a ponta; erros',er)
finally: s.kill()
