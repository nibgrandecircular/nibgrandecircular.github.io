// Calendário do Departamento Infantil para o Google Agenda: só responde a quem tem a chave do script do Google (aqui fica só a marca dela, no banco).
import { createClient } from "npm:@supabase/supabase-js@2";
const chave = (): string => { try { const k = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") ?? "{}"); if (k.default) return k.default; } catch { /* usa a antiga */ } return Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!; };
const diz = (o: unknown, status = 200) => new Response(JSON.stringify(o), { status, headers: { "Content-Type": "application/json", "Cache-Control": "no-store" } });
Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return diz({ erro: "Pedido inválido." }, 405);
  try {
    const p = await req.json(); if (typeof p.chave !== "string" || !/^[0-9a-f]{64}$/.test(p.chave)) return diz({ erro: "Sem acesso." }, 403);
    const marca = [...new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(p.chave)))].map((x) => x.toString(16).padStart(2, "0")).join("");
    const db = createClient(Deno.env.get("SUPABASE_URL")!, chave(), { auth: { persistSession: false, autoRefreshToken: false } });
    const rpc = async (f: string, a = {}) => { const { data, error } = await db.rpc(f, a); if (error) throw error; return data; };
    if (!await rpc("srv_agenda_chave", { m: marca })) return diz({ erro: "Sem acesso." }, 403);
    if (p.acao === "ler") return diz(await rpc("srv_agenda"));
    if (p.acao === "fim") { await rpc("srv_agenda_fim", { d: p.d ?? {} }); return diz({ ok: true }); }
    return diz({ erro: "Pedido inválido." }, 400);
  } catch (e) { console.error("agenda:", e instanceof Error ? e.message : JSON.stringify(e).slice(0, 200)); return diz({ erro: "Não deu certo." }, 500); }
});
