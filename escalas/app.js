'use strict';
/* Escalas NIBGC, Etapa 2. As permissões valem no banco; aqui só se decide o que mostrar. */
const $ = (s, r = document) => r.querySelector(s), $$ = (s, r = document) => [...r.querySelectorAll(s)];
const esc = v => String(v ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const guarda = { get(k) { try { return localStorage.getItem(k); } catch { return null; } }, set(k, v) { try { v == null ? localStorage.removeItem(k) : localStorage.setItem(k, v); } catch { } } };
const BASE = location.origin + location.pathname;

/* ---------- conversa com o banco ---------- */
let sessao = JSON.parse(guarda.get('esc_sessao') || 'null'), link = null, renovando = null;
const ERROS = {
  sem_permissao: 'Você não tem permissão para fazer isso.', mudou: 'Outra pessoa mudou esta escala agora há pouco. Abra de novo para ver a versão atual.',
  voce_mesmo: 'Você não pode remover a si mesmo.', ultimo_lider: 'O ministério precisa de pelo menos uma pessoa com login que gerencie permissões.',
  espere: 'Espere uns segundos antes de testar de novo.', falta_substituto: 'Escolha quem entrou no lugar.', vaga_aberta: 'Esta vaga está aberta.', muitos_itens: 'Itens demais de uma vez.', nao_encontrada: 'Esta escala não existe mais.', pessoa_invalida: 'Escolha outra pessoa.',
};
class Falha extends Error { constructor(m, cod) { super(m); this.cod = cod; } }
async function pede(url, op) {
  let r; try { r = await fetch(CFG.url + url, op); } catch { throw new Falha('Sem internet. Confira a conexão e tente de novo.', 'rede'); }
  const t = await r.text(); let j = null; try { j = t ? JSON.parse(t) : null; } catch { }
  return { ok: r.ok, status: r.status, j };
}
async function entrarCom(corpo, tipo) {
  const r = await pede('/auth/v1/token?grant_type=' + tipo, { method: 'POST', headers: { apikey: CFG.chave, 'Content-Type': 'application/json' }, body: JSON.stringify(corpo) });
  if (!r.ok) throw new Falha(r.status === 429 ? 'Muitas tentativas. Espere um minuto.' : 'E-mail ou senha não conferem.', r.status >= 500 ? 'rede' : 'login');
  sessao = { a: r.j.access_token, r: r.j.refresh_token, ate: Date.now() + (r.j.expires_in - 60) * 1000 }; guarda.set('esc_sessao', JSON.stringify(sessao));
}
let visao = false; // líder vendo o app como membro: usa o próprio link pessoal, sem o login
async function ficha() {
  if (!sessao || visao) return null;
  const s = JSON.parse(guarda.get('esc_sessao') || 'null'); if (s) sessao = s;
  if (Date.now() > sessao.ate) { renovando ||= entrarCom({ refresh_token: sessao.r }, 'refresh_token').finally(() => renovando = null);
    try { await renovando; } catch (e) { if (e.cod === 'rede') throw e; sair(true); throw new Falha('Entre de novo.', 'login'); } }
  return sessao.a;
}
async function rpc(fn, corpo = {}) {
  const f = await ficha(), h = { apikey: CFG.chave, 'Content-Type': 'application/json' }; if (f) h.Authorization = 'Bearer ' + f;
  const r = await pede('/rest/v1/rpc/' + fn, { method: 'POST', headers: h, body: JSON.stringify(corpo) });
  if (r.ok) return r.j;
  const m = r.j?.message || '';
  if (m === 'sem_acesso') throw new Falha('Acesso não encontrado.', 'sem_acesso');
  throw new Falha(ERROS[m] || (r.j?.code === '42501' ? ERROS.sem_permissao : r.j?.code === '23514' ? 'Algum campo está vazio ou fora do formato.' : 'Não deu certo. Tente de novo.'), m);
}

/* ---------- datas: sempre o relógio de Manaus (UTC-4, sem horário de verão) ---------- */
const SEM = ['domingo', 'segunda', 'terça', 'quarta', 'quinta', 'sexta', 'sábado'], SEMC = ['dom', 'seg', 'ter', 'qua', 'qui', 'sex', 'sáb'];
const MES = ['janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', 'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro'];
const u = d => new Date(d + 'T00:00:00Z'), iso = x => x.toISOString().slice(0, 10), soma = (d, n) => { const x = u(d); x.setUTCDate(x.getUTCDate() + n); return iso(x); };
const agora = () => iso(new Date(Date.now() - 4 * 36e5)), sem = d => u(d).getUTCDay(), dm = d => d.slice(8) + '/' + d.slice(5, 7);
const longo = d => { const s = SEM[sem(d)]; return s[0].toUpperCase() + s.slice(1) + ', ' + +d.slice(8) + ' de ' + MES[d.slice(5, 7) - 1]; };
const h = t => t ? t.replace(/^0/, '').replace(':00', 'h').replace(':', 'h') : '';
const quando = e => e.tipo === 'semanal' ? `Semana de ${dm(e.data)} a ${dm(e.data_fim || e.data)}` : `${longo(e.data)}, ${h(e.hora)}`;
const passou = e => (e.data_fim || e.data) < E.hoje;

/* ---------- estado ---------- */
let E = null, tela = { n: 'inicio' }, pilha = [], minId = guarda.get('esc_min') || null, folhaAberta = false, rasc = null;
const pes = id => E.pessoas.find(p => p.id === id), nome = id => pes(id)?.nome || 'Pessoa removida', fun = id => id ? E.funcoes.find(f => f.id === id)?.nome || '' : 'Sem função';
const reu = e => e.tipo === 'reuniao', papel = (e, i, real) => reu(e) ? 'Reunião' : fun(real && i.funcao_real || i.funcao);
const NT = { culto: 'escala', semanal: 'escala', reuniao: 'reunião' }, Nt = e => reu(e) ? 'Reunião' : 'Escala';
const ini = n => { const p = n.trim().split(/\s+/); return ((p[0]?.[0] || '') + (p.length > 1 ? p[p.length - 1][0] : '')).toUpperCase(); };
const foto = id => `<span class="foto" aria-hidden="true">${id ? esc(ini(nome(id))) : '?'}</span>`;
const serve = i => i.substituto || i.pessoa, minhas = e => e.itens.filter(i => serve(i) === E.eu.id), esca = id => E.escalas.find(e => e.id === id);
async function busca() { E = await rpc('estado', { t: link, m: minId }); E.equipes ||= []; for (const e of E.escalas) { e.vistos ||= {}; e.itens = e.itens.filter(i => i.funcao || i.pessoa); } }
/* Marca que a própria pessoa viu a escala na tela. Só conta com o app aberto e visível. */
async function viu(l) { const f = l.filter(e => e.status === 'publicada' && !passou(e) && minhas(e).length && !e.vistos[E.eu.id]); if (!f.length || document.hidden) return; for (const e of f) e.vistos[E.eu.id] = 'agora'; try { await rpc('marcar_visto', { t: link, ids: f.map(e => e.id) }); } catch { for (const e of f) delete e.vistos[E.eu.id]; } }
async function atualiza(silencio) {
  try { await busca(); if (!silencio || (!folhaAberta && !['nova', 'importar', 'equipe'].includes(tela.n) && !/INPUT|TEXTAREA|SELECT/.test(document.activeElement?.tagName))) desenha(true); }
  catch (e) { if (['sem_acesso', 'login'].includes(e.cod)) porta(e.cod); else if (!silencio) aviso(e.message); }
}
const semAcento = s => s.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/\s+/g, ' ').trim();

/* ---------- conflitos ---------- */
const PER = { dia: 'o dia inteiro', manha: 'de manhã', tarde: 'à tarde', noite: 'à noite' };
const periodoDe = t => t < '12:00' ? 'manha' : t < '18:00' ? 'tarde' : 'noite';
const bate = (i, d) => d >= i.inicio && d <= i.fim && (!i.toda_semana || sem(d) === sem(i.inicio));
function conflito(pid, e) {
  if (e.tipo === 'semanal') return '';
  const x = E.indisponibilidades.find(i => i.pessoa === pid && bate(i, e.data) && (i.periodo === 'dia' || i.periodo === periodoDe(e.hora || '00:00')));
  if (x) return 'Indisponível neste dia';
  const min = t => +t.slice(0, 2) * 60 + +t.slice(3, 5);
  const o = E.escalas.find(o => o.id !== e.id && o.tipo !== 'semanal' && o.data === e.data && e.hora && Math.abs(min(o.hora) - min(e.hora)) < 120 && o.itens.some(i => serve(i) === pid));
  return o ? `Já está em ${o.titulo}, ${h(o.hora)}` : '';
}
const servicos = (pid, d) => E.escalas.filter(e => !reu(e) && e.data.slice(0, 7) === d.slice(0, 7) && e.itens.some(i => serve(i) === pid)).length;

/* ---------- peças ---------- */
const IC = { sino: 'M6 16V11a6 6 0 0112 0v5l2 2H4zM10 21h4', casa: 'M4 11l8-7 8 7v9h-5v-6H9v6H4z', cal: 'M4 8a3 3 0 013-3h10a3 3 0 013 3v9a3 3 0 01-3 3H7a3 3 0 01-3-3zM4 10h16M8 3v4M16 3v4', nao: 'M12 3a9 9 0 100 18 9 9 0 000-18zM6 6l12 12', gente: 'M12.500 8a3.500 3.500 0 11-7 0 3.500 3.500 0 017 0zM3 20c0-3.500 2.500-6 6-6s6 2.500 6 6M16 5a3.500 3.500 0 010 6.500M18 14.500c2 .8 3 2.800 3 5.500', menu: 'M4 7h16M4 12h16M4 17h10', volta: 'M15 5l-7 7 7 7', mais: 'M12 5v14M5 12h14', x: 'M6 6l12 12M18 6L6 18', grade: 'M3 7a3 3 0 013-3h12a3 3 0 013 3v10a3 3 0 01-3 3H6a3 3 0 01-3-3zM3 10h18M9 4v16M15 4v16', dir: 'M9 5l7 7-7 7' };
const ic = (n, t = 24, c = 'currentColor') => `<svg aria-hidden="true" width="${t}" height="${t}" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="${IC[n]}"></path></svg>`;
const bt = (a, txt, cls = '', d = {}) => `<button class="${cls}" data-a="${a}"${Object.entries(d).map(([k, v]) => ` data-${k}="${esc(v)}"`).join('')}>${txt}</button>`;
const topoVolta = (t, extra = '', largo) => `<header class="topo${largo ? ' largo' : ''}">${bt('voltar', ic('volta', 22), 'icone" aria-label="Voltar')}<h1>${esc(t)}</h1>${extra}</header>`;
const topo = t => `<header class="topo">${bt('menu', ic('menu', 22), 'icone" aria-label="Abrir menu')}<div class="nome"><img src="simbolo.png" alt="">${esc(E.ministerio.nome)}</div>${bt('ir', ic('sino', 22) + (E.eu.nao_lidas ? `<span class="bola">${E.eu.nao_lidas > 9 ? '9+' : E.eu.nao_lidas}</span>` : ''), `icone sino" aria-label="Notificações${E.eu.nao_lidas ? ', ' + E.eu.nao_lidas + ' não lidas' : ''}`, { n: 'notif' })}${bt('ir', esc(ini(E.eu.nome)), 'icone eu" aria-label="Meus dados', { n: 'eu' })}</header>${t ? `<div class="topo" style="padding-top:8px"><h1>${esc(t)}</h1></div>` : ''}`;
function abas() {
  const l = [['inicio', 'casa', 'Início'], ['escalas', 'cal', 'Escalas'], ['indisp', 'nao', 'Indisponível']]; if (E.pode.escala || E.pode.membros) l.push(['ministerio', 'gente', 'Ministério']);
  const at = { escala: 'escalas', nova: 'escalas', panorama: 'escalas', pessoa: 'ministerio', importar: 'ministerio', equipe: 'ministerio', painel: 'inicio', ficha: 'inicio', notif: 'inicio' }[tela.n] || tela.n;
  return `<nav class="abas" aria-label="Menu principal"><div class="marca-lado"><img src="simbolo.png" alt="">Escalas NIBGC</div>${l.map(([n, i, t]) => `<button data-a="aba" data-n="${n}"${at === n ? ' aria-current="page"' : ''}>${ic(i)}${t}</button>`).join('')}</nav>`;
}
function cartaoEscala(e) {
  const m = minhas(e), vagas = e.itens.filter(i => !i.pessoa).length, fs = [...new Set(e.itens.map(serve).filter(Boolean))];
  const pend = E.pode.registrar && passou(e) && e.itens.some(i => i.pessoa && !i.situacao);
  const sel = e.status === 'rascunho' ? '<span class="selo at">Rascunho</span>' : vagas && !passou(e) ? `<span class="selo er">${vagas} ${vagas > 1 ? 'vagas abertas' : 'vaga aberta'}</span>` : pend ? '<span class="selo at">Falta registrar</span>' : '';
  return `<button class="cartao" data-a="ir" data-n="escala" data-id="${e.id}"><span class="entre" style="align-items:flex-start;justify-content:flex-start;gap:14px">${e.tipo !== 'semanal' ? `<b style="font-size:20px;min-width:58px;line-height:1.2">${h(e.hora)}</b>` : ''}<span><b style="font-size:17px">${esc(e.titulo)}</b><br><span class="fraco peq">${reu(e) ? m.length ? 'Reunião. Você participa' : 'Reunião. Você não foi chamado' : m.length ? 'Você: ' + esc([...new Set(m.map(i => papel(e, i, 1)))].join(', ')) : 'Você não está nesta escala'}</span></span></span><span class="entre" style="flex-wrap:wrap"><span class="fotos">${fs.slice(0, 5).map(foto).join('')}${fs.length > 5 ? `<span class="foto">+${fs.length - 5}</span>` : ''}</span>${sel}</span></button>`;
}
const porDia = l => { let d = '', r = ''; for (const e of l) { const t = e.tipo === 'semanal' ? quando(e) : longo(e.data); if (t !== d) { r += `<h2 style="font-size:16px;margin-top:${d ? 6 : 0}px">${t}</h2>`; d = t; } r += cartaoEscala(e); } return r; };

