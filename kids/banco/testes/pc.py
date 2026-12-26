import subprocess,time,sys
from playwright.sync_api import sync_playwright
Q=['psql','-h','localhost','-p','5433','-U','postgres','-qtA','kids']
subprocess.run(['sh','./zera.sh'],capture_output=True);subprocess.run(Q+['-f','./kids/teste/exemplo.sql'])
su=lambda q:subprocess.run(Q+['-c',q],capture_output=True,text=True).stdout.strip()
u=su("insert into auth.users(email) values('adm@x.com') returning id");su(f"insert into public.equipe(nome,papel,situacao,user_id) values('Gustavo Castro','admin','aprovado','{u}'),('Heitor Exemplo','professor','pendente',null)")
v=su("insert into auth.users(email) values('davi@x.com') returning id");su(f"update public.equipe set user_id='{v}' where nome='Davi Exemplo'")
s=subprocess.Popen(['node','srv.js'],cwd='.');time.sleep(1);er=[]
try:
  with sync_playwright() as p:
    b=p.chromium.launch()
    for W,H in [(1440,900),(1100,760)]:
      g=b.new_context(viewport=dict(width=W,height=H),locale='pt-BR',timezone_id='America/Manaus').new_page();g.on('pageerror',lambda e:er.append(str(e)));g.route('**/fonts.g*',lambda r:r.abort())
      f=lambda n:(g.wait_for_timeout(250),g.screenshot(path=f'./tela/pc{W}-{n}.png'),[print(W,n,'vaza',q) for q in g.evaluate("[...document.querySelectorAll('*')].filter(e=>e.scrollWidth>e.clientWidth+1&&!['hidden','auto'].includes(getComputedStyle(e).overflowX)&&getComputedStyle(e).display!=='inline').map(e=>e.tagName+'.'+e.className+' '+e.textContent.slice(0,30))")])
      g.goto('http://localhost:8080/');f('0entrar');g.fill('[name=email]','adm@x.com');g.fill('[name=senha]','teste1234');g.click('.b');g.wait_for_selector('#nova');f('1inicio')
      g.click('[data-r=criancas]');g.wait_for_selector('#q');f('2criancas');g.click('[data-c]:has-text("Pedro")');g.wait_for_selector('#hist');f('3ficha');g.click('#hist');g.wait_for_selector('.h');f('4hist')
      g.click('[data-r=equipe]');g.wait_for_selector('#novo');f('5equipe');g.click('[data-e]:has-text("Davi")');g.wait_for_selector('#ent');f('6pessoa');g.click('#ent');g.wait_for_selector('[data-k]');f('7entregar')
      g.click('[data-r=aniv]');g.wait_for_selector('#m');f('8aniv');g.click('[data-r=inicio]');g.wait_for_selector('#salas');g.click('#salas');f('9salas');g.click('#sairPc');g.wait_for_selector('[name=email]')
      g.fill('[name=email]','davi@x.com');g.fill('[name=senha]','teste1234');g.click('form .b');g.wait_for_selector('[data-c]');f('prof');g.click('[data-c]');g.wait_for_selector('.fam');f('profficha')
  print('erros',er)
finally: s.kill()
