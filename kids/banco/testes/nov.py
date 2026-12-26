s=open('./topsui.py').read();i=s.index("    k=ent(390,844,'elisa");j=s.index("'''+s[j:]")
s=s[:i]+'''    prox=su("select app.hoje()+(7-extract(dow from app.hoje())::int)%7");su(f"create table app.rel(t timestamp);insert into app.rel values('{prox} 09:40')")
    for fn in json.loads(su("select json_agg(pg_get_functiondef(p.oid)) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname in('app','public') and p.prokind='f' and pg_get_functiondef(p.oid) ~* 'america/manaus'")): su(re.sub(r"now\\\\(\\\\) at time zone 'America/Manaus'","(select t from app.rel)",fn,flags=re.I))
    import datetime as D_;D=lambda n:str(D_.date.fromisoformat(prox)+D_.timedelta(n))
    a=ent(1440,900,'adm@x.com')
    a.click('[data-r=agenda]');a.wait_for_selector('.anual');a.click('#nv');a.fill('dialog [name=titulo]','Reunião geral');a.select_option('dialog [name=tipo]','reuniao');a.fill('dialog [name=ini]','2027-02-06');a.fill('dialog [name=h_ini]','19:30');a.select_option('dialog [name=repete]','mes');a.fill('dialog [name=ate]','2027-11-30');f(a,'ev-form');a.click('dialog .b');a.wait_for_selector('text=Compromisso salvo');a.wait_for_selector('.gd .tem');assert a.locator('.gd .tem').count()==10,a.locator('.gd .tem').count();f(a,'cal-ano');a.click('.gd .tem >> nth=0');a.click('dialog [data-e]');a.wait_for_selector('dialog #ap');f(a,'ev');a.click('#ap');a.click('dialog [data-s="0"]');a.wait_for_selector('text=1 compromisso apagado');a.click('[data-v=lista]');f(a,'cal-lista')
    a.click('[data-r=tops]');a.wait_for_selector('text=Folha do mês');a.click('text=Folha do mês');a.wait_for_selector('#tb tr');f(a,'folha')
    a.click('[data-r=criancas]');a.wait_for_selector('[data-c]');a.evaluate('ROTA.crachas?ROTA.crachas():abre(crachas)');a.wait_for_selector('#tds');a.click('[data-seg=ver] [data-v=""]');n=a.locator('#lista input[type=checkbox]').count();a.check('#lista input[type=checkbox] >> nth=0');a.check('#lista input[type=checkbox] >> nth=2');assert '2 marcados' in a.inner_text('#bx');f(a,'crachas')
    with a.expect_download(timeout=60000) as d: a.click('#bx')
    print('crachás',n,d.value.suggested_filename);a.wait_for_timeout(500)
    a.click('[data-r=equipe]');a.wait_for_selector('[data-e]');a.fill('#eq','elisa');a.click('[data-e]');a.wait_for_selector('text=Ver as crianças');f(a,'prof-ficha');a.click('text=Ver as crianças');a.wait_for_selector('[data-c]');print('da Elisa',a.inner_text('#n'));f(a,'da-elisa')
    # Super Desafio
    a.click('[data-r=desafio]');a.wait_for_selector('#nv');f(a,'d-vazio');a.click('#nv');a.wait_for_selector('[name=ini]');a.set_viewport_size(dict(width=1440,height=2200));f(a,'d-regras');a.set_viewport_size(dict(width=1440,height=900));a.click('main form>.b');a.wait_for_selector('text=precisa ser num domingo');a.fill('[name=ini]',D(-14));a.fill('[name=res]',D(21));a.click('main form>.b');a.wait_for_selector('#lig');k=ent(390,844,'elisa@x.com');k.wait_for_selector('main');assert not k.query_selector('#dsf');a.once('dialog',lambda d:d.accept());a.click('#lig');a.wait_for_selector('text=Habilitado');f(a,'d-sem')
    a.click('[data-l] [data-i=med] >> nth=0');a.wait_for_selector('[data-i=med].sim');a.select_option('[data-n=vers] >> nth=0','3');a.wait_for_timeout(300);a.click('[data-v=res]');a.wait_for_selector('#csv');f(a,'d-res');print(a.inner_text('#lista tbody tr >> nth=0').replace(chr(10),' ')[:200])
    with a.expect_download() as d: a.click('#csv')
    k.reload();k.wait_for_selector('#dsf');f(k,'ini-prof');k.click('#dsf');k.wait_for_selector('[data-l]');assert not k.query_selector('[data-v=res]');k.click('[data-i=leitura] >> nth=0');k.wait_for_selector('[data-i=leitura].sim');f(k,'d-prof')
    # escalas
    su("update public.equipe set manha=true where nome='Elisa Exemplo'")
    a.click('[data-r=escalas]');a.wait_for_selector('#qp');a.click('#ger');a.wait_for_selector('text=Escolha antes quem participa');a.click('#qp');a.wait_for_selector('[data-g]');q=a.locator('[data-g]').count()
    for x in range(q): a.check(f'[data-g] >> nth={x} >> [data-t=limpeza]')
    for x in range(3): a.check(f'[data-g] >> nth={x} >> [data-t=criancas]')
    a.wait_for_timeout(400);f(a,'e-quem');a.click('#volta');a.wait_for_selector('#ger');a.click('#ger');a.wait_for_selector('dialog [name=f]');f(a,'e-gerar');a.fill('dialog [name=i]',prox);a.fill('dialog [name=f]',D(28));a.click('dialog .b');a.wait_for_selector('#lista [data-s]');a.wait_for_timeout(300);f(a,'e-mes');print('escalas',su("select count(*)||' '||count(equipe_id) from public.escalas"))
    el=su("select id from public.equipe where nome='Elisa Exemplo'");su(f"update public.escalas set equipe_id=null where equipe_id='{el}' and dia='{prox}';update public.escalas set equipe_id='{el}' where tipo='limpeza' and dia='{prox}' and turno='manha' and vaga='verde'")
    a.click('#lista [data-s] >> nth=0');a.wait_for_selector('dialog #tr');f(a,'e-uma');a.click('#tr');a.wait_for_selector('#pq');f(a,'e-troca');a.click('dialog [data-x]')
    a.evaluate('abre(qrLimpeza)');a.wait_for_selector('#a4:not([disabled])',timeout=60000);a.locator('.cartazes canvas').first.screenshot(path='tela/limpeza.png');f(a,'e-qr');cod=su("select codigo from app.qr_limpeza where sala_id='verde'")
    k.goto('http://localhost:8080/');k.wait_for_selector('[data-ve]');f(k,'ini-esc');k.click('[data-ve]');k.wait_for_selector('#mi');f(k,'e-prof');assert not k.query_selector('#ger');k.goto('http://localhost:8080/#limpeza='+cod);k.wait_for_selector('main form');k.check('[name=i] >> nth=0');k.check('[name=i] >> nth=1');f(k,'limpou');k.click('main form .b');k.wait_for_selector('text=Limpeza confirmada');assert su('select count(*) from public.escalas where pelo_qr')=='1'
    a.evaluate('ROTA.escalas()');a.wait_for_selector('text=Cumprida pelo QR');f(a,'e-feito');k.evaluate("abre(meuCad)");k.wait_for_selector('[name=redes]');k.fill('[name=email]','prof@gmail.com');k.fill('[name=redes]','@prof');k.check('[name=sema]');f(k,'meus');k.click('main form .b');k.wait_for_selector('text=Dados salvos');assert su("select email from public.equipe where nome='Elisa Exemplo'")=='prof@gmail.com'
    a.evaluate('abre(reconhecer)');a.wait_for_selector('#tb tr');f(a,'rec')
    g=ent(390,844,'adm@x.com')
    for r_ in('agenda','desafio','escalas'): g.evaluate(f'ROTA.{r_}()');g.wait_for_timeout(700);f(g,'c-'+r_);assert g.evaluate('document.documentElement.scrollWidth')<=391,r_
    g.evaluate('abre(quemEscala)');g.wait_for_selector('[data-g]');f(g,'c-quem')
'''+s[j:]
exec(s.replace("print('tops","print('novidades"))
