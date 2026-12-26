// Cria a senha de quem recebeu um convite. O convite vale uma vez e expira em 7 dias.
import { createClient } from "npm:@supabase/supabase-js@2";
const cab = { "Access-Control-Allow-Origin": "https://nibgrandecircular.github.io", "Access-Control-Allow-Headers": "apikey, content-type, authorization", "Access-Control-Allow-Methods": "POST, OPTIONS", "Content-Type": "application/json", "Cache-Control": "no-store" };
const chave = (): string => { try { const k = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") ?? "{}"); if (k.default) return k.default; } catch { /* usa a antiga */ } return Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!; };
const diz = (o: unknown, status = 200) => new Response(JSON.stringify(o), { status, headers: cab });
Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: cab });
  if (req.method !== "POST") return diz({ erro: "Pedido inválido." }, 405);
  try {
    const { t, acao, email, senha } = await req.json();
    if (typeof t !== "string" || !/^[0-9a-f]{64}$/.test(t)) return diz({ erro: "Este convite não vale mais. Peça outro." });
    const db = createClient(Deno.env.get("SUPABASE_URL")!, chave(), { auth: { persistSession: false, autoRefreshToken: false } });
    const { data: c, error } = await db.rpc("srv_convite", { t });
    if (error) throw error;
    if (!c) return diz({ erro: "Este convite não vale mais. Peça outro." });
    if (acao === "ver") return diz({ nome: c.nome });
    if (acao !== "criar" || typeof email !== "string" || !/^\S+@\S+\.\S+$/.test(email) || email.length > 200) return diz({ erro: "Confira o e-mail." });
    if (typeof senha !== "string" || senha.length < 8 || senha.length > 72) return diz({ erro: "A senha precisa ter de 8 a 72 caracteres." });
    const corpo = { email: email.trim().toLowerCase(), password: senha, email_confirm: true };
    const r = c.user ? await db.auth.admin.updateUserById(c.user, corpo) : await db.auth.admin.createUser(corpo);
    if (r.error || !r.data.user) return diz({ erro: /already|exists|registered/i.test(r.error?.message ?? "") ? "Este e-mail já está em uso por outra pessoa." : /password/i.test(r.error?.message ?? "") ? "Escolha uma senha mais forte." : "Não deu certo. Tente de novo." });
    const u = await db.rpc("srv_usar_convite", { t, u: r.data.user.id });
    if (u.error || !u.data) { if (!c.user) await db.auth.admin.deleteUser(r.data.user.id); return diz({ erro: "Este convite não vale mais. Peça outro." }); }
    return diz({ ok: true });
  } catch (e) { console.error(e instanceof Error ? e.message : "erro"); return diz({ erro: "Não deu certo. Tente de novo." }, 500); }
});
