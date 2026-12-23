// Envia as notificações do app Escalas NIBGC. Só o próprio banco chama, com um segredo que nunca sai dele.
import { createClient } from "npm:@supabase/supabase-js@2";
import { chaves, enviar } from "./push.js";
const chave = (): string => { try { const k = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") ?? "{}"); if (k.default) return k.default; } catch { /* usa a antiga */ } return Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!; };
const diz = (o: unknown, status = 200) => new Response(JSON.stringify(o), { status, headers: { "Content-Type": "application/json" } });
Deno.serve(async (req: Request) => {
  const s = req.headers.get("x-segredo") ?? "";
  if (req.method !== "POST" || !/^[0-9a-f]{64}$/.test(s)) return diz({ erro: "não autorizado" }, 401);
  try {
    const db = createClient(Deno.env.get("SUPABASE_URL")!, chave(), { auth: { persistSession: false, autoRefreshToken: false } });
    const { data, error } = await db.rpc("srv_avisos", { s });
    if (error) return diz({ erro: "não autorizado" }, 401);
    if (!data.pub) { const c = await chaves(); const v = await db.rpc("srv_vapid", { s, ...c }); if (v.error) throw v.error; return diz({ chaves: "criadas" }); }
    const mortos = new Set<string>(); let ok = 0, falha = 0; const fila = [...data.envios];
    await Promise.all(Array.from({ length: 10 }, async () => {
      for (let e; (e = fila.shift());) {
        try {
          const st = await enviar(e, { titulo: e.titulo, corpo: e.corpo, marca: e.marca }, data);
          if (st === 404 || st === 410) mortos.add(e.id); else if (st >= 200 && st < 300) ok++; else { falha++; console.error("push recusado", st, new URL(e.endpoint).host); }
        } catch (x) { falha++; console.error("push falhou", x instanceof Error ? x.message : "erro"); }
      }
    }));
    if (mortos.size) await db.rpc("srv_aparelhos_mortos", { ids: [...mortos] });
    return diz({ ok, falha, mortos: mortos.size });
  } catch (e) { console.error(e instanceof Error ? e.message : "erro"); return diz({ erro: "falhou" }, 500); }
});