/* ---------- telas ---------- */
const T = {
  inicio() {
    const px = E.escalas.filter(e => !passou(e) && e.status === 'publicada' && minhas(e).length), p = px[0];
    const pend = E.pode.registrar ? E.escalas.filter(e => passou(e) && e.status === 'publicada' && e.data >= soma(E.hoje, -30) && e.itens.some(i => i.pessoa && !i.situacao)) : [];
    const mm = +E.hoje.slice(5, 7), an = E.pessoas.filter(x => x.ativo && x.mes === mm).sort((a, b) => a.dia - b.dia);
    setTimeout(() => viu(px.slice(0, 5)), 0);
    return topo() + `<main><h1>Olá, ${esc(E.eu.nome.split(' ')[0])}</h1>${cartaoAvisos()}
    ${p ? `<button class="cartao cor" data-a="ir" data-n="escala" data-id="${p.id}"><span class="sub">Sua próxima ${NT[p.tipo]}</span><b style="font-size:22px;line-height:1.2">${p.tipo === 'semanal' ? quando(p) : longo(p.data)}</b><span>${esc(p.titulo)}${p.hora ? ', ' + h(p.hora) : ''}${p.chegada ? `. Chegar às ${h(p.chegada)}` : ''}${reu(p) ? '' : `<br>Sua função: ${esc(minhas(p).map(i => papel(p, i, 1)).join(', '))}`}</span></button>` : `<div class="cartao"><b>Nenhuma escala sua por enquanto</b><span class="fraco">Quando você for escalado, aparece aqui.</span></div>`}
    ${px.length > 1 ? `<h2>Suas outras escalas</h2><div class="lista">${px.slice(1, 5).map(e => `<button class="linha" data-a="ir" data-n="escala" data-id="${e.id}"><span class="meio"><b>${esc(e.titulo)}</b><span class="fraco peq">${quando(e)}. ${esc(minhas(e).map(i => papel(e, i)).join(', '))}</span></span>${ic('dir', 18)}</button>`).join('')}</div>` : ''}
    ${pend.length ? `<h2>Para a coordenação</h2><div class="lista" style="background:var(--at-f);color:var(--at)">${pend.slice(-4).reverse().map(e => `<button class="linha" style="border-color:transparent" data-a="ir" data-n="escala" data-id="${e.id}"><span class="meio"><b>${reu(e) ? 'Fazer a chamada da reunião' : 'Registrar quem serviu'}</b><span class="peq">${esc(e.titulo)}, ${dm(e.data)}</span></span>${ic('dir', 18)}</button>`).join('')}</div>` : ''}
    ${vePainel() ? bt('ir', 'Painel da equipe: quem serve, falta e troca', 'bt dois', { n: 'painel' }) : ''}
    ${an.length ? `<h2>Aniversariantes de ${MES[mm - 1]}</h2><div style="display:flex;gap:16px;overflow:auto;padding-bottom:4px">${an.map(x => `<div style="text-align:center;min-width:64px" class="peq"><span class="foto" style="width:50px;height:50px;margin:0 auto 5px">${esc(ini(x.nome))}</span><b>${esc(x.nome.split(' ')[0])}</b><br><span class="fraco">dia ${x.dia}</span></div>`).join('')}</div>` : ''}</main>`;
  },
  escalas() {
    const ant = tela.aba === 'ant'; let l = E.escalas.filter(e => passou(e) === ant); if (tela.so) l = l.filter(e => minhas(e).length); if (tela.quem) l = l.filter(e => e.itens.some(i => i.pessoa === tela.quem || i.substituto === tela.quem)); if (tela.tp) l = l.filter(e => reu(e) === (tela.tp === 'reuniao')); if (ant) l.reverse();
    return topo() + `<main><div class="entre"><h1>Escalas</h1>${bt('ir', ic('grade', 20) + ' Panorama', 'icone" style="width:auto;padding:0 14px;display:flex;align-items:center;gap:8px;font-weight:600', { n: 'panorama' })}</div>
    <div class="seg"><button data-a="abaEsc" data-v="" aria-pressed="${!ant}">Próximas</button><button data-a="abaEsc" data-v="ant" aria-pressed="${ant}">Anteriores</button></div>
    <div class="seg">${[['', 'Tudo'], ['escala', 'Escalas'], ['reuniao', 'Reuniões']].map(([v, t]) => `<button data-a="tpEsc" data-v="${v}" aria-pressed="${(tela.tp || '') === v}">${t}</button>`).join('')}</div>
    <label class="marca"><input type="checkbox" data-c="so" ${tela.so ? 'checked' : ''}>Só as que eu apareço</label>${vePainel() ? `<label class="campo"><span class="peq fraco">Ver as escalas de</span><select data-c="quem"><option value="">Todo mundo</option>${E.pessoas.map(p => `<option value="${p.id}" ${tela.quem === p.id ? 'selected' : ''}>${esc(p.nome)}</option>`).join('')}</select></label>` : ''}
    ${l.length ? porDia(l) : `<div class="cartao"><b>Nada por aqui</b><span class="fraco">${E.pode.escala && !ant ? 'Toque em “Criar” para começar.' : 'Ainda não há escalas nesta lista.'}</span></div>`}</main>${E.pode.escala ? bt('novaEscala', ic('mais', 24, '#F5C443') + 'Criar', 'mais') : ''}`;
  },
  escala() {
    const e = esca(tela.id); if (!e) return topoVolta('Escala') + '<main><div class="cartao"><b>Esta escala não existe mais</b></div></main>';
    const reg = E.pode.registrar && e.status === 'publicada' && e.data <= soma(E.hoje, 7), gest = E.pode.registrar || E.pode.escala, ST = { presente: ['ok', reu(e) ? 'Veio' : 'Presente'], faltou: ['er', 'Faltou'], substituido: ['at', 'Trocou'] };
    setTimeout(() => viu([e]), 0); const fut = e.status === 'publicada' && !passou(e), ids = [...new Set(e.itens.map(serve).filter(Boolean))], nv = ids.filter(p => !e.vistos[p]);
    const lin = i => { const s = ST[i.situacao], c = i.pessoa && !passou(e) && E.pode.escala ? conflito(serve(i), e) : '';
      const corpo = `${foto(serve(i))}<span class="meio">${reu(e) ? '' : `<span class="fraco peq">${esc(fun(i.funcao))}</span>`}<b>${i.pessoa ? esc(nome(serve(i))) : 'Vaga aberta'}</b>${i.substituto ? `<span class="peq">No lugar de ${esc(nome(i.pessoa))}</span>` : ''}${i.funcao_real ? `<span class="peq" style="display:block">Serviu em ${esc(fun(i.funcao_real))}</span>` : ''}${txtFalta(i) ? `<span class="peq" style="display:block">${txtFalta(i)}</span>` : ''}${i.nota ? `<span class="fraco peq" style="display:block">${esc(i.nota)}</span>` : ''}${gest && fut && i.pessoa && !i.situacao ? `<span class="peq" style="display:block;color:var(--${e.vistos[serve(i)] ? 'ok' : 'fraco'})">${e.vistos[serve(i)] ? e.vistos[serve(i)] === 'agora' ? 'Viu agora' : 'Viu em ' + e.vistos[serve(i)].replace(' ', ' às ') : 'Ainda não abriu no app'}</span>` : ''}${c ? `<span class="selo at">${esc(c)}</span>` : ''}</span>${s ? `<span class="selo ${s[0]}">${s[1]}</span>` : ''}`;
      if (!i.pessoa && E.pode.escala) return `<button class="linha" data-a="escolher" data-e="${e.id}" data-i="${i.id}" data-f="${i.funcao}">${corpo}<span class="txt">Escolher</span></button>`;
      return i.pessoa && reg ? `<button class="linha" data-a="registrar" data-e="${e.id}" data-i="${i.id}">${corpo}${s ? '' : '<span class="txt">Registrar</span>'}</button>` : `<div class="linha">${corpo}</div>`; };
    const faltam = e.itens.filter(i => i.pessoa && !i.situacao).length;
    return topoVolta(e.titulo) + `<main><div class="cartao">${e.status === 'rascunho' ? '<span><span class="selo at">Rascunho, só a liderança vê</span></span>' : ''}<b style="font-size:19px">${quando(e)}</b>${e.chegada ? `<span>Chegar às ${h(e.chegada)}</span>` : ''}${e.obs ? `<span class="obs">${esc(e.obs)}</span>` : ''}</div>
    ${minhas(e).length && !passou(e) ? `<div class="cartao"><b>Você está nesta ${NT[e.tipo]}</b><span>${reu(e) ? 'Não pode ir? Avise a coordenação antes, com o motivo.' : 'Não pode servir? Combine alguém para o seu lugar e avise a coordenação.'}</span><div class="botoes">${bt('agenda', 'Pôr na minha agenda', 'bt dois', { id: e.id })}</div></div>` : ''}
    <div class="entre"><h2>${reu(e) ? 'Participantes' : 'Equipe'}</h2><span class="fraco peq">${reu(e) ? e.itens.length : `${e.itens.filter(i => i.pessoa).length} de ${e.itens.length} vagas`}</span></div>
    ${gest && fut && ids.length ? `<div class="cartao${nv.length ? ' at' : ''}"><b>${ids.length - nv.length} de ${ids.length} já ${ids.length - nv.length === 1 ? 'abriu' : 'abriram'} no app</b>${nv.length && E.pode.escala ? `<div class="botoes">${bt('avisar', 'Cobrar quem não abriu', 'bt', { id: e.id, so: 1 })}</div>` : ''}</div>` : ''}
    ${e.itens.length ? `<div class="lista">${e.itens.map(lin).join('')}</div>` : '<div class="cartao fraco">Ninguém por aqui ainda.</div>'}
    ${reg && faltam && e.data <= E.hoje ? bt('todosPresentes', `Marcar ${faltam === 1 ? 'o que está' : 'os ' + faltam} sem registro como presente${faltam === 1 ? '' : 's'}`, 'bt dois', { id: e.id }) : ''}
    ${E.pode.escala ? `<div class="botoes">${e.status === 'rascunho' ? bt('publicar', 'Publicar', 'bt', { id: e.id }) : bt('avisar', 'Avisar no WhatsApp', 'bt', { id: e.id })}${bt('editarEscala', 'Editar', 'bt dois', { id: e.id })}</div>` : ''}
    ${E.pode.escala || E.pode.registrar ? `<div class="botoes">${bt('historico', 'Ver histórico', 'txt', { id: e.id })}${E.pode.escala ? bt('apagarEscala', 'Apagar ' + NT[e.tipo], 'txt" style="color:var(--er);justify-content:flex-end', { id: e.id }) : ''}</div>` : ''}</main>`;
  },
  nova() {
    const r = rasc, ed = !!r.id;
    return topoVolta(reu(r) ? ed ? 'Editar reunião' : 'Nova reunião' : ed ? 'Editar escala' : 'Nova escala') + `<main>
    <div class="seg"><button data-a="tipo" data-v="culto" aria-pressed="${r.tipo === 'culto'}">Culto</button><button data-a="tipo" data-v="semanal" aria-pressed="${r.tipo === 'semanal'}">Semana</button><button data-a="tipo" data-v="reuniao" aria-pressed="${reu(r)}">Reunião</button></div>
    <label class="campo">Título<input data-r="titulo" value="${esc(r.titulo)}" maxlength="80" placeholder="Ex.: ${reu(r) ? 'Reunião da mídia' : '2º Culto'}" autocomplete="off"></label>
    ${r.tipo !== 'semanal' ? `<label class="campo">Data<input type="date" data-r="data" value="${r.data}"></label><div class="dupla"><label class="campo">${reu(r) ? 'Hora' : 'Hora do culto'}<input type="time" data-r="hora" value="${r.hora || ''}"></label>${reu(r) ? '' : `<label class="campo">Chegada<input type="time" data-r="chegada" value="${r.chegada || ''}"></label>`}</div>` : `<div class="dupla"><label class="campo">Começa<input type="date" data-r="data" value="${r.data}"></label><label class="campo">Termina<input type="date" data-r="data_fim" value="${r.data_fim || ''}"></label></div>`}
    <div class="entre"><h2>${reu(r) ? 'Participantes' : 'Equipe'}</h2><span class="fraco peq">${reu(r) ? r.itens.length : `${r.itens.filter(i => i.pessoa).length} de ${r.itens.length} vagas`}</span></div>
    ${r.itens.length ? `<div class="lista">${r.itens.map((i, k) => { const c = i.pessoa ? conflito(i.pessoa, r) : ''; return `<div class="linha">${foto(i.pessoa)}<span class="meio">${reu(r) || !i.funcao ? '' : `<span class="fraco peq">${esc(fun(i.funcao))}</span>`}<b>${i.pessoa ? esc(nome(i.pessoa)) : 'Vaga aberta'}</b>${!reu(r) && !i.funcao ? bt('funcaoR', 'Escolher a função', 'txt', { k }) : ''}${c ? `<span class="selo at">${esc(c)}</span>` : ''}</span>${reu(r) ? '' : bt('escolherR', i.pessoa ? 'Trocar' : 'Escolher', 'txt', { k })}${bt('tirarR', ic('x', 18), 'txt" aria-label="Tirar ' + esc(reu(r) ? nome(i.pessoa) : fun(i.funcao)), { k })}</div>`; }).join('')}</div>` : ''}
    <div class="botoes">${bt('addEquipe', 'Adicionar equipe', 'bt trac')}${reu(r) ? bt('addPessoas', 'Adicionar pessoas', 'bt trac') : bt('addFuncoes', 'Adicionar funções', 'bt trac')}</div>
    ${!ed && !reu(r) && E.escalas.some(e => !reu(e) && e.itens.length) ? bt('copiarDe', 'Copiar funções de outra escala', 'txt') : ''}
    <label class="campo">Observações<textarea data-r="obs" maxlength="1000" placeholder="Ex.: ${reu(r) ? 'local e assunto' : 'camisa preta'}">${esc(r.obs)}</textarea></label>
    ${ed ? '' : `<label class="campo">Repetir toda semana até (opcional)<input type="date" data-r="repetir_ate" value="${r.repetir_ate || ''}"></label>${r.repetir_ate ? `${reu(r) ? '' : `<label class="marca"><input type="checkbox" data-c="repPes" ${r.repetir_pessoas ? 'checked' : ''}>Repetir também as pessoas</label>`}<p class="fraco peq">As cópias ficam em rascunho para você conferir antes de publicar.</p>` : ''}`}
    <div class="botoes">${bt('salvarEscala', 'Salvar rascunho', 'bt dois', { v: 'rascunho' })}${bt('salvarEscala', ed && r.status === 'publicada' ? 'Salvar' : 'Publicar', 'bt', { v: 'publicada' })}</div></main>`;
  },
  panorama() {
    const m = tela.mes || E.hoje.slice(0, 7), es = E.escalas.filter(e => !reu(e) && e.data.slice(0, 7) === m), fs = E.funcoes.filter(f => es.some(e => e.itens.some(i => i.funcao === f.id)) || (f.ativo && tela.todas));
    const cel = (e, f) => { const l = e.itens.filter(i => i.funcao === f.id);
      const r = l.map(i => { if (!i.pessoa) return E.pode.escala ? `<button class="cel vaga" data-a="escolher" data-e="${e.id}" data-i="${i.id}" data-f="${f.id}">Vaga <b aria-hidden="true">+</b></button>` : '<span class="cel vaga">Vaga</span>';
        const c = !passou(e) && E.pode.escala && conflito(serve(i), e), s = i.situacao === 'presente' ? ['ok', '✓', 'presente'] : i.situacao === 'faltou' ? ['er', '✕', 'faltou'] : i.substituto ? ['at', '⇄', 'trocou'] : c ? ['at', '!', c] : ['', '', ''];
        return `<button class="cel ${s[0]}" data-a="ir" data-n="escala" data-id="${e.id}" aria-label="${esc(nome(serve(i)))}${s[2] ? ', ' + esc(s[2]) : ''}"><span>${esc(nome(serve(i)).split(' ').slice(0, 2).join(' '))}</span><b aria-hidden="true">${s[1]}</b></button>`; }).join('');
      return r || (E.pode.escala && !passou(e) ? `<button class="cel" style="background:none;justify-content:center;color:var(--fraco)" data-a="escolher" data-e="${e.id}" data-i="" data-f="${f.id}" aria-label="Escalar em ${esc(f.nome)}">+</button>` : ''); };
    return topoVolta('Panorama', '', 1) + `<main class="largo"><div class="entre">${bt('mes', ic('volta', 20), 'icone" aria-label="Mês anterior', { v: -1 })}<h2>${MES[m.slice(5) - 1][0].toUpperCase() + MES[m.slice(5) - 1].slice(1)} de ${m.slice(0, 4)}</h2>${bt('mes', ic('dir', 20), 'icone" aria-label="Próximo mês', { v: 1 })}</div>
    ${es.length && fs.length ? `<div class="grade"><table><thead><tr><th scope="col">Função</th>${es.map(e => `<th scope="col"><button data-a="ir" data-n="escala" data-id="${e.id}" style="text-align:left;padding:0;font-weight:700">${e.tipo === 'semanal' ? 'Semana ' + dm(e.data) : SEMC[sem(e.data)] + ' ' + dm(e.data)}<br><span class="fraco peq">${esc(e.titulo)}${e.hora ? ', ' + h(e.hora) : ''}</span>${e.status === 'rascunho' ? '<br><span class="selo at">Rascunho</span>' : ''}</button></th>`).join('')}</tr></thead><tbody>${fs.map(f => `<tr><th scope="row">${esc(f.nome)}</th>${es.map(e => `<td>${cel(e, f)}</td>`).join('')}</tr>`).join('')}</tbody></table></div>
    <p class="peq fraco">✓ presente &nbsp; ✕ faltou &nbsp; ⇄ trocou &nbsp; ! atenção &nbsp; + vaga para escalar</p>` : '<div class="cartao"><b>Nenhuma escala neste mês</b></div>'}
    ${E.pode.escala ? `<label class="marca"><input type="checkbox" data-c="todas" ${tela.todas ? 'checked' : ''}>Mostrar todas as funções</label>` : ''}</main>`;
  },
  indisp() {
    const lid = E.pode.escala, m = tela.mes || E.hoje.slice(0, 7), todos = lid && tela.f !== 'eu', l = E.indisponibilidades.filter(i => (todos || i.pessoa === E.eu.id));
    const p = u(m + '-01'), vaz = p.getUTCDay(), n = new Date(Date.UTC(+m.slice(0, 4), +m.slice(5), 0)).getUTCDate(); let c = '<span></span>'.repeat(vaz);
    for (let d = 1; d <= n; d++) { const x = m + '-' + String(d).padStart(2, '0'), q = l.filter(i => bate(i, x)).length; c += `<button data-a="diaInd" data-d="${x}" class="${q ? 'tem' : ''} ${x === E.hoje ? 'hoje' : ''}" aria-label="${d} de ${MES[m.slice(5) - 1]}${q ? `, ${q} indisponível` : ''}">${d}</button>`; }
    const fut = l.filter(i => i.fim >= E.hoje);
    return topo() + `<main><h1>Indisponibilidades</h1>${lid ? `<div class="seg"><button data-a="fInd" data-v="" aria-pressed="${todos}">Todos</button><button data-a="fInd" data-v="eu" aria-pressed="${!todos}">Só eu</button></div>` : '<p class="fraco">Marque os dias em que você não pode servir. Só a liderança vê o motivo.</p>'}
    <div class="entre">${bt('mes', ic('volta', 20), 'icone" aria-label="Mês anterior', { v: -1 })}<h2>${MES[m.slice(5) - 1][0].toUpperCase() + MES[m.slice(5) - 1].slice(1)} de ${m.slice(0, 4)}</h2>${bt('mes', ic('dir', 20), 'icone" aria-label="Próximo mês', { v: 1 })}</div>
    <div class="mes">${SEMC.map(s => `<b>${s}</b>`).join('')}${c}</div>${bt('novaInd', 'Marcar indisponibilidade', 'bt')}
    ${fut.length ? `<h2>Próximas</h2><div class="lista">${fut.map(i => `<div class="linha"><span class="meio"><b>${todos ? esc(nome(i.pessoa)) : txtInd(i)}</b>${todos ? `<span class="peq">${txtInd(i)}</span>` : ''}${i.motivo ? `<span class="fraco peq" style="display:block">${esc(i.motivo)}</span>` : ''}</span>${bt('apagarInd', 'Apagar', 'txt', { id: i.id })}</div>`).join('')}</div>` : ''}</main>`;
  },
  ministerio() {
    const fn = tela.aba === 'fun', eq = tela.aba === 'eq', q = semAcento(tela.q || '');
    const PF = { lider: 'Líder', coordenador: 'Coordenador', membro: 'Membro' };
    return topo() + `<main><h1>Ministério</h1><div class="seg"><button data-a="abaMin" data-v="" aria-pressed="${!fn && !eq}">Membros ${E.pessoas.length}</button><button data-a="abaMin" data-v="eq" aria-pressed="${eq}">Equipes</button><button data-a="abaMin" data-v="fun" aria-pressed="${fn}">Funções</button></div>` + (eq ? `<p class="fraco">Monte a equipe uma vez, com a função de cada um. Na hora da escala ou da reunião, é só marcar a equipe.</p>${E.equipes.length ? `<div class="lista">${E.equipes.map(q => `<button class="linha" data-a="abreEquipe" data-id="${q.id}"><span class="meio"><b>${esc(q.nome)}</b><span class="fraco peq">${q.pessoas.length} ${q.pessoas.length === 1 ? 'pessoa' : 'pessoas'}</span></span>${ic('dir', 18)}</button>`).join('')}</div>` : '<div class="cartao">Nenhuma equipe criada.</div>'}${E.pode.escala || E.pode.membros ? bt('abreEquipe', 'Nova equipe', 'bt') : ''}` : fn ?
      `<div class="lista">${E.funcoes.map((f, k) => `<div class="linha"><span class="meio"><b>${esc(f.nome)}</b>${f.ativo ? '' : '<span class="selo">Desligada</span>'}</span>${E.pode.membros ? (k ? bt('subir', '↑', 'txt" aria-label="Subir ' + esc(f.nome), { k }) : '') + bt('editarFuncao', 'Editar', 'txt', { id: f.id }) : ''}</div>`).join('')}</div>${E.pode.membros ? bt('editarFuncao', 'Nova função', 'bt') : ''}` :
      `<label class="campo"><span class="peq fraco">Buscar pelo nome</span><input data-q value="${esc(tela.q || '')}" autocomplete="off"></label>${E.pode.membros ? `<div class="botoes">${bt('ir', 'Adicionar pessoa', 'bt', { n: 'pessoa', id: '' })}${bt('ir', 'Colar lista', 'bt dois', { n: 'importar' })}</div>` : ''}
      ${E.vapid && (E.pode.escala || E.pode.membros) ? `<label class="marca"><input type="checkbox" data-c="semAv" ${tela.semAv ? 'checked' : ''}>Só quem não ligou os avisos (${E.pessoas.filter(p => !p.avisos).length} de ${E.pessoas.length})</label>` : ''}
      <div class="lista">${E.pessoas.filter(p => semAcento(p.nome).includes(q) && !(tela.semAv && p.avisos)).map(p => `<button class="linha" data-a="ir" data-n="pessoa" data-id="${p.id}">${foto(p.id)}<span class="meio"><b>${esc(p.nome)}</b><span class="fraco peq">${[p.perfil !== 'membro' ? PF[p.perfil] : '', p.whatsapp ? '' : 'sem WhatsApp', E.vapid && p.avisos ? 'avisos ligados' : '', p.exclusao ? 'pediu exclusão dos dados' : ''].filter(Boolean).join(' · ') || 'Membro'}</span></span>${ic('dir', 18)}</button>`).join('')}</div>
      ${semSenha().length ? bt('convites', `Convidar quem falta criar senha (${semSenha().length})`, 'bt dois') : ''}${bt('exportar', 'Baixar tudo em planilha', 'bt dois')}`) + '</main>';
  },
  equipe() {
    const q = eqr; if (!q) return topoVolta('Equipe') + '<main></main>';
    return topoVolta(q.id ? 'Editar equipe' : 'Nova equipe') + `<main><label class="campo">Nome da equipe<input data-eq value="${esc(q.nome)}" maxlength="60" placeholder="Ex.: Equipe A" autocomplete="off"></label>
    <div class="entre"><h2>Pessoas</h2><span class="fraco peq">${q.pessoas.length}</span></div>
    ${q.pessoas.length ? `<div class="lista">${q.pessoas.map((g, k) => `<div class="linha">${foto(g.id)}<span class="meio"><b>${esc(nome(g.id))}</b><select data-ef="${k}" aria-label="Função de ${esc(nome(g.id))}" style="min-height:44px;margin-top:4px"><option value="">Sem função fixa</option>${E.funcoes.filter(f => f.ativo || f.id === g.funcao).map(f => `<option value="${f.id}" ${f.id === g.funcao ? 'selected' : ''}>${esc(f.nome)}</option>`).join('')}</select></span>${bt('tirarEq', ic('x', 18), 'txt" aria-label="Tirar ' + esc(nome(g.id)), { k })}</div>`).join('')}</div>` : ''}
    ${bt('addPessoas', 'Adicionar pessoas', 'bt trac')}${bt('salvarEquipe', 'Salvar equipe', 'bt')}${q.id ? bt('apagarEquipe', 'Apagar equipe', 'bt per') : ''}</main>`;
  },
  pessoa() {
    const p = tela.id ? pes(tela.id) : { nome: '', funcoes: E.funcoes.map(f => f.id), perms: {}, perfil: 'membro' }; if (!p) return topoVolta('Pessoa') + '<main></main>';
    const ed = E.pode.membros, PM = { escala: 'Montar escalas', registrar: 'Registrar presença e trocas', membros: 'Gerenciar membros e funções', permissoes: 'Gerenciar permissões' };
    return topoVolta(tela.id ? p.nome : 'Nova pessoa') + `<main><form id="fp" style="display:contents"><fieldset ${ed ? '' : 'disabled'} style="border:0;padding:0;margin:0;display:flex;flex-direction:column;gap:18px;min-width:0">
    <label class="campo">Nome<input name="nome" value="${esc(p.nome)}" maxlength="80" autocomplete="off"></label>
    <label class="campo">WhatsApp com DDD<input name="whatsapp" type="tel" value="${esc(p.whatsapp)}" placeholder="92 9…" autocomplete="off"></label>
    <label class="campo">Aniversário, só dia e mês<input name="aniv" inputmode="numeric" value="${p.dia ? String(p.dia).padStart(2, '0') + '/' + String(p.mes).padStart(2, '0') : ''}" placeholder="dd/mm" maxlength="5" autocomplete="off"></label>
    <details><summary style="min-height:44px;font-weight:700;cursor:pointer">Funções (${p.funcoes.length && p.funcoes.length < E.funcoes.length ? p.funcoes.length + ' de ' + E.funcoes.length : 'todas'})</summary><p class="fraco peq">Desmarque o que esta pessoa não faz.</p>${E.funcoes.filter(f => f.ativo).map(f => `<label class="marca"><input type="checkbox" name="f" value="${f.id}" ${p.funcoes.includes(f.id) ? 'checked' : ''}>${esc(f.nome)}</label>`).join('')}</details></fieldset></form>
    ${ed ? bt('salvarPessoa', 'Salvar', 'bt') : ''}
    ${tela.id ? `<h2>Link pessoal</h2><p class="fraco peq">Abre as escalas desta pessoa sem senha. Não dá poder de liderança.</p><div class="botoes">${bt('linkPessoa', 'Enviar link', 'bt dois', { id: p.id })}</div>` : ''}
    ${tela.id && E.pode.permissoes ? `<h2>Permissões</h2><div class="seg">${[['lider', 'Líder'], ['coordenador', 'Coordenador'], ['membro', 'Membro']].map(([v, t]) => `<button data-a="perfil" data-v="${v}" aria-pressed="${(tela.perfil || p.perfil) === v}">${t}</button>`).join('')}</div>
    <div id="perms">${Object.entries(PM).map(([k, t]) => `<label class="marca"><input type="checkbox" name="${k}" ${(tela.perms || p.perms)[k] ? 'checked' : ''}>${t}</label>`).join('')}</div>${bt('salvarPerms', 'Salvar permissões', 'bt dois')}
    ${Object.values(p.perms).some(Boolean) ? `<p class="fraco peq">${p.login ? 'Já tem login. Se esqueceu a senha, envie um novo convite.' : 'Para usar as permissões, a pessoa precisa criar uma senha.'}</p>${bt('convite', p.login ? 'Novo convite de senha' : 'Enviar convite de acesso', 'bt dois', { id: p.id })}` : ''}` : ''}
    ${tela.id && ed && p.id !== E.eu.id ? bt('removerPessoa', 'Remover e apagar dados', 'bt per', { id: p.id }) : ''}</main>`;
  },
  importar() {
    const l = tela.lista;
    return topoVolta('Colar lista') + `<main>${l ? `<p><b>${l.filter(x => x.ok).length} pessoas</b> serão cadastradas.${l.some(x => !x.ok) ? ` ${l.filter(x => !x.ok).length} ficam de fora.` : ''} Nada foi gravado ainda.</p><div class="previa"><table><tr><th>Nome</th><th>Aniversário</th><th>WhatsApp</th><th></th></tr>${l.map(x => `<tr><td>${esc(x.nome)}</td><td>${x.dia ? x.dia + '/' + x.mes : '–'}</td><td>${esc(x.whatsapp || '–')}</td><td>${x.aviso ? `<span class="selo ${x.ok ? 'at' : 'er'}">${esc(x.aviso)}</span>` : ''}</td></tr>`).join('')}</table></div><div class="botoes">${bt('refazLista', 'Corrigir', 'bt dois')}${l.some(x => x.ok) ? bt('gravaLista', 'Cadastrar', 'bt') : ''}</div>`
      : `<p>Copie da planilha e cole aqui, uma pessoa por linha: nome, aniversário e WhatsApp. Só o nome é obrigatório.</p><label class="campo">Lista<textarea id="lista" style="min-height:240px" placeholder="Maria Silva; 12/03; 92 99999-0000">${esc(tela.txt || '')}</textarea></label>${bt('preverLista', 'Ver prévia', 'bt')}`}</main>`;
  },
  painel() {
    if (!vePainel()) return topoVolta('Painel da equipe') + '<main><div class="cartao">Só a liderança vê o painel.</div></main>';
    const { tipo, por, eq } = pp0(), R = tipo === 'reuniao', x = numeros(tela.per, tipo), ant = tela.comp ? numeros(tela.comp, tipo) : null;
    const C = R ? { serviu: 'Veio', faltou: 'Faltou', parado: 'Nunca veio' } : { serviu: 'Serviu', faltou: 'Faltou', trocou: 'Trocou', parado: 'Sem servir' };
    const dentro = p => !eq || eq.pessoas.some(g => g.id === p.id), val = r => por === 'faltou' || por === 'trocou' ? r.reg.filter(z => z.sit === por && (por !== 'faltou' || !tela.jus || z.justificada === (tela.jus === 's')) && (!tela.avi || z.avisou === (tela.avi === 's'))).length : r[por];
    const P = x.p.filter(r => dentro(r.p)), Q = ant?.p.filter(r => dentro(r.p)), vq = id => { const r = Q?.find(r => r.p.id === id); return r ? val(r) : 0; };
    const o = por === 'parado' ? P.filter(r => !r.serviu && (!R || r.esc)).sort((a, b) => a.ult.localeCompare(b.ult) || a.p.nome.localeCompare(b.p.nome)) : P.filter(r => val(r) || vq(r.p.id)).sort((a, b) => val(b) - val(a) || vq(b.p.id) - vq(a.p.id) || a.p.nome.localeCompare(b.p.nome)), mx = Math.max(1, ...o.map(r => Math.max(val(r) || 0, vq(r.p.id) || 0)));
    const sr = x.l.filter(e => e.itens.some(i => i.pessoa && !i.situacao)).length, S = (l, k) => l.reduce((a, r) => a + r[k], 0), vez = n => n + (n === 1 ? ' vez' : ' vezes'), N = R ? ['reunião feita', 'reuniões feitas'] : ['escala feita', 'escalas feitas'];
    const nA = nomePer(tela.per), nB = ant && nomePer(tela.comp), qd = R ? [['Presenças', 'serviu'], ['Faltas', 'faltou']] : [['Presenças', 'serviu'], ['Faltas', 'faltou'], ['Trocas', 'trocou']];
    return topoVolta('Painel da equipe') + `<main><div class="seg">${[['escala', 'Escalas'], ['reuniao', 'Reuniões']].map(([v, t]) => `<button data-a="painelTipo" data-v="${v}" aria-pressed="${tipo === v}">${t}</button>`).join('')}</div>
    <div class="dupla">${selPer('per', 'Período', tela.per)}${selPer('comp', 'Comparar com', tela.comp, 1)}</div>
    ${E.equipes.length ? `<label class="campo">Equipe<select data-c="eqp"><option value="">Todo mundo</option>${E.equipes.map(q => `<option value="${q.id}" ${eq === q ? 'selected' : ''}>${esc(q.nome)}</option>`).join('')}</select></label>` : ''}
    ${ant ? `<div class="previa" style="max-height:none"><table><thead><tr><th></th><th scope="col">${nA}</th><th scope="col">${nB}</th></tr></thead><tbody><tr><th scope="row">${R ? 'Reuniões' : 'Escalas'}</th><td><b>${x.l.length}</b></td><td>${ant.l.length}</td></tr>${qd.map(([t, k]) => `<tr><th scope="row">${t}</th><td><b>${S(P, k)}</b></td><td>${S(Q, k)}</td></tr>`).join('')}</tbody></table></div>` : `<div class="cartao"><b>${x.l.length} ${N[+(x.l.length !== 1)]} no período</b><span>${qd.map(([t, k]) => S(P, k) + ' ' + t.toLowerCase()).join(', ')}</span></div>`}
    ${sr ? `<div class="cartao at"><b>${sr} ${R ? sr === 1 ? 'reunião está' : 'reuniões estão' : sr === 1 ? 'escala está' : 'escalas estão'} sem registro completo</b><span>Só entra na conta o que a coordenação registrou.</span></div>` : ''}
    <div class="seg">${Object.entries(C).map(([v, t]) => `<button data-a="painelPor" data-v="${v}" aria-pressed="${v === por}" style="font-size:14px;padding:0 2px">${t}</button>`).join('')}</div>
    ${por === 'faltou' || por === 'trocou' ? `<div class="dupla">${por === 'faltou' ? `<label class="campo">Justificativa<select data-c="jus">${[['', 'Todas'], ['s', 'Justificada'], ['n', 'Sem justificativa']].map(([v, t]) => `<option value="${v}" ${(tela.jus || '') === v ? 'selected' : ''}>${t}</option>`).join('')}</select></label>` : ''}<label class="campo">Aviso<select data-c="avi">${[['', 'Todos'], ['s', 'Avisou antes'], ['n', 'Não avisou']].map(([v, t]) => `<option value="${v}" ${(tela.avi || '') === v ? 'selected' : ''}>${t}</option>`).join('')}</select></label></div>` : ''}
    ${o.length ? `<div class="lista">${o.map(r => { const v = val(r), w = vq(r.p.id); return `<button class="linha" data-a="verFicha" data-id="${r.p.id}">${foto(r.p.id)}<span class="meio"><b>${esc(r.p.nome)}</b>${por === 'parado' ? `<span class="fraco peq">${r.falta ? 'Chamado, sem registro' : r.esc ? `${R ? 'Chamado' : 'Escalado'} ${vez(r.esc)}, mas não ${R ? 'veio' : 'serviu'}` : 'Nenhuma escala no período'}</span>` : `<span class="barra" aria-hidden="true"><i class="${por}" style="width:${Math.round(100 * v / mx)}%"></i></span><span class="fraco peq">${[r.esc ? (R ? 'Chamado ' : 'Escalado ') + vez(r.esc) : '', r.cobriu ? 'Cobriu ' + vez(r.cobriu) : ''].filter(Boolean).join('. ')}</span>`}</span>${por === 'parado' ? ic('dir', 18) : `<span style="text-align:right"><b style="font-size:20px">${v}</b>${ant ? `<span class="fraco peq" style="display:block">antes ${w}</span>` : ''}</span>`}</button>`; }).join('')}</div>${ant && por !== 'parado' ? `<p class="fraco peq">Número grande: ${nA}. “Antes”: ${nB}.</p>` : ''}` : `<div class="cartao">${por === 'parado' ? x.l.length ? `Todos ${R ? 'vieram a pelo menos uma' : 'serviram no período'}.` : 'Nada feito neste período.' : 'Nenhum registro com esse filtro.'}</div>`}</main>`;
  },
  ficha() {
    const pp = pes(tela.id); if (!vePainel() || !pp) return topoVolta('Pessoa') + '<main></main>';
    const z0 = { esc: 0, serviu: 0, faltou: 0, trocou: 0, cobriu: 0 }, X = numeros(tela.per, 'escala').p.find(y => y.p.id === tela.id) || z0, Y = numeros(tela.per, 'reuniao').p.find(y => y.p.id === tela.id) || z0, [de] = faixa(tela.per);
    const l = E.escalas.filter(e => (tela.per?.length === 7 ? e.data.slice(0, 7) === tela.per : e.data >= de) && e.itens.some(i => i.pessoa === tela.id || i.substituto === tela.id)).reverse();
    const det = e => { const i = e.itens.find(i => i.pessoa === tela.id && i.situacao && i.situacao !== 'presente'); return i ? [txtFalta(i), esc(i.nota)].filter(Boolean).join('. ') : ''; };
    const st = e => { const i = e.itens.find(i => i.substituto === tela.id); if (i) return `<span class="selo ok">Cobriu ${esc(nome(i.pessoa).split(' ')[0])}</span>`; const m = e.itens.filter(i => i.pessoa === tela.id), s = m.find(i => i.situacao === 'presente') || m.find(i => i.situacao) || m[0]; return { presente: `<span class="selo ok">${reu(e) ? 'Veio' : 'Serviu'}</span>`, faltou: '<span class="selo er">Faltou</span>', substituido: '<span class="selo at">Trocou</span>' }[s.situacao] || (passou(e) ? '<span class="selo">Sem registro</span>' : `<span class="selo">${reu(e) ? 'Chamado' : 'Escalado'}</span>`); };
    const q4 = l => `<div class="quatro">${l.map(([t, n]) => `<div class="cartao" style="gap:0"><b style="font-size:26px">${n}</b><span class="peq fraco">${t}</span></div>`).join('')}</div>`;
    return topoVolta(pp.nome) + `<main>${selPer('per', 'Período', tela.per)}
    <h2>Escalas</h2>${q4([['Escalado', X.esc], ['Serviu', X.serviu], ['Faltou', X.faltou], ['Trocou', X.trocou]])}
    ${X.cobriu ? `<p>Cobriu outras pessoas ${X.cobriu} ${X.cobriu === 1 ? 'vez' : 'vezes'}.</p>` : ''}
    <h2>Reuniões</h2>${q4([['Chamado', Y.esc], ['Veio', Y.serviu], ['Faltou', Y.faltou]])}<h2>Onde aparece</h2>
    ${l.length ? `<div class="lista">${l.map(e => `<button class="linha" data-a="ir" data-n="escala" data-id="${e.id}"><span class="meio"><b>${esc(e.titulo)}</b><span class="fraco peq">${e.tipo === 'semanal' ? quando(e) : dm(e.data) + ', ' + h(e.hora)}${reu(e) ? '. Reunião' : '. ' + esc(e.itens.filter(i => i.pessoa === tela.id || i.substituto === tela.id).map(i => fun(i.funcao)).join(', '))}</span>${det(e) ? `<span class="peq" style="display:block">${det(e)}</span>` : ''}</span>${st(e)}</button>`).join('')}</div>` : '<div class="cartao">Nada no período.</div>'}</main>`;
  },
  notif() {
    const l = tela.l; if (!l) setTimeout(() => A.buscaNotif(), 0); let d = '';
    return topoVolta('Notificações') + `<main>${secaoAvisos()}${!l ? '<p class="fraco">Carregando…</p>' : l.length ? l.map(n => { const novo = n.dia !== d; d = n.dia; return `${novo ? `<h2 style="font-size:16px">${n.dia === E.hoje ? 'Hoje' : n.dia === soma(E.hoje, -1) ? 'Ontem' : longo(n.dia)}</h2>` : ''}<${esca(n.escala) ? `button data-a="ir" data-n="escala" data-id="${n.escala}"` : 'div'} class="cartao" style="gap:4px"><span class="entre"><b>${esc(n.titulo)}</b>${n.lida ? '' : '<span class="selo at">Nova</span>'}</span><span>${esc(n.corpo.replace(' Toque para confirmar que viu.', ''))}</span><span class="fraco peq">${n.hora}</span></${esca(n.escala) ? 'button' : 'div'}>`; }).join('') : '<div class="cartao"><b>Nenhuma notificação ainda</b><span class="fraco">Escalas novas, mudanças e lembretes aparecem aqui.</span></div>'}</main>`;
  },
  aniv() {
    const l = E.pessoas.filter(p => p.mes && p.ativo).sort((a, b) => a.mes - b.mes || a.dia - b.dia);
    return topoVolta('Aniversariantes') + `<main>${MES.map((m, k) => { const x = l.filter(p => p.mes === k + 1); return x.length ? `<h2>${m[0].toUpperCase() + m.slice(1)}</h2><div class="lista">${x.map(p => `<div class="linha">${foto(p.id)}<span class="meio"><b>${esc(p.nome)}</b></span>dia ${p.dia}</div>`).join('')}</div>` : ''; }).join('') || '<div class="cartao">Nenhum aniversário cadastrado.</div>'}</main>`;
  },
  eu() {
    const t = guarda.get('esc_tema') || '';
    return topoVolta('Configurações') + `<main><div class="cartao"><b>${esc(E.eu.nome)}</b><span class="fraco">${E.com_login ? 'Você entrou com e-mail e senha.' : 'Você entrou pelo seu link pessoal.'}</span></div>
    ${E.pode.escala || E.pode.membros ? `<h2>Ver como membro</h2><p class="fraco">Mostra o app do jeito que um membro vê, com os dados de agora.</p>${bt('verMembro', 'Ver como membro', 'bt dois')}` : ''}
    ${visao || avisosEst() === 'fora' ? '' : `<h2>Notificações</h2>${bt('ir', 'Ver e ajustar notificações', 'bt dois', { n: 'notif' })}`}
    <h2>Tema</h2><div class="seg">${[['', 'Automático'], ['claro', 'Claro'], ['escuro', 'Escuro']].map(([v, n]) => `<button data-a="tema" data-v="${v}" aria-pressed="${t === v}">${n}</button>`).join('')}</div>
    <h2>Seus dados</h2><p>${TERMO}</p>${E.eu.exclusao ? `<div class="cartao at">Você pediu a exclusão dos seus dados. A liderança vai concluir.</div>${bt('dados', 'Cancelar o pedido', 'bt dois', { v: 'cancelar_exclusao' })}` : bt('pedirExclusao', 'Pedir exclusão dos meus dados', 'txt')}
    <h2>Pôr na tela inicial</h2><p class="fraco">iPhone: no Safari, toque em Compartilhar e em “Adicionar à Tela de Início”. Android: no Chrome, abra o menu e toque em “Adicionar à tela inicial”.</p>
    ${visao ? '' : bt('sair', 'Sair deste aparelho', 'bt per')}</main>`;
  }
};
const TERMO = 'Guardamos seu nome, WhatsApp, dia e mês de aniversário, suas escalas, presenças e faltas, quando você abriu cada escala, o endereço de aviso do seu celular (se ligar os avisos) e os dias em que você não pode servir. Usamos só para organizar as escalas do ministério. Seu telefone e seus motivos aparecem só para a liderança autorizada.';
const vePainel = () => E.pode.registrar || E.pode.escala;
const PERI = { 30: 'Últimos 30 dias', 90: 'Últimos 3 meses', 365: 'Último ano' };
const mesTxt = m => MES[m.slice(5) - 1][0].toUpperCase() + MES[m.slice(5) - 1].slice(1) + ' ' + m.slice(0, 4), nomePer = p => p && p.length === 7 ? mesTxt(p) : PERI[p || 90];
const meses = () => Array.from({ length: 13 }, (_, k) => iso(new Date(Date.UTC(+E.hoje.slice(0, 4), +E.hoje.slice(5, 7) - 1 - k, 1))).slice(0, 7));
const selPer = (c, t, v, comp) => `<label class="campo">${t}<select data-c="${c}">${comp ? '<option value="">Não comparar</option>' : Object.entries(PERI).map(([k, n]) => `<option value="${k}" ${(v || '90') === k ? 'selected' : ''}>${n}</option>`).join('')}${meses().map(m => `<option value="${m}" ${v === m ? 'selected' : ''}>${mesTxt(m)}</option>`).join('')}</select></label>`;
const pp0 = () => { const tipo = tela.tipo || 'escala'; return { tipo, por: tipo === 'reuniao' && tela.por === 'trocou' ? 'serviu' : tela.por || 'serviu', eq: E.equipes.find(q => q.id === tela.eqp) }; };
const faixa = p => p && p.length === 7 ? [p + '-01', iso(new Date(Date.UTC(+p.slice(0, 4), +p.slice(5), 0)))] : [soma(E.hoje, -(p || 90)), E.hoje];
const txtFalta = i => 'nota' in i && i.situacao === 'faltou' && i.avisou != null ? (i.justificada ? 'Justificada' : 'Sem justificativa') + (i.avisou ? ', avisou antes' : ', não avisou') : 'nota' in i && i.situacao === 'substituido' && i.avisou != null ? i.avisou ? 'Avisou antes' : 'Não avisou' : '';
/* Conta por escala, não por função: duas funções no mesmo culto valem uma. "Trocou" e "faltou" são de quem estava escalado. */
function numeros(per, tipo) {
  const [de, ate] = faixa(per), l = E.escalas.filter(e => reu(e) === (tipo === 'reuniao') && e.status === 'publicada' && (e.data_fim || e.data) <= E.hoje && e.data >= de && e.data <= ate);
  return { l, p: E.pessoas.filter(p => p.ativo).map(p => {
    const r = { p, esc: 0, serviu: 0, faltou: 0, trocou: 0, cobriu: 0, falta: 0, ult: '', reg: [] };
    for (const e of l) { const m = e.itens.filter(i => i.pessoa === p.id), c = e.itens.some(i => i.substituto === p.id); if (!m.length && !c) continue;
      if (m.length) { r.esc++; const pres = m.some(i => i.situacao === 'presente'), z = m.find(i => i.situacao === 'faltou') || m.find(i => i.situacao === 'substituido'); if (pres) r.serviu++; else if (z) { r[z.situacao === 'faltou' ? 'faltou' : 'trocou']++; r.reg.push({ sit: z.situacao === 'faltou' ? 'faltou' : 'trocou', justificada: !!z.justificada, avisou: !!z.avisou }); } else if (!c) r.falta++; if (c && !pres) { r.serviu++; r.cobriu++; } else if (c) r.cobriu++; if (pres && e.data > r.ult) r.ult = e.data; }
      else { r.serviu++; r.cobriu++; } if (c && e.data > r.ult) r.ult = e.data; }
    return r; }) };
}
let eqr = null, varios = null; // equipe em edição; escolha de várias pessoas
const txtInd = i => (i.toda_semana ? `Toda ${SEM[sem(i.inicio)]}, até ${dm(i.fim)}` : i.inicio === i.fim ? longo(i.inicio) : `De ${dm(i.inicio)} a ${dm(i.fim)}`) + (i.periodo === 'dia' ? '' : ', ' + PER[i.periodo]);

