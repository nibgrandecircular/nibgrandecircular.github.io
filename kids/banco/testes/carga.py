# um ano inteiro com 450 crianças e 60 da equipe, para medir tamanho e velocidade
import base64,os,time,subprocess
src=open('./teste_tops.py').read();exec(src[:src.index("x=K();print")])
def psql(q,inp=None): 
    r=subprocess.run(['psql','-h','localhost','-p','5433','-U','postgres','-v','ON_ERROR_STOP=1','-At','-q','kids']+(['-c',q] if q else []),input=inp,capture_output=True,text=True,env=dict(os.environ,PGOPTIONS='-c client_min_messages=error'));assert r.returncode==0,r.stderr[:900];return r.stdout.strip()
R('2027-11-21 21:00')
psql("""truncate public.criancas,public.responsaveis,public.chamadas,public.top_periodos cascade; delete from public.equipe where user_id is null or user_id not in (select user_id from public.equipe where user_id is not null);
insert into public.top_periodos values(2027,1,'2027-02-14','2027-05-22'),(2027,2,'2027-05-23','2027-08-28'),(2027,3,'2027-08-29','2027-11-21');update app.ajustes set inicio_chamadas='2027-02-14';
insert into public.equipe(nome,papel,sala_id,manha,tarde,situacao) select 'Professor '||g,'professor',(array['baby','verde','azul','amarela','vermelha','laranja'])[1+g%6],g%2=0,g%2=1,'aprovado' from generate_series(1,100) g;
insert into public.criancas(nome,nascimento,turno,professor_id,professor_desde) select 'Criança '||g,date '2027-03-31'-(400+(g*37)%3900),case when p.manha then 'manha' else 'tarde' end,p.id,'2027-02-14' from generate_series(1,450) g join lateral (select q.id,q.manha from public.equipe q where q.nome='Professor '||(1+g%100)) p on true;
update public.equipe q set sala_id='amarela',manha=true where q.papel='professor' and q.user_id is not null;
insert into public.responsaveis(nome,whatsapp) select 'Responsável '||g,'929'||lpad(g::text,8,'0') from generate_series(1,900) g;
insert into public.vinculos(crianca_id,responsavel_id,parentesco) select c.id,r.id,case when r.k<450 then 'mae' else 'pai' end from (select id,row_number() over(order by nome)-1 k from public.criancas) c join (select id,row_number() over(order by nome)-1 k from public.responsaveis) r on r.k%450=c.k;
insert into public.termos(crianca_id,tipo,aceito,versao,responsavel_nome) select c.id,t,true,'v1','Resp' from public.criancas c,unnest(array['dados','imagem','foto']) t;
create temp table d as select g::date dia from generate_series(date '2027-02-14',date '2027-11-21',interval '7 days') g;
insert into public.chamadas(dia,turno,professor_id,fechada_em) select distinct d.dia,c.turno,c.professor_id,now() from d,public.criancas c;
insert into public.presencas(crianca_id,dia,turno,professor_id,situacao) select c.id,d.dia,c.turno,c.professor_id,case when random()<.8 then 'presente' else 'faltou' end from d,public.criancas c;
insert into public.registros(crianca_id,dia,meditacao,versiculos) select c.id,d.dia,(random()*3)::int,1 from d,public.criancas c;
insert into public.cultos(crianca_id,dia) select c.id,d.dia from d,public.criancas c where random()<.7;
insert into public.correcoes(crianca_id,dia,marcas) select c.id,d.dia,(select jsonb_agg('c'::text) from generate_series(1,18)) from d,public.criancas c;
insert into public.chegadas(crianca_id,dia,turno,hora) select c.id,d.dia,c.turno,'08:00' from d,public.criancas c where random()<.8;
insert into public.presencas_equipe(equipe_id,dia,turno,situacao) select q.id,d.dia,case when q.manha then 'manha' else 'tarde' end,'presente' from d,public.equipe q;
insert into public.registros_equipe(equipe_id,dia,meditacao,versiculo,culto) select q.id,d.dia,true,true,true from d,public.equipe q;
insert into public.historico(alvo,tipo,acao,campo,antes,depois) select c.id,'crianca','mudou','Presença','Faltou','Presente' from public.criancas c,generate_series(1,170) g;""")
b=lambda n:base64.b64encode(os.urandom(n*3//4)).decode()
ids=psql("select id from public.criancas").split();eq=psql("select id from public.equipe").split();sem=psql("select pg_database_size('kids')/1048576")
for i in range(0,len(ids),30):
    psql(None,"copy public.fotos_grandes(dono,imagem,lado) from stdin;\n"+''.join(f"{x}\tdata:image/jpeg;base64,{b(450000)}\t1400\n" for x in ids[i:i+30])+"\\.\n")
psql(None,"copy public.fotos(dono,tipo,imagem) from stdin;\n"+''.join(f"{x}\tcrianca\tdata:image/jpeg;base64,{b(60000)}\n" for x in ids)+''.join(f"{x}\tequipe\tdata:image/jpeg;base64,{b(60000)}\n" for x in eq)+"\\.\n")
psql("vacuum analyze")
print('sem fotos',sem,'MB; com todas as fotos',psql("select pg_database_size('kids')/1048576"),'MB; histórico',psql("select pg_size_pretty(pg_total_relation_size('public.historico'))"))
prof=psql(f"update public.criancas set professor_id=(select id from public.equipe where user_id='{U['prof']}'),turno='manha' where nome in (select nome from public.criancas order by nome limit 9) returning 1")
for u,q in (('adm','k_avisos()'),('prof','k_avisos()'),('adm','k_criancas()'),('prof','k_criancas()'),('adm','k_equipe()'),('adm','k_faltas()'),('sec',"k_tops(2027,3)"),('sec',"k_tops(2027,1)"),('sec','k_mes(2027,10)'),('adm',"k_prof_resumo('2027-02-14','2027-11-21')"),('adm','k_fora()'),('adm','k_agenda(2027)'),('adm','k_crachas(null)'),('sec',"k_correcao('2027-11-14','amarela')"),('adm','k_exportar()')):
    ts=[]
    for _ in range(3): a=time.time();r,e=J(q,u);ts.append(time.time()-a)
    print(f"{q:48}{u:5}{min(ts)*1000:8.0f} ms {len(json.dumps(r))//1024 if r is not None else 0:7} KB {e[:90]}")
t=time.time();tx=su('select public.srv_copia()');print('cópia',len(tx)//1048576,'MB em',round(time.time()-t,2),'s');open('/tmp/copia_ano.json','w').write(tx);j=json.loads(tx);print('fotos' in j,len(j['logins']),len(j['criancas']))
print('exportar com fotos',len(json.loads(su('select app.exportar()'))['fotos']))
