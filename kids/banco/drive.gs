/* Backup do Departamento Infantil. Roda sozinho todo dia, de madrugada.
   Pastas: Departamento Infantil / Meditações / (uma por sala) e Departamento Infantil / Backup / Diário, Mensal, Fotos.
   Os arquivos de backup têm senha. Para abrir: sistema > Início > Backup > Abrir uma cópia. */
var ENDERECO = 'https://leqmhjtpenotmabzztfs.supabase.co/functions/v1/backup';

function instalar() {
  var p = PropertiesService.getScriptProperties();
  if (!p.getProperty('chave')) p.setProperty('chave', (Utilities.getUuid() + Utilities.getUuid()).replace(/-/g, ''));
  ScriptApp.getProjectTriggers().forEach(function (t) { ScriptApp.deleteTrigger(t); });
  ScriptApp.newTrigger('backup').timeBased().everyDays(1).atHour(3).inTimezone('America/Manaus').create();
  pasta_(['Backup', 'Diário']); pasta_(['Backup', 'Mensal']); pasta_(['Backup', 'Fotos']);
  ['Nova Baby', 'Sala verde', 'Sala azul', 'Sala amarela', 'Sala vermelha', 'Sala laranja'].forEach(function (s) { pasta_(['Meditações', s]); });
  var m = Utilities.computeDigest(Utilities.DigestAlgorithm.SHA_256, p.getProperty('chave')).map(function (b) { return ('0' + ((b + 256) % 256).toString(16)).slice(-2); }).join('');
  Logger.log('MARCA ' + m); // não é a chave, é só a marca dela
}

function backup() {
  var trava = LockService.getScriptLock(); if (!trava.tryLock(1000)) return;
  try {
    var hoje = Utilities.formatDate(new Date(), 'America/Manaus', 'yyyy-MM-dd'), r = pede_('dados'), nome = hoje + ' Departamento Infantil.copia';
    var bytes = Utilities.base64Decode(r.arquivo); if (bytes.length !== r.tamanho || r.tamanho < 200) throw new Error('A cópia veio incompleta.');
    guarda_(pasta_(['Backup', 'Diário']), nome, bytes); if (hoje.slice(8) === '01' || !tem_(pasta_(['Backup', 'Mensal']), hoje.slice(0, 7))) guarda_(pasta_(['Backup', 'Mensal']), nome, bytes);
    sobra_(pasta_(['Backup', 'Diário']), 30); sobra_(pasta_(['Backup', 'Mensal']), 12);
    fotos_(); meditacoes_(); pede_('limpar'); pede_('fim', { tamanho: r.tamanho }); Logger.log('Backup certo: ' + nome);
  } finally { trava.releaseLock(); }
}

function fotos_() {
  var p = PropertiesService.getScriptProperties(), f = pasta_(['Backup', 'Fotos']), r;
  for (var i = 0; i < 40; i++) { r = pede_('fotos', { depois: p.getProperty('foto_em') || undefined, dono: p.getProperty('foto_dono') || undefined }); if (!r.fotos.length) break;
    r.fotos.forEach(function (x) { guarda_(f, x.dono + '.copia', Utilities.base64Decode(x.arquivo)); p.setProperties({ foto_em: x.em, foto_dono: x.dono }); }); }
  var ids = {}; r.ids.forEach(function (x) { ids[x + '.copia'] = 1; }); // foto apagada no sistema some daqui também
  for (var it = f.getFiles(); it.hasNext();) { var a = it.next(); if (!ids[a.getName()]) a.setTrashed(true); }
}

function meditacoes_() {
  for (var i = 0; i < 10; i++) { var l = pede_('meditacoes').lista, feitas = []; if (!l.length) return;
    l.forEach(function (m) { if (!m.url) return; var b = UrlFetchApp.fetch(m.url).getBlob(); guarda_(pasta_(['Meditações', m.sala]), m.semana + ' ' + m.sala + '.' + m.arquivo.split('.').pop(), b.getBytes(), b.getContentType()); feitas.push(m.id); });
    if (!feitas.length) return; pede_('copiei', { ids: feitas }); }
}

function pede_(acao, mais) {
  var o = mais || {}; o.acao = acao; o.chave = PropertiesService.getScriptProperties().getProperty('chave');
  var r = UrlFetchApp.fetch(ENDERECO, { method: 'post', contentType: 'application/json', payload: JSON.stringify(o), muteHttpExceptions: true }), j; try { j = JSON.parse(r.getContentText()); } catch (e) { j = {}; }
  if (r.getResponseCode() !== 200 || j.erro) throw new Error((j.erro || 'O sistema não respondeu') + ' (' + acao + ')'); return j;
}
function pasta_(nomes) { var p = PropertiesService.getScriptProperties(), caminho = '', f = null; ['Departamento Infantil'].concat(nomes).forEach(function (n) { caminho += '/' + n; var id = p.getProperty('pasta ' + caminho), g = null; if (id) { try { g = DriveApp.getFolderById(id); if (g.isTrashed()) g = null; } catch (e) { g = null; } }
  if (!g) { g = f ? f.createFolder(n) : DriveApp.createFolder(n); p.setProperty('pasta ' + caminho, g.getId()); } f = g; }); return f; }
function guarda_(f, nome, bytes, tipo) { var velhos = [], it = f.getFilesByName(nome); while (it.hasNext()) velhos.push(it.next()); f.createFile(Utilities.newBlob(bytes, tipo || 'application/octet-stream', nome)); velhos.forEach(function (a) { a.setTrashed(true); }); }
function tem_(f, inicio) { for (var it = f.getFiles(); it.hasNext();) if (it.next().getName().indexOf(inicio) === 0) return true; return false; }
function sobra_(f, n) { var l = [], it = f.getFiles(); while (it.hasNext()) l.push(it.next()); l.sort(function (a, b) { return a.getName() < b.getName() ? 1 : -1; }).slice(n).forEach(function (a) { a.setTrashed(true); }); }