/* Só o miolo rola; a barra de baixo faz parte da estrutura. No iPhone, barra fixa se perdia ao fechar o teclado. */
const rola = () => $('.rola') || $('#app');
const assenta = () => setTimeout(() => { if (!/^(INPUT|TEXTAREA|SELECT)$/.test(document.activeElement?.tagName)) scrollTo(0, 0); }, 60);
addEventListener('focusout', assenta); window.visualViewport?.addEventListener('resize', assenta);
function desenha(mantem) {
  const y = rola().scrollTop, g = $('.grade'), gx = g?.scrollLeft, gy = g?.scrollTop;
  $('#app').innerHTML = `<div class="moldura"><div class="rola">${visao ? `<div class="faixa"><span>Você está vendo como membro</span>${bt('voltarLider', 'Voltar', '')}</div>` : ''}${T[tela.n]()}</div>${abas()}</div>`;
  document.title = 'Escalas NIBGC'; rola().scrollTop = mantem ? y : 0; if (mantem && $('.grade') && g) { $('.grade').scrollLeft = gx; $('.grade').scrollTop = gy; }
}
function ir(t) { if (tela.n === 'notif') tela = { n: 'notif' }; pilha.push(tela); tela = t; history.pushState({ k: pilha.length }, ''); desenha(); }
addEventListener('popstate', () => { if (folhaAberta) { fecha(true); history.pushState({}, ''); return; } if (pilha.length) { tela = pilha.pop(); if (tela.n === 'nova' && !rasc) tela = { n: 'escalas' }; if (tela.n === 'equipe' && !eqr) tela = { n: 'ministerio', aba: 'eq' }; if (E) desenha(); } });
function troca(t) { tela = t; desenha(); }

