/* Calendário do Departamento Infantil no Google Agenda.
   Lê os compromissos do sistema a cada 15 minutos, põe numa agenda só do departamento e compartilha com a equipe, só para ver.
   Para ligar: escolha a função "ligar", toque em Executar e em Permitir. É uma vez só. */
var ENDERECO = 'https://leqmhjtpenotmabzztfs.supabase.co/functions/v1/agenda', NOME = 'Departamento Infantil', FUSO = 'America/Manaus';

function ligar() {
  ScriptApp.getProjectTriggers().forEach(function (t) { ScriptApp.deleteTrigger(t); });
  ScriptApp.newTrigger('sincronizar').timeBased().everyMinutes(15).create();
  sincronizar();
}

function criarChave() {
  var p = PropertiesService.getScriptProperties();
  if (!p.getProperty('chave')) p.setProperty('chave', (Utilities.getUuid() + Utilities.getUuid()).replace(/-/g, ''));
  Logger.log('MARCA ' + Utilities.computeDigest(Utilities.DigestAlgorithm.SHA_256, p.getProperty('chave')).map(function (b) { return ('0' + ((b + 256) % 256).toString(16)).slice(-2); }).join('')); // não é a chave, é só a marca dela
}

function sincronizar() {
  var trava = LockService.getScriptLock(); if (!trava.tryLock(1000)) return;
  try {
    var cal = agenda_(), r = pede_('ler'), feitos = [], erro = '';
    r.eventos.forEach(function (e) { try { umEvento_(cal, e); feitos.push({ id: e.id, mudou: e.mudou }); } catch (x) { erro = e.titulo + ': ' + x.message; } });
    pede_('fim', { cal: cal, eventos: feitos, gente: gente_(cal, r.gente), erro: erro });
    Logger.log(feitos.length + ' compromissos enviados.' + (erro ? ' Erro: ' + erro : ''));
  } catch (x) { try { pede_('fim', { erro: x.message }); } catch (y) { } throw x; } finally { trava.releaseLock(); }
}

function agenda_() {
  var p = PropertiesService.getScriptProperties(), id = p.getProperty('agenda');
  if (id) { try { return Calendar.Calendars.get(id).id; } catch (e) { if (!/not found/i.test(e.message)) throw e; } }
  id = Calendar.Calendars.insert({ summary: NOME, description: 'Compromissos do Departamento Infantil. Quem muda é a secretaria, pelo sistema.', timeZone: FUSO }).id; p.setProperty('agenda', id); return id;
}

function umEvento_(cal, e) {
  var id = e.id.replace(/-/g, '');
  if (e.tira) { try { Calendar.Events.remove(cal, id); } catch (x) { if (!/not found|deleted|gone/i.test(x.message)) throw x; } return; }
  var fimDia = function (d) { var t = new Date(d + 'T12:00:00Z'); t.setUTCDate(t.getUTCDate() + 1); return t.toISOString().slice(0, 10); };
  var umaHora = function (h) { var m = Math.min(+h.slice(0, 2) * 60 + +h.slice(3) + 60, 1439); return ('0' + Math.floor(m / 60)).slice(-2) + ':' + ('0' + m % 60).slice(-2); };
  var o = { id: id, status: 'confirmed', summary: e.titulo, location: e.local || '', description: e.obs || '' };
  if (e.h_ini) { o.start = { dateTime: e.ini + 'T' + e.h_ini + ':00', timeZone: FUSO }; o.end = { dateTime: e.fim + 'T' + (e.h_fim || umaHora(e.h_ini)) + ':00', timeZone: FUSO }; }
  else { o.start = { date: e.ini }; o.end = { date: fimDia(e.fim) }; }
  try { Calendar.Events.update(o, cal, id); } catch (x) { if (!/not found/i.test(x.message)) throw x; Calendar.Events.insert(o, cal); }
}

/* convida quem entrou na equipe e tira quem saiu; ninguém além da secretaria muda a agenda */
function gente_(cal, emails) {
  var eu = Session.getEffectiveUser().getEmail().toLowerCase(), tem = {}, pg = null, o = [];
  do { var l = Calendar.Acl.list(cal, pg ? { pageToken: pg } : {}); (l.items || []).forEach(function (r) { if (r.scope.type === 'user' && r.role === 'reader') tem[r.scope.value.toLowerCase()] = r.id; }); pg = l.nextPageToken; } while (pg);
  emails.filter(function (m) { return m !== eu; }).forEach(function (m) {
    if (tem[m]) { delete tem[m]; o.push({ email: m }); return; }
    try { Calendar.Acl.insert({ role: 'reader', scope: { type: 'user', value: m } }, cal, { sendNotifications: true }); o.push({ email: m }); } catch (x) { o.push({ email: m, erro: 'O Google não aceitou este e-mail.' }); } });
  Object.keys(tem).forEach(function (m) { Calendar.Acl.remove(cal, tem[m]); }); return o;
}

function pede_(acao, d) {
  var r = UrlFetchApp.fetch(ENDERECO, { method: 'post', contentType: 'application/json', payload: JSON.stringify({ acao: acao, d: d, chave: PropertiesService.getScriptProperties().getProperty('chave') }), muteHttpExceptions: true }), j; try { j = JSON.parse(r.getContentText()); } catch (e) { j = {}; }
  if (r.getResponseCode() !== 200 || j.erro) throw new Error((j.erro || 'O sistema não respondeu') + ' (' + acao + ')'); return j;
}
