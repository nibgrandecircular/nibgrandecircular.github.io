import re,json
s=open('./pres.py').read()
i=s.index("    for W,H in((1440,900),(1100,760)");j=s.index("  print('presença ponta")
novo='''    prox=su("select app.hoje()+(7-extract(dow from app.hoje())::int)%7")
    su(f"create table app.rel(t timestamp);insert into app.rel values('{prox} 08:05')")
    for fn in json.loads(su("select json_agg(pg_get_functiondef(p.oid)) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname in('app','public') and p.prokind='f' and pg_get_functiondef(p.oid) ~* 'america/manaus'")): su(re.sub(r"now\\(\\) at time zone 'America/Manaus'","(select t from app.rel)",fn,flags=re.I))
    assert su('select app.hoje()')==prox
    def nova(W=390,H=844,url=''):
        g=b.new_context(viewport=dict(width=W,height=H),locale='pt-BR',timezone_id='America/Manaus').new_page();g.on('pageerror',lambda e:er.append(str(e)));g.on('dialog',lambda d:d.accept(getattr(g,'resp','') or ''));g.route('**/fonts.g*',lambda r:r.abort());g.goto('http://localhost:8080/'+url);return g
    a=ent(1440,900,'adm@x.com');a.click('[data-r=familias]');a.wait_for_selector('#ab');f(a,'fam-fechado');cod=su('select codigo from app.cadastro')
    k=nova(url='#cadastro='+cod);k.wait_for_selector('text=O cadastro está fechado');a.click('#ab');a.wait_for_selector('#cop')
    def conta(n,z,m):
        k=nova(url='#cadastro='+cod);k.wait_for_selector('#ja');k.fill('[name=nome]',n);k.fill('[name=zap]',z);k.fill('[name=email]',m);k.fill('[name=senha]','teste1234')
        if m[0]=='m': f(k,'fam-porta')
        k.click('form .b');k.wait_for_selector('#nova');return k
    def filho(k,n,d,t='manha',par='mae',desc=''):
        k.click('#nova');k.wait_for_selector('[name=aceite]');k.fill('[name=nome]',n);k.fill('[name=nasc]',d);k.click(f'[data-seg=turno] [data-v={t}]');k.click(f'[data-seg=par] [data-v="{par}"]')
        if desc:k.fill('[name=desc]',desc)
    m=conta('Marta Exemplo','92000000100','marta@x.com');f(m,'fam-vazio');filho(m,'Pedro Exemplo','2018-08-22');m.click('form .b >> nth=-1');m.wait_for_selector('#erro:has-text("autorizar")');m.check('[name=aceite]');m.check('[name=imagem]');m.click('#m1');m.fill('[name=xn]','Vó Lourdes');m.fill('[name=xd]','avó');m.click('.termo summary');f(m,'fam-pedido');m.click('form .b >> nth=-1');m.wait_for_selector('[data-p]')
    filho(m,'Júlia Exemplo','2022-03-05');m.check('[name=aceite]');m.click('form .b >> nth=-1');m.wait_for_selector('[data-p]:has-text("Júlia")');f(m,'fam-pendente')
    z=conta('Zeca Estranho','92 97777-1234','zeca@x.com');filho(z,'Pedro Exemplo','2018-08-22',par='x',desc='tio');z.check('[name=aceite]');z.click('form .b >> nth=-1');z.wait_for_selector('[data-p]')
    for W,H in((1440,900),(390,844)):
        g=ent(W,H,'adm@x.com');g.wait_for_selector('#avF');f(g,'fam-ini');g.click('#avF');g.wait_for_selector('[data-p]');g.set_viewport_size(dict(width=W,height=1900 if W>500 else 844));g.screenshot(path=f'tela/z{W}-fam-conf.png',full_page=True);[print(W,'conf vaza',q) for q in g.evaluate(VZ)[:5]]
    def card(q,n): return g2.locator('[data-p]').filter(has_text=q).filter(has_text=n).first
    g2=a;a.click('[data-r=inicio]');a.click('[data-r=familias]');a.wait_for_selector('[data-p]');c=card('Marta Exemplo','avó');assert 'é o mesmo desta ficha' in c.inner_text(),c.inner_text()
    c.locator('[data-lig]').first.click();a.wait_for_selector('text=Acesso liberado');a.locator('[data-p]:has(h2:has-text("Júlia")) [data-nova]').click();a.wait_for_selector('text=Criança cadastrada')
    z1=a.locator('[data-p]:has-text("Zeca")');assert 'não está nesta ficha' in z1.inner_text();a.resp='Mande o nome da mãe';z1.locator('[data-aj]').click();a.wait_for_selector('text=Esperando a família corrigir');z.reload();z.wait_for_selector('text=Mande o nome da mãe');f(z,'fam-ajuste');a.resp='';a.locator('[data-p]:has-text("Zeca") [data-rec]').click();a.wait_for_selector('text=Nenhum cadastro para conferir')
    z.reload();z.wait_for_selector('text=Não aprovado')
    m.reload();m.wait_for_selector('.filho');f(m,'fam-casa');t=m.inner_text('main');assert 'Davi' in t and '920000002' not in t
    m.click('.filho:has-text("Pedro") [data-falta]');m.wait_for_selector('.mots');m.click('.mots [data-v=doenca]');f(m,'fam-falta');m.click('form .b');m.wait_for_selector('text=Você avisou que não vem: doença')
    m.click('.filho:has-text("Pedro") [data-dias]');m.wait_for_selector('.dm');m.click('.dm:has-text("Faltou") >> nth=0')if m.query_selector('.dm:has-text("Faltou")') else 0;f(m,'fam-dias');m.click('#volta');m.wait_for_selector('.filho');m.click('.filho:has-text("Pedro") [data-ficha]');m.wait_for_selector('[name=saude]');m.fill('[name=saude]','Rinite');f(m,'fam-saude');m.click('form .b');m.wait_for_selector('.filho')
    # QR
    a.click('[data-r=presenca]');a.wait_for_selector('#vqr');a.click('#vqr');a.wait_for_selector('#a4:not([disabled])',timeout=90000);a.set_viewport_size(dict(width=1440,height=1500));f(a,'folhas-salas')
    with a.expect_download() as d: a.click('#a4')
    d.value.save_as('./tela/salas.pdf');print(d.value.suggested_filename)
    qr=su(f"select codigo from app.qr_sala where dia='{prox}' and sala_id='amarela'")
    m.evaluate(f"location.hash='#sala={qr}'");m.wait_for_selector('.quem');f(m,'fam-quem');m.click('.quem:has-text("Júlia")')if m.get_attribute('.quem:has-text("Júlia")','aria-pressed')=='false' else 0;m.click('.quem:has-text("Pedro")')if m.get_attribute('.quem:has-text("Pedro")','aria-pressed')=='false' else 0;m.click('#reg');m.wait_for_selector('text=Chegada registrada');f(m,'fam-ok');m.click('.ln2:has-text("Júlia") [data-des]');m.wait_for_function("document.querySelectorAll('.ln2').length===1");m.click('#k');m.wait_for_selector('.filho:has-text("Chegada registrada")')
    n=nova(url='#sala='+qr);n.wait_for_selector('text=cadastro de família');n.fill('[name=email]','marta@x.com');n.fill('[name=senha]','teste1234');n.click('form .b');n.wait_for_selector('.quem[disabled]')
    su(f"update public.equipe set user_id=null where nome='Carla Exemplo'");v=su("insert into auth.users(email) values('davi@x.com') returning id");su(f"update public.equipe set user_id='{v}' where nome='Davi Exemplo'")
    for W,H in((390,844),(1440,900)):
        g=ent(W,H,'davi@x.com');g.click('[data-r=presenca]');g.click('[data-i]');g.wait_for_selector('[data-l]')
        if W==390:
            f(g,'prof-cheg');g.click('#conf');g.wait_for_selector('.at:has-text("Atrasou 5 min")');g.click('[data-l]:has-text("Sofia") [data-s=faltou]');g.wait_for_selector('[data-m]');g.click('#fecha');g.wait_for_selector('#reabre')
        f(g,'prof-ok')
    # professor que é pai
    g.click('[data-r=inicio]');g.click('#meus');g.wait_for_selector('[name=zap]');g.fill('[name=zap]','92 95555-0000');g.click('form .b');g.wait_for_selector('#nova');f(g,'prof-pai');g.click('#nova');g.wait_for_selector('[name=aceite]');f(g,'prof-ped')
    # ela veio
    su(f"insert into auth.users(email) values('ester@x.com')");u2=su("select id from auth.users where email='ester@x.com'");su(f"insert into public.contas_familia values('{u2}','Ester Exemplo','92000000106');update public.responsaveis set user_id='{u2}' where nome='Ester Exemplo'")
    q=nova();q.fill('[name=email]','ester@x.com');q.fill('[name=senha]','teste1234');q.click('form .b');q.wait_for_selector('.filho');q.click('.filho:has-text("Sofia") [data-dias]');q.wait_for_selector('.dm [data-v]');q.click('.dm [data-v] >> nth=0');q.wait_for_selector('[data-t]');f(q,'fam-veio')
    a.set_viewport_size(dict(width=1440,height=900));a.click('[data-r=inicio]');a.click('[data-r=presenca]');a.wait_for_selector('[data-dv]');f(a,'geral-div');g=ent(390,844,'adm@x.com');g.click('[data-r=presenca]');g.wait_for_selector('[data-dv]');f(g,'geral-div');a.click('[data-dv]');a.wait_for_selector('text=A família diz que ela veio')
    a.click('[data-r=criancas]');a.click('[data-c]:has-text("Pedro")');a.wait_for_selector('.ace');a.set_viewport_size(dict(width=1440,height=1500));f(a,'ficha-ace');a.click('[data-senha]');a.wait_for_selector('dialog a');a.click('dialog [data-x]');a.click('[data-corta]');a.wait_for_function("!document.querySelector('[data-corta]')");m.reload();m.wait_for_selector('#nova');assert not m.query_selector('.filho')
'''
s=s[:i]+novo+s[j:];s=s.replace("import subprocess,time","import subprocess,time,re,json");s=s.replace("print('presença ponta","print('famílias ponta")
exec(s)