/* ---------- folhas e avisos ---------- */
let antesFoco = null, aoFechar = null;
function folha(html, titulo) {
  antesFoco ||= document.activeElement; folhaAberta = true;
  $('#folha').innerHTML = `<div class="fundo"><div class="painel" role="dialog" aria-modal="true" aria-label="${esc(titulo)}" tabindex="-1"><div class="entre"><h2>${esc(titulo)}</h2>${bt('fechar', ic('x', 20), 'icone" aria-label="Fechar')}</div>${html}</div></div>`;
  document.body.style.overflow = 'hidden'; $('.painel').focus();
}
function fecha() { folhaAberta = false; $('#folha').innerHTML = ''; document.body.style.overflow = ''; antesFoco?.isConnected && antesFoco.focus(); antesFoco = null; const f = aoFechar; aoFechar = null; f?.(false); }
const confirma = (tit, txt, sim, cls = 'per') => new Promise(ok => { folha(`<p>${esc(txt)}</p><div class="botoes">${bt('fechar', 'Voltar', 'bt dois')}${bt('simConf', sim, 'bt ' + cls)}</div>`, tit); aoFechar = ok; });
let tAviso; function aviso(t, acao, txt) { $('#aviso').innerHTML = `<div><span>${esc(t)}</span>${acao ? `<button>${txt}</button>` : ''}</div>`; if (acao) $('#aviso button').onclick = () => { $('#aviso').innerHTML = ''; acao(); }; clearTimeout(tAviso); tAviso = setTimeout(() => $('#aviso').innerHTML = '', acao ? 9000 : 4500); }
async function copia(t) { try { await navigator.clipboard.writeText(t); aviso('Copiado'); } catch { aviso('Não consegui copiar. Segure o texto para copiar.'); } }
document.addEventListener('keydown', e => { if (!folhaAberta) return; if (e.key === 'Escape') fecha(); if (e.key === 'Tab') { const f = $$('button,a,input,select,textarea', $('.painel')).filter(x => !x.disabled); if (!f.length) return; if (e.shiftKey && [f[0], $('.painel')].includes(document.activeElement)) { e.preventDefault(); f[f.length - 1].focus(); } else if (!e.shiftKey && document.activeElement === f[f.length - 1]) { e.preventDefault(); f[0].focus(); } } });

