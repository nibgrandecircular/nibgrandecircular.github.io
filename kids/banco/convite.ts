// Cria a senha de quem recebeu um convite (vale uma vez, por 7 dias) e manda por e-mail o link de senha nova (vale 1 hora).
// Segredos da função: EMAIL_USUARIO e EMAIL_SENHA (senha de app do Gmail). Nunca escrever os dois aqui.
import { createClient } from "npm:@supabase/supabase-js@2";
import nodemailer from "npm:nodemailer@6.9.16";
const SITE = "https://infantil.nibgrandecircular.pages.dev/", SITES = ["https://infantil.nibgrandecircular.pages.dev", "https://kids-nibgc.pages.dev"]; // o segundo é o endereço antigo
const cab = { "Vary": "Origin", "Access-Control-Allow-Headers": "apikey, content-type, authorization", "Access-Control-Allow-Methods": "POST, OPTIONS", "Content-Type": "application/json", "Cache-Control": "no-store" };
const chave = (): string => { try { const k = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") ?? "{}"); if (k.default) return k.default; } catch { /* usa a antiga */ } return Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!; };
const cabDe = (req: Request) => { const o = req.headers.get("Origin") ?? ""; return { ...cab, "Access-Control-Allow-Origin": SITES.includes(o) ? o : SITES[0] }; };
const limpo = (t: string) => t.replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);
const manda = async (para: string, nome: string, t: string) => {
  const user = Deno.env.get("EMAIL_USUARIO")!, pass = Deno.env.get("EMAIL_SENHA")!.replace(/\s/g, ""), link = `${SITE}#convite=${t}`, oi = nome.trim().split(/\s+/)[0];
  const texto = `Oi, ${oi}!\n\nRecebemos um pedido para trocar a sua senha do sistema do Departamento Infantil. Crie a nova por aqui:\n${link}\n\nO link vale por 1 hora e só funciona uma vez. Se não foi você, ignore este e-mail: a senha continua a mesma.\n\nSecretaria Infantil, Nova Igreja Batista Grande Circular`;
  const html = `<div style="font-family:Arial,sans-serif;font-size:17px;line-height:1.5;color:#12152E;max-width:480px"><p>Oi, ${limpo(oi)}!</p><p>Recebemos um pedido para trocar a sua senha do sistema do Departamento Infantil.</p><p><a href="${link}" style="display:inline-block;background:#17268B;color:#fff;padding:14px 22px;border-radius:10px;text-decoration:none;font-weight:bold">Criar senha nova</a></p><p>O link vale por 1 hora e só funciona uma vez. Se não foi você, ignore este e-mail: a senha continua a mesma.</p><p>Secretaria Infantil<br>Nova Igreja Batista Grande Circular</p></div>`;
  await nodemailer.createTransport({ host: "smtp.gmail.com", port: 465, secure: true, auth: { user, pass } }).sendMail({ from: { name: "Departamento Infantil", address: user }, to: para, subject: "Senha nova do Departamento Infantil", text: texto, html });
};
Deno.serve(async (req: Request) => {
  const diz = (o: unknown, status = 200) => new Response(JSON.stringify(o), { status, headers: cabDe(req) });
  if (req.method === "OPTIONS") return new Response(null, { headers: cabDe(req) });
  if (req.method !== "POST") return diz({ erro: "Pedido inválido." }, 405);
  try {
    const { t, acao, email, senha, codigo, nome, whatsapp } = await req.json();
    if (acao === "esqueci") {
      if (typeof email !== "string" || !/^\S+@\S+\.\S+$/.test(email) || email.length > 200) return diz({ erro: "Confira o e-mail." });
      if (!Deno.env.get("EMAIL_USUARIO") || !Deno.env.get("EMAIL_SENHA")) return diz({ erro: "O envio de e-mail ainda não está ligado. Peça um link à coordenação." });
      // responde igual e na hora, para ninguém descobrir quais e-mails têm cadastro
      const tarefa = (async () => {
        const db = createClient(Deno.env.get("SUPABASE_URL")!, chave(), { auth: { persistSession: false, autoRefreshToken: false } });
        const { data, error } = await db.rpc("srv_esqueci", { e: email });
        if (error) throw error;
        if (data) await manda(email.trim().toLowerCase(), data.nome, data.t);
      })().catch((e) => console.error("senha nova:", e?.code ?? "", e?.responseCode ?? "", e instanceof Error ? e.name : "erro"));
      // @ts-ignore existe no Supabase
      EdgeRuntime.waitUntil(tarefa);
      return diz({ ok: true });
    }
    // família: cadastro pelo link da igreja. Criar o login não dá acesso a nenhuma criança; isso só a secretaria libera.
    if (acao === "porta" || acao === "familia") {
      const fechado = { erro: "O cadastro está fechado. Fale com a secretaria." };
      if (typeof codigo !== "string" || !/^[0-9a-f]{32}$/.test(codigo)) return diz(fechado);
      const db = createClient(Deno.env.get("SUPABASE_URL")!, chave(), { auth: { persistSession: false, autoRefreshToken: false } });
      const { data: aberto, error } = await db.rpc("srv_cadastro", { codigo });
      if (error) throw error;
      if (!aberto) return diz(fechado);
      if (acao === "porta") return diz({ ok: true });
      if (typeof nome !== "string" || nome.trim().length < 2 || nome.length > 120) return diz({ erro: "Escreva o seu nome completo." });
      if (typeof whatsapp !== "string" || !/^\d{10,13}$/.test(whatsapp.replace(/\D/g, ""))) return diz({ erro: "Confira o WhatsApp, com DDD." });
      if (typeof email !== "string" || !/^\S+@\S+\.\S+$/.test(email) || email.length > 200) return diz({ erro: "Confira o e-mail." });
      if (typeof senha !== "string" || senha.length < 8 || senha.length > 72) return diz({ erro: "A senha precisa ter de 8 a 72 caracteres." });
      const r = await db.auth.admin.createUser({ email: email.trim().toLowerCase(), password: senha, email_confirm: true });
      if (r.error || !r.data.user) return diz({ erro: /already|exists|registered/i.test(r.error?.message ?? "") ? "Este e-mail já tem cadastro. Toque em Já tenho cadastro." : /password/i.test(r.error?.message ?? "") ? "Escolha uma senha mais forte." : "Não deu certo. Tente de novo." });
      const c = await db.rpc("srv_conta", { codigo, u: r.data.user.id, nome, whatsapp });
      if (c.error || !c.data) { await db.auth.admin.deleteUser(r.data.user.id); return diz(fechado); }
      return diz({ ok: true });
    }
    if (typeof t !== "string" || !/^[0-9a-f]{64}$/.test(t)) return diz({ erro: "Este convite não vale mais. Peça outro." });
    const db = createClient(Deno.env.get("SUPABASE_URL")!, chave(), { auth: { persistSession: false, autoRefreshToken: false } });
    const { data: c, error } = await db.rpc("srv_convite", { t });
    if (error) throw error;
    if (!c) return diz({ erro: "Este convite não vale mais. Peça outro." });
    if (acao === "ver") return diz({ nome: c.nome, email: c.email ?? "", familia: !!c.familia, filhos: c.filhos ?? [] });
    if (acao !== "criar" || typeof email !== "string" || !/^\S+@\S+\.\S+$/.test(email) || email.length > 200) return diz({ erro: "Confira o e-mail." });
    if (typeof senha !== "string" || senha.length < 8 || senha.length > 72) return diz({ erro: "A senha precisa ter de 8 a 72 caracteres." });
    const corpo = { email: email.trim().toLowerCase(), password: senha, email_confirm: true };
    const r = c.user ? await db.auth.admin.updateUserById(c.user, corpo) : await db.auth.admin.createUser(corpo);
    if (r.error || !r.data.user) return diz({ erro: /already|exists|registered/i.test(r.error?.message ?? "") ? (c.familia ? "Este e-mail já tem acesso. Toque em Já tenho acesso." : "Este e-mail já está em uso por outra pessoa.") : /password/i.test(r.error?.message ?? "") ? "Escolha uma senha mais forte." : "Não deu certo. Tente de novo." });
    const u = await db.rpc("srv_usar_convite", { t, u: r.data.user.id });
    if (u.error || !u.data) { if (!c.user) await db.auth.admin.deleteUser(r.data.user.id); return diz({ erro: "Este convite não vale mais. Peça outro." }); }
    return diz({ ok: true });
  } catch (e) { console.error(e instanceof Error ? e.message : "erro"); return diz({ erro: "Não deu certo. Tente de novo." }, 500); }
});
