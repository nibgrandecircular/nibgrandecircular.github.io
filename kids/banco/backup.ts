// Backup diário: só responde a quem tem a chave do script do Google (aqui fica só a marca dela, no banco).
// Segredo da função: BACKUP_SENHA, a senha que abre as cópias. Nunca escrever aqui.
import { createClient } from "npm:@supabase/supabase-js@2";
const chave = (): string => { try { const k = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") ?? "{}"); if (k.default) return k.default; } catch { /* usa a antiga */ } return Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!; };
const diz = (o: unknown, status = 200) => new Response(JSON.stringify(o), { status, headers: { "Content-Type": "application/json", "Cache-Control": "no-store" } });
const b64 = (b: Uint8Array) => { let s = ""; for (let i = 0; i < b.length; i += 32768) s += String.fromCharCode(...b.subarray(i, i + 32768)); return btoa(s); };
// formato: "DI1!" + sal (16) + iv (12) + conteúdo (gzip, AES-GCM 256, PBKDF2-SHA256 com 210 mil voltas)
let guardada: { sal: Uint8Array; k: CryptoKey } | null = null;
const cifra = async (senha: string, texto: string | ReadableStream<Uint8Array>) => {
  if (!guardada) { const sal = crypto.getRandomValues(new Uint8Array(16)), m = await crypto.subtle.importKey("raw", new TextEncoder().encode(senha), "PBKDF2", false, ["deriveKey"]); guardada = { sal, k: await crypto.subtle.deriveKey({ name: "PBKDF2", hash: "SHA-256", salt: sal, iterations: 210000 }, m, { name: "AES-GCM", length: 256 }, false, ["encrypt"]) }; }
  const z = new Uint8Array(await new Response((typeof texto === "string" ? new Blob([texto]).stream() : texto).pipeThrough(new CompressionStream("gzip"))).arrayBuffer()), iv = crypto.getRandomValues(new Uint8Array(12)), c = new Uint8Array(await crypto.subtle.encrypt({ name: "AES-GCM", iv }, guardada.k, z)), r = new Uint8Array(32 + c.length);
  r.set(new TextEncoder().encode("DI1!")); r.set(guardada.sal, 4); r.set(iv, 20); r.set(c, 32); return r;
};
// a cópia passa direto do banco para o arquivo, sem abrir tudo na memória: aguenta o ano cheio
const copia = async () => {
  const k = chave(), r = await fetch(Deno.env.get("SUPABASE_URL") + "/rest/v1/rpc/srv_copia", { method: "POST", headers: { apikey: k, ...(k.startsWith("eyJ") ? { Authorization: "Bearer " + k } : {}), "Content-Type": "application/json" }, body: "{}" });
  if (!r.ok || !r.body) throw new Error("srv_copia " + r.status); let fim = 0;
  return r.body.pipeThrough(new TransformStream<Uint8Array, Uint8Array>({ transform(p, c) { if (p.length) fim = p[p.length - 1]; c.enqueue(p); }, flush() { if (fim !== 125) throw new Error("A cópia veio pela metade."); } }));
};
Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return diz({ erro: "Pedido inválido." }, 405);
  try {
    const p = await req.json(); if (typeof p.chave !== "string" || !/^[0-9a-f]{64}$/.test(p.chave)) return diz({ erro: "Sem acesso." }, 403);
    const marca = [...new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(p.chave)))].map((x) => x.toString(16).padStart(2, "0")).join("");
    const db = createClient(Deno.env.get("SUPABASE_URL")!, chave(), { auth: { persistSession: false, autoRefreshToken: false } });
    const rpc = async (f: string, a = {}) => { const { data, error } = await db.rpc(f, a); if (error) throw error; return data; };
    if (!await rpc("srv_backup_chave", { m: marca })) return diz({ erro: "Sem acesso." }, 403);
    if (p.acao === "meditacoes") { const l = await rpc("srv_meditacoes_novas"); for (const m of l) { const { data, error } = await db.storage.from("meditacoes").createSignedUrl(m.arquivo, 600); m.url = error ? null : data.signedUrl; } return diz({ lista: l }); }
    if (p.acao === "copiei") { await rpc("srv_copiei", { ids: p.ids }); return diz({ ok: true }); }
    if (p.acao === "limpar") { const l = await rpc("srv_apagaveis"); if (l.length) { const { error } = await db.storage.from("meditacoes").remove(l); if (error) throw error; await rpc("srv_apaguei", { arquivos: l }); } return diz({ apagadas: l.length }); }
    const senha = Deno.env.get("BACKUP_SENHA") ?? ""; if (senha.length < 12) return diz({ erro: "Falta a senha do backup, com 12 letras ou mais." });
    if (p.acao === "dados") { const c = await cifra(senha, await copia()); return diz({ arquivo: b64(c), tamanho: c.length }); }
    if (p.acao === "fotos") { const r = await rpc("srv_fotos", { depois: p.depois ?? "2000-01-01", dono: p.dono ?? "00000000-0000-0000-0000-000000000000" }), l = []; for (const f of r.fotos) l.push({ dono: f.dono, em: f.em, arquivo: b64(await cifra(senha, JSON.stringify(f))) }); return diz({ ids: r.ids, fotos: l }); }
    if (p.acao === "fim") { await rpc("srv_backup_fim", { t: Number(p.tamanho) || 0 }); return diz({ ok: true }); }
    return diz({ erro: "Pedido inválido." }, 400);
  } catch (e) { console.error("backup:", e instanceof Error ? e.message : JSON.stringify(e).slice(0, 200)); return diz({ erro: "Não deu certo." }, 500); }
});