/* ---------- escolher pessoa ---------- */
let escolha = null;
function abreEscolha(e, fid, atual, pronto, semVaga) { escolha = { e, fid, atual, pronto, semVaga }; listaEscolha(''); }
function listaEscolha(q) {
  const { e, fid, atual } = escolha, dentro = new Set(e.itens.map(i => i.pessoa).filter(Boolean));
  const l = E.pessoas.filter(p => p.ativo && semAcento(p.nome).includes(semAcento(q))).map(p => ({ p, c: conflito(p.id, e), n: servicos(p.id, e.data), sabe: !fid || !p.funcoes?.length || p.funcoes.includes(fid), aqui: dentro.has(p.id) }))
    .sort((a, b) => (b.sabe - a.sabe) || (!!a.c - !!b.c) || (a.aqui - b.aqui) || a.n - b.n || a.p.nome.localeCompare(b.p.nome));
  const li = `${l.map(x => `<button class="linha" data-a="pega" data-id="${x.p.id}">${foto(x.p.id)}<span class="meio"><b>${esc(x.p.nome)}</b><span class="fraco peq">${x.n ? `${x.n} ${x.n > 1 ? 'escalas' : 'escala'} no mês` : 'Nenhuma escala no mês'}</span>${x.c ? `<br><span class="selo at">${esc(x.c)}</span>` : ''}${x.aqui ? '<br><span class="selo">Já está nesta escala</span>' : ''}${x.sabe ? '' : '<br><span class="selo">Não costuma fazer esta função</span>'}</span>${x.p.id === atual ? '<span class="selo ok">Atual</span>' : ''}</button>`).join('') || '<p style="padding:16px 0">Ninguém com esse nome.</p>'}`;
  if ($('#le')) { $('#le').innerHTML = li; return; }
  folha(`<label class="campo"><span class="peq fraco">Buscar pelo nome</span><input data-qe autocomplete="off"></label>${atual && !escolha.semVaga ? bt('pega', 'Deixar a vaga aberta', 'txt', { id: '' }) : ''}<div class="lista" id="le">${li}</div>`, fid ? fun(fid) : 'Escolher pessoa');
}

/* ---------- avisos no celular ---------- */
const IOS = /iPhone|iPad|iPod/.test(navigator.userAgent) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1), INSTALADO = matchMedia('(display-mode: standalone)').matches || navigator.standalone === true;
let ender = null; // endereço de aviso deste aparelho, quando ligado
const temPush = () => 'serviceWorker' in navigator && 'PushManager' in window && 'Notification' in window;
const avisosEst = () => !E.vapid ? 'fora' : IOS && !INSTALADO ? 'instalar' : !temPush() ? 'sem' : Notification.permission === 'denied' ? 'negado' : ender && Notification.permission === 'granted' ? 'ligado' : 'desligado';
const b64u = b => btoa(String.fromCharCode(...new Uint8Array(b))).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, ''), deb64u = t => Uint8Array.from(atob(t.replace(/-/g, '+').replace(/_/g, '/')), c => c.charCodeAt(0));
const PASSOS_IOS = '<ol style="margin:0;padding-left:20px"><li>No Safari, toque em <b>Compartilhar</b> (o quadrado com a seta para cima).</li><li>Toque em <b>Adicionar à Tela de Início</b> e depois em <b>Adicionar</b>.</li><li>Abra o app pelo ícone novo e toque em <b>Ligar avisos</b>.</li></ol>';
async function guardaPush(sub) { await rpc('ligar_avisos', { t: link, ender: sub.endpoint, chave: b64u(sub.getKey('p256dh')), segredo: b64u(sub.getKey('auth')) }); ender = sub.endpoint; }
/* A cada abertura confere se este aparelho continua ligado e no nome de quem está usando. */
async function confereAvisos() { if (visao || !E?.vapid || !temPush() || Notification.permission !== 'granted') return; try { const g = await navigator.serviceWorker.getRegistration('./'), sub = await g?.pushManager.getSubscription(); if (sub) { await guardaPush(sub); if (E && !folhaAberta && ['inicio', 'notif'].includes(tela.n)) desenha(true); } } catch { } }
async function soltaPush() { try { const g = await navigator.serviceWorker?.getRegistration('./'), sub = await g?.pushManager?.getSubscription(); if (sub) { await rpc('desligar_avisos', { t: link, ender: sub.endpoint }).catch(() => { }); await sub.unsubscribe(); } } catch { } ender = null; }
function cartaoAvisos() { const st = avisosEst(); if (visao || !['instalar', 'desligado'].includes(st) || +guarda.get('esc_depois') > Date.now()) return '';
  return `<div class="cartao at"><b>Receba um aviso quando for escalado</b><span>${st === 'instalar' ? 'No iPhone, primeiro coloque o app na tela de início.' : 'Chega no celular quando sair escala sua, 7, 3 e 1 dia antes, e no dia.'}</span><div class="botoes">${st === 'instalar' ? bt('comoInstalar', 'Ver como fazer', 'bt') : bt('ligarAvisos', 'Ligar avisos', 'bt')}${bt('avisosDepois', 'Agora não', 'txt" style="justify-content:center')}</div></div>`; }
function secaoAvisos() { const st = avisosEst(); if (st === 'fora' || visao) return '';
  return `<h2>Avisos no celular</h2>${{ instalar: `<p>No iPhone, os avisos só funcionam com o app na tela de início:</p>${PASSOS_IOS}`, sem: '<p class="fraco">Este navegador não recebe avisos. No Android, use o Chrome. No iPhone, precisa do iOS 16.4 ou mais novo.</p>', negado: '<p>Os avisos estão bloqueados neste aparelho. Libere nas configurações do celular, em Notificações, e abra o app de novo.</p>', desligado: `<p class="fraco">Avisa quando sair escala sua, quando mudar, 7, 3 e 1 dia antes, e no dia.</p>${bt('ligarAvisos', 'Ligar avisos', 'bt')}`, ligado: `<p>Ligados neste aparelho.</p><div class="botoes">${bt('testarAvisos', 'Enviar um teste', 'bt dois')}${bt('desligarAvisos', 'Desligar', 'txt" style="justify-content:center')}</div>` }[st]}`; }

/* ---------- mensagens ---------- */
const wa = (fone, t) => `https://wa.me/${fone ? (fone.length <= 11 ? '55' + fone : fone) : ''}?text=${encodeURIComponent(t)}`;
const msgPessoa = (e, pid, l) => `Olá, ${nome(pid).split(' ')[0]}! ${reu(e) ? 'Você está convocado para a reunião' : 'Você está na escala'} do ${E.ministerio.nome}:\n\n*${e.titulo}*\n${quando(e)}${e.chegada ? `\nChegar às ${h(e.chegada)}` : ''}${reu(e) ? '' : `\nFunção: ${e.itens.filter(i => serve(i) === pid).map(i => fun(i.funcao)).join(', ')}`}${e.obs ? `\n${e.obs}` : ''}\n\n${reu(e) ? 'Se não puder ir, avise a coordenação antes, com o motivo.' : 'Se não puder, combine alguém para o seu lugar e avise a coordenação.'}${l ? `\n\nAbra para confirmar que viu: ${l}` : ''}`;
const msgGrupo = e => `*${e.titulo}*\n${quando(e)}${e.chegada ? `\nChegar às ${h(e.chegada)}` : ''}\n\n${e.itens.map(i => reu(e) ? nome(serve(i)) : `${fun(i.funcao)}: ${i.pessoa ? nome(serve(i)) : '(vaga aberta)'}`).join('\n')}${e.obs ? `\n\n${e.obs}` : ''}`;
const msgConvite = (p, l) => `Olá, ${p.nome.split(' ')[0]}! Crie sua senha para ajudar nas escalas do ${E.ministerio.nome}. O link vale 7 dias e só funciona uma vez:\n${l}`;
const semSenha = () => E.pode.permissoes ? E.pessoas.filter(p => !p.login && Object.values(p.perms).some(Boolean)) : [];
const urlLink = t => BASE + '#p=' + t;
function agendaDatas(e) { const z = s => s.replace(/[-:]/g, ''); if (e.tipo === 'semanal') return [z(e.data), z(soma(e.data_fim || e.data, 1))]; const a = new Date(`${e.data}T${e.chegada || e.hora}:00-04:00`), b = new Date(+new Date(`${e.data}T${e.hora}:00-04:00`) + 2 * 36e5), f = x => x.toISOString().replace(/[-:]|\.000/g, ''); return [f(a), f(b)]; }

