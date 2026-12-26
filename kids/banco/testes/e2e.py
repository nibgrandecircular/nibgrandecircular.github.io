import subprocess,time,os,re
from playwright.sync_api import sync_playwright
def su(q): return subprocess.run(['psql','-h','localhost','-p','5433','-U','postgres','-qtA','kids','-c',q],capture_output=True,text=True).stdout.strip()
subprocess.run(['bash','./zera.sh']);os.makedirs('./tela',exist_ok=True)
u=su("insert into auth.users(email) values('adm@x.com') returning id");su(f"insert into public.equipe(nome,papel,situacao,user_id) values('Gustavo Exemplo','admin','aprovado','{u}')")
s=subprocess.Popen(['node','srv.js'],cwd='.');time.sleep(1)
try:
  with sync_playwright() as p:
    b=p.chromium.launch();c=b.new_context(viewport=dict(width=390,height=844),locale='pt-BR',timezone_id='America/Manaus');g=c.new_page();er=[]
    g.on('pageerror',lambda e:er.append(str(e)));g.on('dialog',lambda d:d.accept(getattr(g,'resp',None) or ''))
    g.route('**/fonts.g*',lambda r:r.abort())
    foto=lambda n:g.screenshot(path=f'./tela/{n}.png',full_page=True)
    g.goto('http://localhost:8080/');foto('01-entrar')
    g.fill('[name=email]','adm@x.com');g.fill('[name=senha]','errada12');g.click('.b');g.wait_for_selector('#aviso.e');assert 'não conferem' in g.inner_text('#aviso')
    g.fill('[name=senha]','teste1234');g.click('.b');g.wait_for_selector('#nova');
    # equipe
    g.click('[data-r=equipe]');g.click('#novo');g.wait_for_selector('[name=papel]')
    g.fill('[name=nome]','Rebeca Exemplo');g.fill('[name=zap]','92900000009');g.select_option('[name=sala]','vermelha');g.check('[name=manha]');g.fill('[name=nasc]','1998-01-14');g.click('form .b');g.click('#ap');g.wait_for_selector('#conv')
    g.click('#conv');g.wait_for_selector('a.b');link=g.inner_text('.cx p');foto('02-pessoa');assert 'wa.me/5592900000009' in g.get_attribute('a.b','href')
    # criança
    g.click('[data-r=criancas]');g.click('#nova');g.wait_for_selector('[name=nasc]');g.click('.fim .b');g.wait_for_function("document.querySelector('#erro').textContent")
    assert 'data de nascimento' in g.inner_text('#erro')
    g.fill('[name=nome]','Pedro Exemplo da Silva');g.fill('[name=nasc]','2017-02-10');assert 'Sala vermelha' in g.inner_text('#prev'),g.inner_text('#prev')
    g.click('[data-seg=turno] [data-v=manha]');g.fill('[data-f=mae] [name=fn]','Carla Exemplo');g.fill('[data-f=mae] [name=fw]','92900000000');g.fill('[data-f=pai] [name=fn]','João Exemplo');g.fill('[data-f=pai] [name=fw]','92900000001')
    g.click('#mais1');g.fill('#extra [name=fn]','Teresa Exemplo');g.fill('#extra [name=fd]','avó');g.fill('[name=saude]','Alergia a amendoim');g.select_option('[name=prof]',index=1)
    g.click('.fim .b');g.wait_for_function("/autoriza/.test(document.querySelector('#erro').textContent)")
    g.check('[name=t_dados]');g.check('[name=t_foto]');g.fill('[name=aceite]','Carla Exemplo');g.set_input_files('#foto','./kids/site/kids.png');g.wait_for_selector('#fotoV img');foto('03-cadastro');g.click('.fim .b');g.wait_for_selector('#hist')
    # irmã com a mesma mãe
    g.click('[data-r=criancas]');g.click('#nova');g.wait_for_selector('[name=nasc]');g.fill('[name=nome]','Alice Exemplo');g.fill('[name=nasc]','2021-05-04');g.click('[data-seg=turno] [data-v=tarde]');g.fill('[data-f=mae] [name=fw]','92900000000');g.locator('[data-f=mae] [name=fw]').blur();g.click('[data-u]');assert g.input_value('[data-f=mae] [name=fn]')=='Carla Exemplo'
    g.check('[name=t_dados]');g.fill('[name=aceite]','Carla Exemplo');g.click('.fim .b');g.wait_for_selector('#hist');assert 'Pedro' in g.inner_text('[data-f=mae] [data-dica]');assert su("select count(*) from public.responsaveis")=='3'
    # corrigir
    g.fill('[name=nome]','Alice Corrigida');g.click('.fim .b');g.wait_for_function("document.querySelector('h1').textContent==='Alice Corrigida'");g.click('#hist');g.wait_for_selector('.h');assert 'Antes: Alice Exemplo' in g.inner_text('main');foto('04-historico')
    # filtros
    g.click('[data-r=criancas]');g.wait_for_selector('[data-c]');n=lambda:g.inner_text('#n');assert n()=='2 crianças'
    g.click('[data-seg=salas] [data-v=vermelha]');assert n()=='1 criança';g.click('#limpa');g.wait_for_selector('#mais');g.click('#mais');g.select_option('#idade','5');assert n()=='1 criança',n();g.select_option('#idade','');g.select_option('#mes','2');assert n()=='1 criança';g.select_option('#mes','');g.click('[data-seg=turno] [data-v=tarde]');assert n()=='1 criança';g.click('[data-seg=turno] [data-v=""]');g.select_option('#sit','saude');assert n()=='1 criança';g.select_option('#sit','incompleta');assert n()=='1 criança' and 'Sem professor' in g.inner_text('#lista');g.select_option('#sit','');g.fill('#q','jose');assert n()=='0 crianças';g.fill('#q','ALICE');assert n()=='1 criança';g.fill('#q','');foto('05-criancas')
    # exceção
    g.click('[data-c]:has-text("Pedro")');g.wait_for_selector('#exB',state='attached');g.click('.exc summary');g.select_option('#exS','laranja');g.fill('#exM','Irmão na mesma sala');g.click('#exB');g.wait_for_function("/por exceção/.test(document.querySelector('main').textContent)")
    # entregar
    g.click('[data-r=equipe]');g.click('[data-e]:has-text("Rebeca")');g.click('#ent');g.wait_for_selector('[data-k]');g.click('[data-seg=t] [data-v="1"]');g.locator('[data-k]').last.wait_for();g.check('.li:has-text("Alice") input');g.wait_for_function("document.querySelector('header small').textContent.startsWith('2')");foto('06-entregar')
    g.click('[data-r=inicio]');g.click('#anv');g.wait_for_selector('#m');g.select_option('#m','2');g.wait_for_selector('.li');assert 'Pedro' in g.inner_text('main');g.select_option('#m','1');assert 'Rebeca' in g.inner_text('#lista');foto('07b-aniv');g.click('[data-seg=quem] [data-v=crianca]');assert 'Rebeca' not in g.inner_text('#lista');g.click('[data-seg=quem] [data-v=equipe]');assert 'Rebeca' in g.inner_text('#lista');g.click('[data-seg=quem] [data-v=""]')
    g.click('[data-r=inicio]');g.wait_for_selector('.sl');foto('07-inicio');g.click('#salas');g.fill('#dt','2016-04-15');foto('08-salas')
    for q in g.evaluate("[...document.querySelectorAll('*')].filter(e=>e.scrollWidth>e.clientWidth+1&&getComputedStyle(e).overflowX!=='hidden').map(e=>e.tagName+'.'+e.className)"): print('vaza',q)
    # professora entra pelo convite
    k=b.new_context(viewport=dict(width=390,height=844),locale='pt-BR').new_page();k.on('pageerror',lambda e:er.append(str(e)));k.route('**/fonts.g*',lambda r:r.abort());k.goto(link);k.fill('[name=email]','rebeca@x.com');k.fill('[name=senha]','teste1234');k.click('.b');k.wait_for_selector('[data-c]')
    t=k.inner_text('#app');assert 'Pedro' in t and 'Alice' in t and 'Equipe' not in t;k.click('[data-c]:has-text("Pedro")');k.wait_for_selector('.fam');t=k.inner_text('main');assert 'amendoim' in t and 'Carla Exemplo' in t and '90000-0000' in t and 'Alice' not in t,t;k.screenshot(path='./tela/09-professora.png',full_page=True)
    k.goto('about:blank');k.goto(link);k.wait_for_selector('#aviso.e')
    # esqueci minha senha
    k.wait_for_selector('#esq');k.fill('[name=email]','rebeca@x.com');k.click('#esq');k.screenshot(path='./tela/10-esqueci.png');k.click('form .b');k.wait_for_selector('h1:has-text("Confira")');k.screenshot(path='./tela/11-confira.png')
    q=k.request.get('http://localhost:8080/ult').json();k.goto('about:blank');k.goto('http://localhost:8080/#convite='+q);k.wait_for_selector('[name=senha]');assert k.input_value('[name=email]')=='rebeca@x.com';k.fill('[name=senha]','teste1234');k.click('.b');k.wait_for_selector('[data-c]')
    # arquivar e apagar
    g.click('[data-r=criancas]');g.click('[data-c]:has-text("Alice")');g.click('#arq');g.select_option('dialog [name=m]','outro');g.click('dialog form .b');g.wait_for_selector('#apaga');g.resp='Alice Corrigida';g.click('#apaga');g.wait_for_selector('#q');g.wait_for_function("document.querySelector('#n').textContent==='1 criança'")
    g.click('[data-r=inicio]');g.click('#sair');g.wait_for_selector('[name=email]')
    print('ponta a ponta certo; erros:',er)
finally: s.kill()