/* ---------- lista colada ---------- */
function leLista(txt) {
  const vistos = new Set(E.pessoas.map(p => semAcento(p.nome)));
  return txt.split(/\r?\n/).map(l => l.trim()).filter(Boolean).map(l => {
    const c = l.split(l.includes('\t') ? '\t' : l.includes(';') ? ';' : ',').map(x => x.trim()), r = { nome: c[0].replace(/^\d+[.)-]\s*/, ''), ok: true };
    if (/^nome\b/i.test(r.nome)) return null;
    for (const x of c.slice(1)) { if (!x) continue; let m; const n = x.replace(/\D/g, '');
      if ((m = x.match(/^(\d{4})-(\d\d)-(\d\d)/))) { r.dia = +m[3]; r.mes = +m[2]; } else if ((m = x.match(/^(\d{1,2})[\/.-](\d{1,2})([\/.-]\d{2,4})?$/))) { r.dia = +m[1]; r.mes = +m[2]; }
      else if ((m = semAcento(x).match(/^(\d{1,2}) (?:de )?([a-z]+)/)) && MES.some(k => semAcento(k).startsWith(m[2].slice(0, 3)))) { r.dia = +m[1]; r.mes = MES.findIndex(k => semAcento(k).startsWith(m[2].slice(0, 3))) + 1; }
      else if (n.length >= 10 && n.length <= 13) r.whatsapp = n; else r.aviso = 'Não entendi: ' + x.slice(0, 20); }
    if (r.dia && !dataOk(r.dia, r.mes)) { r.aviso = 'Data inválida, fica sem aniversário'; delete r.dia; delete r.mes; }
    if (r.nome.length < 2) { r.ok = false; r.aviso = 'Sem nome'; } else if (vistos.has(semAcento(r.nome))) { r.ok = false; r.aviso = 'Já cadastrado'; } vistos.add(semAcento(r.nome)); return r;
  }).filter(Boolean);
}
const dataOk = (d, m) => m >= 1 && m <= 12 && d >= 1 && d <= new Date(Date.UTC(2024, m, 0)).getUTCDate();
function planilha(n, linhas) { const c = v => { let s = String(v ?? ''); if (/^[=+\-@\t]/.test(s)) s = "'" + s; return '"' + s.replace(/"/g, '""') + '"'; }; const a = document.createElement('a'); a.href = URL.createObjectURL(new Blob(['\ufeff' + linhas.map(l => l.map(c).join(';')).join('\r\n')], { type: 'text/csv' })); a.download = n; a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 5000); }

/* ---------- ações ---------- */
const A = {
  voltar() { pilha.length ? history.back() : troca({ n: 'inicio' }); }, ir(d) { ir({ n: d.n, id: d.id || undefined }); }, aba(d) { ir({ n: d.n }); atualiza(true); }, fechar() { fecha(); },
  simConf() { const f = aoFechar; aoFechar = null; fecha(); f?.(true); },
  menu() { folha(`<div class="lista">${[...(vePainel() ? [['painel', 'Painel da equipe']] : []), ['notif', 'Notificações'], ['panorama', 'Panorama de escalas'], ['indisp', 'Indisponibilidades'], ['aniv', 'Aniversariantes'], ['eu', 'Configurações']].map(([n, t]) => `<button class="linha" data-a="irMenu" data-n="${n}"><span class="meio"><b>${t}</b></span>${ic('dir', 18)}</button>`).join('')}${E.pode.escala || E.pode.membros ? `<button class="linha" data-a="verMembro"><span class="meio"><b>Ver como membro</b></span>${ic('dir', 18)}</button>` : ''}</div>${E.ministerios.length > 1 ? `<h2>Trocar de ministério</h2><div class="lista">${E.ministerios.map(m => `<button class="linha" data-a="trocaMin" data-id="${m.id}"><span class="meio"><b>${esc(m.nome)}</b></span></button>`).join('')}</div>` : ''}`, 'Menu'); },
  /* pede a permissão antes de qualquer espera: o iPhone só aceita logo depois do toque */
  async ligarAvisos() { const p = await Notification.requestPermission(); if (p !== 'granted') { desenha(true); return aviso(p === 'denied' ? 'Você bloqueou os avisos. Para liberar, use as configurações do celular.' : 'Os avisos continuam desligados.'); }
    let sub; try { await navigator.serviceWorker.register('sw.js'); const g = await navigator.serviceWorker.ready; sub = await g.pushManager.getSubscription() || await g.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: deb64u(E.vapid) }); } catch { return aviso('Este aparelho não conseguiu ligar os avisos. Tente pelo Chrome ou pelo app na tela de início.'); }
    await guardaPush(sub); await atualiza(); await rpc('testar_avisos', { t: link, ender }).catch(() => { }); aviso('Avisos ligados. Um teste chega em instantes.'); },
  async testarAvisos() { await rpc('testar_avisos', { t: link, ender }); aviso('Teste enviado. Deve chegar em instantes.'); },
  async desligarAvisos() { if (!await confirma('Desligar avisos', 'Este aparelho deixa de avisar sobre suas escalas.', 'Desligar')) return; await soltaPush(); guarda.set('esc_depois', Date.now() + 30 * 864e5); await atualiza(); aviso('Avisos desligados'); },
  comoInstalar() { folha(`<p>No iPhone, os avisos só funcionam com o app na tela de início.</p>${PASSOS_IOS}<p class="fraco peq">${E.com_login ? 'Na primeira vez pelo ícone, entre de novo com seu e-mail e senha.' : 'Faça isso com esta página aberta, para o ícone já entrar no seu nome.'}</p>`, 'Ligar avisos no iPhone'); },
  avisosDepois() { guarda.set('esc_depois', Date.now() + 3 * 864e5); desenha(true); },
  async buscaNotif() { const t = tela; try { const l = await rpc('notificacoes', { t: link }); t.l = l; if (tela !== t) return; desenha(true); const n = l.find(x => !x.lida); if (n && !document.hidden) { await rpc('ler_notificacoes', { t: link, ate: Math.max(...l.map(x => x.id)) }); E.eu.nao_lidas = 0; } } catch (e) { t.l ||= []; if (tela === t) { desenha(true); aviso(e.message); } } },
  tpEsc(d) { troca({ ...tela, tp: d.v }); }, painelTipo(d) { troca({ ...tela, tipo: d.v }); }, verFicha(d) { ir({ n: 'ficha', id: d.id, per: tela.per }); }, painelPor(d) { troca({ ...tela, por: d.v }); },
  async verMembro() { const t = await rpc('link_pessoal', { m: E.ministerio.id, v: E.eu.id }), antes = link; visao = true; link = t; try { await busca(); } catch (e) { visao = false; link = antes; throw e; } if (folhaAberta) fecha(); pilha = []; troca({ n: 'inicio' }); },
  async voltarLider() { visao = false; link = guarda.get('esc_link'); await busca(); if (folhaAberta) fecha(); pilha = []; troca({ n: 'inicio' }); },
  irMenu(d) { fecha(); ir({ n: d.n }); }, async trocaMin(d) { minId = d.id; guarda.set('esc_min', minId); fecha(); tela = { n: 'inicio' }; await atualiza(); },
  abaEsc(d) { troca({ ...tela, aba: d.v }); }, abaMin(d) { troca({ n: 'ministerio', aba: d.v }); }, fInd(d) { troca({ ...tela, f: d.v }); },
  mes(d) { const m = tela.mes || E.hoje.slice(0, 7), x = new Date(Date.UTC(+m.slice(0, 4), +m.slice(5) - 1 + +d.v, 1)); troca({ ...tela, mes: iso(x).slice(0, 7) }); },
  novaEscala() { let d = E.hoje; while (sem(d) !== 0) d = soma(d, 1); rasc = { ministerio: E.ministerio.id, tipo: 'culto', titulo: '', data: d, hora: '18:00', chegada: '', obs: '', status: 'rascunho', itens: [], repetir_ate: '' }; ir({ n: 'nova' }); },
  editarEscala(d) { rasc = structuredClone(esca(d.id)); ir({ n: 'nova' }); },
  tipo(d) { rasc.tipo = d.v; if (d.v === 'reuniao') { const v = new Set(); rasc.itens = rasc.itens.filter(i => i.pessoa && !v.has(i.pessoa) && v.add(i.pessoa)); for (const i of rasc.itens) i.funcao = null; if (rasc.titulo === 'Funções da semana') rasc.titulo = ''; } if (d.v === 'semanal') { rasc.data_fim ||= soma(rasc.data, 6); rasc.titulo ||= 'Funções da semana'; } desenha(true); },
  escolherR(d) { const i = rasc.itens[d.k]; abreEscolha(rasc, i.funcao, i.pessoa, id => { i.pessoa = id || null; desenha(true); }); },
  funcaoR(d) { folha(`<div class="lista">${E.funcoes.filter(f => f.ativo).map(f => `<button class="linha" data-a="okFuncaoR" data-k="${d.k}" data-id="${f.id}"><span class="meio"><b>${esc(f.nome)}</b></span></button>`).join('')}</div>`, 'Função de ' + nome(rasc.itens[d.k].pessoa).split(' ')[0]); },
  okFuncaoR(d) { rasc.itens[d.k].funcao = d.id; fecha(); desenha(true); },
  addEquipe() { folha(E.equipes.length ? `<div class="lista">${E.equipes.map(q => `<button class="linha" data-a="okEquipe" data-id="${q.id}"><span class="meio"><b>${esc(q.nome)}</b><span class="fraco peq">${q.pessoas.length} ${q.pessoas.length === 1 ? 'pessoa' : 'pessoas'}</span></span><span class="txt">Adicionar</span></button>`).join('')}</div>` : '<p>Nenhuma equipe criada. Crie em Ministério, na aba Equipes, e ela aparece aqui.</p>', 'Adicionar equipe'); },
  okEquipe(d) { const q = E.equipes.find(x => x.id === d.id); let n = 0; for (const g of q.pessoas) { if (rasc.itens.some(i => i.pessoa === g.id)) continue; n++; const v = !reu(rasc) && g.funcao && rasc.itens.find(i => !i.pessoa && i.funcao === g.funcao); if (v) v.pessoa = g.id; else rasc.itens.push({ funcao: reu(rasc) ? null : g.funcao, pessoa: g.id }); } fecha(); desenha(true); aviso(n ? `${q.nome}: ${n} ${n === 1 ? 'pessoa adicionada' : 'pessoas adicionadas'}` : 'Todos dessa equipe já estão aqui'); },
  addPessoas() { varios = tela.n === 'equipe' ? eqr.pessoas.map(g => g.id) : rasc.itens.map(i => i.pessoa); const l = E.pessoas.filter(p => p.ativo && !varios.includes(p.id)); folha(l.length ? `${bt('marcaTodos', 'Marcar todo mundo', 'txt')}<div id="mp">${l.map(p => `<label class="marca"><input type="checkbox" value="${p.id}">${esc(p.nome)}</label>`).join('')}</div><div style="position:sticky;bottom:-24px;background:var(--fundo);padding:10px 0;display:grid">${bt('okPessoas', 'Adicionar', 'bt')}</div>` : '<p>Todo mundo já está aqui.</p>', 'Adicionar pessoas'); },
  marcaTodos() { const c = $$('#mp input'), v = c.some(x => !x.checked); for (const x of c) x.checked = v; },
  okPessoas() { const l = $$('#mp input:checked').map(c => c.value); if (tela.n === 'equipe') eqr.pessoas.push(...l.map(id => ({ id, funcao: null }))); else rasc.itens.push(...l.map(pessoa => ({ funcao: null, pessoa }))); fecha(); desenha(true); },
  abreEquipe(d) { const q = E.equipes.find(x => x.id === d.id); if (q && !E.pode.escala && !E.pode.membros) return; eqr = q ? structuredClone(q) : { nome: '', pessoas: [] }; ir({ n: 'equipe' }); },
  tirarEq(d) { eqr.pessoas.splice(d.k, 1); desenha(true); },
  async salvarEquipe() { if (!eqr.nome.trim()) return aviso('Dê um nome para a equipe.'); if (!eqr.pessoas.length) return aviso('Adicione pelo menos uma pessoa.'); await rpc('salvar_equipe', { m: E.ministerio.id, q: eqr.id || null, nome_: eqr.nome, lista: eqr.pessoas }); await busca(); eqr = null; history.back(); aviso('Equipe salva'); },
  async apagarEquipe() { const q = eqr; if (!await confirma('Apagar equipe', `${q.nome} some da lista. As pessoas e as escalas já criadas continuam.`, 'Apagar')) return; await rpc('apagar_equipe', { m: E.ministerio.id, q: q.id }); await busca(); eqr = null; history.back(); aviso('Equipe apagada'); },
  tirarR(d) { rasc.itens.splice(d.k, 1); desenha(true); },
  addFuncoes() { folha(`<p class="fraco">Marque as funções desta escala. Para ter duas vagas da mesma função, adicione de novo.</p><div id="mf">${E.funcoes.filter(f => f.ativo).map(f => `<label class="marca"><input type="checkbox" value="${f.id}">${esc(f.nome)}</label>`).join('') || '<p>Cadastre as funções em Ministério.</p>'}</div>${bt('okFuncoes', 'Adicionar', 'bt')}`, 'Funções'); },
  okFuncoes() { for (const c of $$('#mf input:checked')) rasc.itens.push({ funcao: c.value, pessoa: null }); fecha(); desenha(true); },
  copiarDe() { folha(`<div class="lista">${E.escalas.filter(e => !reu(e) && e.itens.length).reverse().slice(0, 20).map(e => `<button class="linha" data-a="okCopia" data-id="${e.id}"><span class="meio"><b>${esc(e.titulo)}</b><span class="fraco peq">${quando(e)}, ${e.itens.length} funções</span></span></button>`).join('')}</div>`, 'Copiar funções de'); },
  okCopia(d) { const e = esca(d.id); rasc.itens = e.itens.map(i => ({ funcao: i.funcao, pessoa: null })); rasc.titulo ||= e.titulo; fecha(); desenha(true); },
  async salvarEscala(d) {
    const r = rasc; if (!r.titulo.trim()) return aviso('Escreva o título.'); if (!r.data) return aviso('Escolha a data.'); if (r.tipo !== 'semanal' && !r.hora) return aviso('Escolha a hora.'); if (d.v === 'publicada' && !reu(r) && r.itens.some(i => !i.funcao)) return aviso('Escolha a função de ' + nome(r.itens.find(i => !i.funcao).pessoa) + ' antes de publicar.'); if (d.v === 'publicada' && reu(r) && !r.itens.length) return aviso('Adicione quem vai participar.');
    if (r.tipo === 'semanal' && (!r.data_fim || r.data_fim < r.data)) return aviso('O fim da semana precisa ser depois do começo.'); if (r.repetir_ate && r.repetir_ate <= r.data) return aviso('A repetição precisa terminar depois da primeira data.');
    const o = r.id && esca(r.id), mesma = o && o.data === r.data && o.hora === r.hora && o.tipo === r.tipo && o.status === 'publicada', c = r.itens.filter(i => i.pessoa && conflito(i.pessoa, r) && !(mesma && o.itens.some(x => x.id === i.id && x.pessoa === i.pessoa))); if (d.v === 'publicada' && c.length && !await confirma('Conferir antes de publicar', c.map(i => `${nome(i.pessoa)}: ${conflito(i.pessoa, r)}`).join('. ') + '.', 'Publicar assim', '')) return;
    const id = await rpc('salvar_escala', { p: { ...r, status: d.v, data_fim: r.tipo === 'semanal' ? r.data_fim : '', hora: r.tipo !== 'semanal' ? r.hora : '', chegada: r.tipo === 'culto' ? r.chegada : '' } });
    rasc = null; const volta = pilha[pilha.length - 1]; await busca(); tela = { n: 'escala', id }; if (volta?.n === 'escala') pilha.pop(); desenha(); aviso(d.v === 'publicada' ? Nt(r) + ' publicada' : 'Rascunho salvo');
  },
  async publicar(d) { const e = esca(d.id); if (!reu(e) && e.itens.some(i => !i.funcao)) return aviso('Toque em Editar e escolha a função de cada pessoa antes de publicar.'); if (reu(e) && !e.itens.length) return aviso('Toque em Editar e adicione os participantes.'); await rpc('salvar_escala', { p: { ...e, status: 'publicada' } }); await atualiza(); aviso(Nt(e) + ' publicada'); },
  escolher(d) { const e = esca(d.e), i = e.itens.find(x => x.id === d.i); abreEscolha(e, d.f, i?.pessoa, async id => { if (!id) return; const c = conflito(id, e); await rpc('escalar', { e: e.id, f: d.f, item: d.i || null, quem: id }); await atualiza(); aviso(c ? 'Escalado, com aviso: ' + c : 'Pessoa escalada'); }); },
  pega(d) { const x = escolha; escolha = null; fecha(); return x.pronto(d.id); },
  async apagarEscala(d) { const e = esca(d.id); if (!await confirma('Apagar ' + NT[e.tipo], `${e.titulo}, ${quando(e)}, sai da lista de todos.`, 'Apagar')) return; await rpc('excluir_escala', { e: d.id }); await busca(); pilha.length ? history.back() : troca({ n: 'escalas' }); aviso(Nt(e) + ' apagada', async () => { await rpc('excluir_escala', { e: d.id, voltar: true }); await atualiza(); }, 'Desfazer'); },
  registrar(d) {
    const R = reu(esca(d.e)), i = esca(d.e).itens.find(x => x.id === d.i), r = tela.reg = { just: !!i.justificada, avis: !!i.avisou, e: d.e, i: d.i, sit: i.situacao || 'presente', subst: i.substituto, freal: R ? null : i.funcao_real || i.funcao, nota: i.nota || '' };
    const pinta = () => { folha(`<p><b>${esc(nome(i.pessoa))}</b>${R ? '' : ', ' + esc(fun(i.funcao))}</p><div class="seg">${(R ? [['presente', 'Veio'], ['faltou', 'Faltou']] : [['presente', 'Serviu'], ['faltou', 'Faltou'], ['substituido', 'Trocou']]).map(([v, t]) => `<button data-a="regSit" data-v="${v}" aria-pressed="${r.sit === v}">${t}</button>`).join('')}</div>
      ${r.sit !== 'presente' ? `<div>${r.sit === 'faltou' ? `<label class="marca"><input type="checkbox" data-gc="just" ${r.just ? 'checked' : ''}>Falta justificada</label>` : ''}<label class="marca"><input type="checkbox" data-gc="avis" ${r.avis ? 'checked' : ''}>Avisou antes</label></div>` : ''}
      ${r.sit !== 'presente' && !R ? `<div class="campo">${r.sit === 'faltou' ? 'Alguém cobriu? (opcional)' : 'Quem entrou no lugar'}${bt('regSubst', r.subst ? esc(nome(r.subst)) + ' (mudar)' : 'Escolher pessoa', 'bt trac')}</div>` : ''}
      ${R || r.sit === 'faltou' && !r.subst ? '' : `<label class="campo">Função em que ${r.sit === 'presente' ? 'serviu' : 'a pessoa serviu'}<select data-g="freal">${E.funcoes.filter(f => f.ativo || f.id === r.freal).map(f => `<option value="${f.id}" ${f.id === r.freal ? 'selected' : ''}>${esc(f.nome)}</option>`).join('')}</select></label>`}
      <label class="campo">${r.sit === 'presente' ? 'Observação' : 'Descrição ou motivo'} (opcional, só a coordenação vê)<input data-g="nota" value="${esc(r.nota)}" maxlength="300" autocomplete="off"></label><div class="botoes">${i.situacao ? bt('regLimpa', 'Limpar registro', 'bt dois') : ''}${bt('regSalva', 'Salvar', 'bt')}</div>`, 'Registrar'); };
    r.pinta = pinta; pinta();
  },
  regSit(d) { tela.reg.sit = d.v; if (d.v === 'presente') tela.reg.subst = null; tela.reg.pinta(); },
  regSubst() { const r = tela.reg; abreEscolha(esca(r.e), null, r.subst, id => { r.subst = id; r.pinta(); }, true); },
  async regSalva() { const r = tela.reg; if (r.sit === 'substituido' && !r.subst) return aviso(ERROS.falta_substituto); await rpc('registrar', { item: r.i, sit: r.sit, subst: r.subst, freal: r.sit === 'faltou' && !r.subst ? null : r.freal, obs: r.nota, just: r.sit === 'faltou' ? !!r.just : null, avis: r.sit === 'presente' ? null : !!r.avis }); fecha(); await atualiza(); aviso('Registrado'); },
  async regLimpa() { await rpc('registrar', { item: tela.reg.i, sit: null, subst: null, freal: null, obs: '' }); fecha(); await atualiza(); aviso('Registro limpo'); },
  async todosPresentes(d) { await rpc('registrar_todos', { e: d.id }); await atualiza(); aviso('Presenças registradas'); },
  async historico(d) { const l = await rpc('historico_escala', { e: d.id }); folha(`<div class="lista">${l.map(x => `<div class="linha"><span class="meio"><b>${esc(x.texto)}</b><span class="fraco peq">${esc(x.quem === 'vaga aberta' ? 'Pessoa removida' : x.quem)}, ${x.em}</span></span></div>`).join('') || '<p>Sem mudanças.</p>'}</div>`, 'Histórico'); },
  async avisar(d) {
    const e = esca(d.id), ids = [...new Set(e.itens.map(serve).filter(Boolean))].filter(p => !d.so || !e.vistos[p]), ls = Object.fromEntries(await Promise.all(ids.map(async p => [p, urlLink(await rpc('link_pessoal', { m: E.ministerio.id, v: p }))])));
    folha(`${d.so ? '' : `<a class="bt" target="_blank" rel="noopener" href="${wa('', msgGrupo(e))}">Enviar a ${NT[e.tipo]} no grupo</a><h2>Uma por uma</h2>`}<p class="fraco peq">Toque no nome e a conversa abre com a mensagem pronta e o link pessoal.</p><div class="lista">${ids.map(p => pes(p)?.whatsapp ? `<a class="linha" style="color:inherit;text-decoration:none" target="_blank" rel="noopener" data-a="abriu" href="${wa(pes(p).whatsapp, msgPessoa(e, p, ls[p]))}">${foto(p)}<span class="meio"><b>${esc(nome(p))}</b></span><span class="txt">Enviar</span></a>` : `<div class="linha">${foto(p)}<span class="meio"><b>${esc(nome(p))}</b><span class="fraco peq">Sem WhatsApp cadastrado</span></span></div>`).join('')}</div>`, d.so ? 'Quem ainda não abriu' : 'Avisar no WhatsApp');
  },
  abriu(d, el) { ($('.txt', el) || el).textContent = 'Aberto'; },
  agenda(d) { const e = esca(d.id), [a, b] = agendaDatas(e), det = [reu(e) ? '' : 'Função: ' + minhas(e).map(i => fun(i.funcao)).join(', '), e.obs].filter(Boolean).join('\n'), t = e.titulo + ' - ' + E.ministerio.nome;
    const x = s => s.replace(/([\\;,])/g, '\\$1').replace(/\n/g, '\\n'), dt = e.tipo === 'semanal' ? ';VALUE=DATE' : '';
    const ics = ['BEGIN:VCALENDAR', 'VERSION:2.0', 'PRODID:-//NIBGC//Escalas//PT', 'BEGIN:VEVENT', 'UID:' + e.id + '@escalas-nibgc', 'DTSTAMP:' + new Date().toISOString().replace(/[-:]|\.\d+/g, ''), `DTSTART${dt}:${a}`, `DTEND${dt}:${b}`, 'SUMMARY:' + x(t), 'DESCRIPTION:' + x(det), 'BEGIN:VALARM', 'TRIGGER:-P1D', 'ACTION:DISPLAY', 'DESCRIPTION:' + x(t), 'END:VALARM', 'END:VEVENT', 'END:VCALENDAR'].join('\r\n');
    folha(`<a class="bt" target="_blank" rel="noopener" href="https://calendar.google.com/calendar/render?action=TEMPLATE&text=${encodeURIComponent(t)}&dates=${a}/${b}&details=${encodeURIComponent(det)}">Google Agenda</a><a class="bt dois" download="escala.ics" href="${URL.createObjectURL(new Blob([ics], { type: 'text/calendar' }))}">Agenda do iPhone ou outra</a><p class="fraco peq">Se a escala mudar depois, a sua agenda não muda sozinha.</p>`, 'Pôr na agenda'); },
  novaInd(d) { const x = d.d || E.hoje; folha(`<form id="fi" style="display:contents">${E.pode.escala ? `<label class="campo">Pessoa<select name="pessoa"><option value="${E.eu.id}">Eu</option>${E.pessoas.filter(p => p.id !== E.eu.id).map(p => `<option value="${p.id}">${esc(p.nome)}</option>`).join('')}</select></label>` : ''}<div class="dupla"><label class="campo">Começa<input type="date" name="inicio" value="${x}"></label><label class="campo">Termina<input type="date" name="fim" value="${x}"></label></div><label class="campo">Período<select name="periodo"><option value="dia">Dia inteiro</option><option value="manha">Manhã</option><option value="tarde">Tarde</option><option value="noite">Noite, a partir das 18h</option></select></label><label class="marca"><input type="checkbox" name="toda_semana">Só neste dia da semana, até a data final</label><label class="campo">Motivo (opcional, só a liderança vê)<input name="motivo" maxlength="200" autocomplete="off"></label></form>${bt('okInd', 'Salvar', 'bt')}`, 'Não posso servir'); },
  diaInd(d) { const l = E.indisponibilidades.filter(i => bate(i, d.d) && (E.pode.escala && tela.f !== 'eu' || i.pessoa === E.eu.id)); if (!l.length) return A.novaInd(d); folha(`<div class="lista">${l.map(i => `<div class="linha"><span class="meio"><b>${esc(nome(i.pessoa))}</b><span class="peq">${txtInd(i)}</span>${i.motivo ? `<br><span class="fraco peq">${esc(i.motivo)}</span>` : ''}</span></div>`).join('')}</div>${bt('novaInd', 'Marcar mais uma', 'bt dois', { d: d.d })}`, longo(d.d)); },
  async okInd() { const f = new FormData($('#fi')), p = Object.fromEntries(f); p.toda_semana = !!p.toda_semana; p.pessoa ||= E.eu.id; if (!p.inicio || !p.fim) return aviso('Escolha as datas.'); if (p.fim < p.inicio) return aviso('O fim precisa ser depois do começo.'); if (p.toda_semana && p.fim < soma(p.inicio, 7)) return aviso('Para repetir, a data final precisa ser pelo menos uma semana depois.'); if (p.fim > soma(p.inicio, 400)) return aviso('Marque no máximo um ano por vez.');
    const e = E.escalas.find(e => !passou(e) && e.itens.some(i => serve(i) === p.pessoa) && e.tipo !== 'semanal' && bate({ ...p }, e.data) && (p.periodo === 'dia' || p.periodo === periodoDe(e.hora)));
    await rpc('salvar_indisponibilidade', { t: link, p }); fecha(); await atualiza(); aviso(e ? `Salvo. Atenção: há escala nesse dia (${e.titulo}). Combine um substituto e avise a coordenação.` : 'Indisponibilidade salva'); },
  async apagarInd(d) { await rpc('apagar_indisponibilidade', { t: link, v: d.id }); await atualiza(); aviso('Apagado'); },
  editarFuncao(d) { const f = E.funcoes.find(x => x.id === d.id); folha(`<label class="campo">Nome da função<input id="nf" value="${esc(f?.nome)}" maxlength="60" autocomplete="off"></label>${f ? `<label class="marca"><input type="checkbox" id="af" ${f.ativo ? 'checked' : ''}>Em uso</label>` : ''}${bt('okFuncao', 'Salvar', 'bt', { id: d.id || '' })}`, f ? 'Editar função' : 'Nova função'); },
  async okFuncao(d) { const n = $('#nf').value.trim(); if (!n) return aviso('Escreva o nome.'); await rpc('salvar_funcao', { m: E.ministerio.id, f: d.id || null, nome_: n, ativo_: $('#af')?.checked ?? true }); fecha(); await atualiza(); },
  async subir(d) { const l = E.funcoes.map(f => f.id), k = +d.k;[l[k - 1], l[k]] = [l[k], l[k - 1]]; await rpc('ordenar_funcoes', { m: E.ministerio.id, ids: l }); await atualiza(); },
  async salvarPessoa() { const f = new FormData($('#fp')), n = f.get('nome').trim(), w = f.get('whatsapp').replace(/\D/g, ''), a = f.get('aniv').trim(), m = a.match(/^(\d{1,2})\/?(\d{2})$/); if (n.length < 2) return aviso('Escreva o nome.'); if (w && (w.length < 10 || w.length > 13)) return aviso('Confira o WhatsApp: DDD e número.'); if (a && (!m || !dataOk(+m[1], +m[2]))) return aviso('Aniversário no formato dia/mês, como 05/09.');
    const novo = !tela.id; await rpc('salvar_pessoa', { m: E.ministerio.id, p: { id: tela.id || null, nome: n, whatsapp: w, dia: m ? m[1] : '', mes: m ? m[2] : '', funcoes: f.getAll('f') } }); await busca(); novo ? history.back() : desenha(true); aviso('Salvo'); },
  perfil(d) { tela.perfil = d.v; tela.perms = { lider: { escala: 1, registrar: 1, membros: 1, permissoes: 1 }, coordenador: { escala: 1, registrar: 1 }, membro: {} }[d.v]; desenha(true); },
  async salvarPerms() { const p = pes(tela.id), q = Object.fromEntries($$('#perms input').map(i => [i.name, i.checked])); await rpc('salvar_perfil', { m: E.ministerio.id, v: p.id, perfil_: tela.perfil || p.perfil, perms: q }); delete tela.perfil; delete tela.perms; await atualiza(); aviso('Permissões salvas'); },
  async linkPessoa(d) { const l = urlLink(await rpc('link_pessoal', { m: E.ministerio.id, v: d.id })), p = pes(d.id); mostraLink('Link pessoal', p, l, `Olá, ${p.nome.split(' ')[0]}! Este é o seu link pessoal para ver suas escalas do ${E.ministerio.nome} e marcar os dias em que não pode servir:\n${l}\n\nNão passe este link para outras pessoas.`, bt('novoLink', 'Trocar o link (o antigo para de funcionar)', 'txt', { id: d.id })); },
  async novoLink(d) { if (!await confirma('Trocar o link', 'O link antigo desta pessoa para de funcionar na hora.', 'Trocar')) return; await rpc('link_pessoal', { m: E.ministerio.id, v: d.id, novo: true }); return A.linkPessoa(d); },
  async convite(d) { const l = BASE + '#convite=' + await rpc('criar_convite', { m: E.ministerio.id, v: d.id }), p = pes(d.id); mostraLink('Convite de acesso', p, l, msgConvite(p, l), '<p class="fraco peq">Vale 7 dias e só funciona uma vez.</p>'); },
  copiar(d) { return copia(d.t); },
  convites() { folha(`<p class="fraco">Estas pessoas têm permissão, mas ainda não criaram a senha. Toque em Preparar e depois em Enviar. Um convite novo cancela o anterior.</p><div class="lista">${semSenha().map(p => `<div class="linha">${foto(p.id)}<span class="meio"><b>${esc(p.nome)}</b></span>${bt('prepara', 'Preparar', 'txt', { id: p.id })}</div>`).join('')}</div>`, 'Convites de acesso'); },
  async prepara(d, el) { const p = pes(d.id), l = BASE + '#convite=' + await rpc('criar_convite', { m: E.ministerio.id, v: d.id }), m = msgConvite(p, l); el.outerHTML = p.whatsapp ? `<a class="txt" data-a="abriu" target="_blank" rel="noopener" href="${wa(p.whatsapp, m)}">Enviar</a>` : bt('copiar', 'Copiar', 'txt', { t: m }); },
  async removerPessoa(d) { if (!await confirma('Remover e apagar dados', `${nome(d.id)} sai do ministério, e nome, telefone e aniversário são apagados. Não dá para desfazer.`, 'Remover')) return; await rpc('remover_pessoa', { m: E.ministerio.id, v: d.id }); await busca(); history.back(); aviso('Dados apagados'); },
  preverLista() { tela.txt = $('#lista').value; const l = leLista(tela.txt); if (!l.length) return aviso('Cole pelo menos um nome.'); tela.lista = l; desenha(); }, refazLista() { tela.lista = null; desenha(); },
  async gravaLista() { const n = await rpc('importar_pessoas', { m: E.ministerio.id, lista: tela.lista.filter(x => x.ok).map(x => ({ nome: x.nome, whatsapp: x.whatsapp || '', dia: x.dia || '', mes: x.mes || '' })) }); await busca(); history.back(); aviso(`${n} pessoas cadastradas`); },
  exportar() { folha(`<p>São duas planilhas. Guarde em lugar seguro, porque têm telefones.</p>${bt('expPessoas', 'Baixar pessoas', 'bt')}${bt('expEscalas', 'Baixar escalas', 'bt dois')}`, 'Baixar tudo'); },
  expPessoas() { planilha(`pessoas-${E.hoje}.csv`, [['Nome', 'Aniversário', 'WhatsApp', 'Perfil', 'Funções'], ...E.pessoas.map(p => [p.nome, p.dia ? p.dia + '/' + p.mes : '', p.whatsapp, p.perfil, p.funcoes.map(fun).join(', ')])]); },
  expEscalas() { planilha(`escalas-${E.hoje}.csv`, [['Data', 'Hora', 'Escala', 'Situação da escala', 'Função', 'Escalado', 'Registro', 'Substituto', 'Função em que serviu', 'Observação', 'Tipo', 'Falta justificada', 'Avisou antes', 'Viu no app em'], ...E.escalas.flatMap(e => e.itens.map(i => [e.data, e.hora, e.titulo, e.status, reu(e) ? '' : fun(i.funcao), i.pessoa ? nome(i.pessoa) : 'vaga aberta', i.situacao, i.substituto ? nome(i.substituto) : '', i.funcao_real ? fun(i.funcao_real) : '', i.nota, reu(e) ? 'Reunião' : 'Escala', i.situacao === 'faltou' ? i.justificada ? 'sim' : 'não' : '', ['faltou', 'substituido'].includes(i.situacao) ? i.avisou ? 'sim' : 'não' : '', e.vistos[serve(i)] || '']))]); },
  tema(d) { guarda.set('esc_tema', d.v || null); tema(); desenha(true); },
  async pedirExclusao() { if (await confirma('Excluir meus dados', 'A liderança recebe o pedido e apaga seu nome, telefone, aniversário e indisponibilidades.', 'Pedir exclusão')) await A.dados({ v: 'excluir' }); },
  async dados(d) { await rpc('meus_dados', { t: link, acao: d.v }); await atualiza(); }, async aceito() { await rpc('meus_dados', { t: link, acao: 'termo' }); fecha(); await atualiza(); },
  async sair() { if (await confirma('Sair', E.com_login ? 'Para voltar, use seu e-mail e senha.' : 'Para voltar, abra de novo o link que a liderança enviou.', 'Sair')) { await soltaPush(); sair(); } },
  async entrar() { await entrarCom({ email: $('#em').value.trim(), password: $('#se').value }, 'password'); await abre(); },
  async criarAcesso() { const em = $('#em').value.trim(), se = $('#se').value; if (!/^\S+@\S+\.\S+$/.test(em)) return aviso('Confira o e-mail.'); if (se.length < 8) return aviso('A senha precisa de pelo menos 8 caracteres.'); if (se !== $('#s2').value) return aviso('As duas senhas estão diferentes.');
    const r = await srvConvite({ acao: 'criar', email: em, senha: se }); if (r.erro) return aviso(r.erro); guarda.set('esc_link', null); link = null; history.replaceState(null, '', BASE); await entrarCom({ email: em, password: se }, 'password'); await abre(); }
};
function mostraLink(t, p, l, msg, extra) { folha(`${p.whatsapp ? `<a class="bt" target="_blank" rel="noopener" href="${wa(p.whatsapp, msg)}">Enviar no WhatsApp</a>` : '<p class="fraco">Sem WhatsApp cadastrado. Copie e envie como preferir.</p>'}${bt('copiar', 'Copiar mensagem', 'bt dois', { t: msg })}<p class="peq obs" style="user-select:all">${esc(l)}</p>${extra}`, t); }
let tokenConvite = null; const srvConvite = async c => (await pede('/functions/v1/convite', { method: 'POST', headers: { apikey: CFG.chave, 'Content-Type': 'application/json' }, body: JSON.stringify({ t: tokenConvite, ...c }) })).j || { erro: 'Não deu certo. Tente de novo.' };

let ocupado = false; const emCurso = new Set();
document.addEventListener('click', async ev => {
  if (ev.target.classList.contains('fundo')) return fecha();
  const el = ev.target.closest('[data-a]'); if (!el || !A[el.dataset.a]) return;
  if (ocupado || emCurso.has(el.dataset.a)) return; const p = A[el.dataset.a](el.dataset, el); if (!p?.then) return;
  if (['removerPessoa', 'apagarEscala', 'sair', 'pedirExclusao', 'novoLink', 'salvarEscala', 'apagarEquipe', 'desligarAvisos'].includes(el.dataset.a)) { emCurso.add(el.dataset.a); p.catch(e => aviso(e.message)).finally(() => emCurso.delete(el.dataset.a)); return; }
  ocupado = true; el.disabled = true; try { await p; } catch (e) { aviso(e.message); if (e.cod === 'login' && E) porta('login'); } finally { ocupado = false; if (el.isConnected) el.disabled = false; }
});
document.addEventListener('submit', e => { e.preventDefault(); $('[data-envia]')?.click(); });
document.addEventListener('input', e => { const t = e.target, d = t.dataset; if ('r' in d && rasc) rasc[d.r] = t.value; if ('g' in d) tela.reg[d.g] = t.value; if ('eq' in d) eqr.nome = t.value; if ('qe' in d) listaEscolha(t.value); if ('q' in d) { tela.q = t.value; const p = t.selectionStart; desenha(true); const n = $('[data-q]'); n.focus(); n.setSelectionRange(p, p); } });
document.addEventListener('change', e => { const c = e.target.dataset.c, D = e.target.dataset; if (D.gc) tela.reg[D.gc] = e.target.checked; if ('ef' in D) eqr.pessoas[D.ef].funcao = e.target.value || null; if (['per', 'comp', 'eqp', 'jus', 'avi'].includes(c)) { const y = rola().scrollTop; troca({ ...tela, [c]: e.target.value }); rola().scrollTop = y; } if (c === 'so') troca({ ...tela, so: e.target.checked, quem: '' }); if (c === 'semAv') { tela.semAv = e.target.checked; desenha(true); } if (c === 'quem') troca({ ...tela, quem: e.target.value, so: false }); if (c === 'todas') { tela.todas = e.target.checked; desenha(true); } if (c === 'repPes') rasc.repetir_pessoas = e.target.checked; if (rasc && ['data', 'hora', 'repetir_ate'].includes(e.target.dataset.r)) setTimeout(() => { if (!/INPUT|TEXTAREA/.test(document.activeElement?.tagName) || e.target.dataset.r === 'repetir_ate') desenha(true); }, 0); });

/* ---------- entrada ---------- */
function tema() { const t = guarda.get('esc_tema'); t ? document.documentElement.dataset.tema = t : delete document.documentElement.dataset.tema; }
function sair(mudo) { visao = false; sessao = null; link = null; E = null; ['esc_sessao', 'esc_link', 'esc_min'].forEach(k => guarda.set(k, null)); minId = null; pilha = []; tela = { n: 'inicio' }; history.replaceState(null, '', BASE); porta(mudo ? 'login' : ''); }
function porta(m) {
  if (folhaAberta) fecha(); E = null;
  $('#app').innerHTML = `<div class="porta"><img src="simbolo.png" alt="Símbolo da NIB Grande Circular"><h1>Escalas NIBGC</h1>${m === 'sem_acesso' ? '<div class="cartao at">Este acesso não vale mais. Peça um novo link à liderança.</div>' : ''}<p class="fraco">É membro? Abra o link pessoal que a liderança enviou no WhatsApp.</p><form style="display:contents"><h2>Entrada da liderança</h2><label class="campo">E-mail<input id="em" type="email" autocomplete="username"></label><label class="campo">Senha<input id="se" type="password" autocomplete="current-password"></label><button class="bt" type="button" data-envia data-a="entrar">Entrar</button><button hidden></button></form><p class="fraco peq">Esqueceu a senha? Peça a outro líder um novo convite.</p></div>`;
}
async function telaConvite() {
  const r = await srvConvite({ acao: 'ver' }).catch(e => ({ erro: e.message }));
  $('#app').innerHTML = `<div class="porta"><img src="simbolo.png" alt="Símbolo da NIB Grande Circular">${r.erro ? `<h1>Convite</h1><div class="cartao at">${esc(r.erro)}</div>` : `<h1>Olá, ${esc(r.nome.split(' ')[0])}</h1><p class="fraco">Crie seu acesso para ajudar nas escalas.</p><form style="display:contents"><label class="campo">Seu e-mail<input id="em" type="email" autocomplete="username"></label><label class="campo">Crie uma senha, com 8 caracteres ou mais<input id="se" type="password" autocomplete="new-password"></label><label class="campo">Repita a senha<input id="s2" type="password" autocomplete="new-password"></label><button class="bt" type="button" data-envia data-a="criarAcesso">Criar acesso</button><button hidden></button></form>`}</div>`;
}
async function abre() {
  await busca(); tela = { n: 'inicio' }; pilha = []; desenha(); confereAvisos();
  if (link && !sessao && !location.hash) history.replaceState(null, '', BASE + '#p=' + link); // o ícone da tela de início do iPhone guarda este endereço
  if (!E.eu.termo) { folha(`<p>${TERMO}</p><p>Você pode pedir a exclusão quando quiser, em Configurações.</p>${bt('aceito', 'Entendi e concordo', 'bt')}`, 'Seus dados neste app'); }
}
async function inicio() {
  tema(); const hs = new URLSearchParams(location.hash.slice(1));
  if (hs.get('convite')) { tokenConvite = hs.get('convite'); return telaConvite(); }
  if (hs.get('p')) { link = hs.get('p'); guarda.set('esc_link', link); } else link = guarda.get('esc_link');
  if (!sessao && !link) return porta();
  try { await abre(); } catch (e) { if (e.cod === 'rede') { $('#app').innerHTML = `<div class="porta"><h1>Sem internet</h1><p>${esc(e.message)}</p><button class="bt" onclick="location.reload()">Tentar de novo</button></div>`; } else if (sessao && link && e.cod === 'login') { sessao = null; inicio(); } else porta(e.cod); }
}
addEventListener('hashchange', () => { if (/#(p|convite)=/.test(location.hash)) location.reload(); });
document.addEventListener('visibilitychange', () => { if (!document.hidden && E) atualiza(true); });
setInterval(() => { if (!document.hidden && E) atualiza(true); }, 20000);
inicio();
