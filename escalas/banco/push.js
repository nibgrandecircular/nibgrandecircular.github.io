// Web Push (RFC 8291 e 8292) só com a criptografia do próprio servidor, sem bibliotecas de terceiros.
const te = new TextEncoder(), C = crypto.subtle, EC = { name: "ECDH", namedCurve: "P-256" };
const b64 = (b) => btoa(String.fromCharCode(...new Uint8Array(b))).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
const de64 = (s) => Uint8Array.from(atob(s.replace(/-/g, "+").replace(/_/g, "/")), (c) => c.charCodeAt(0));
const junta = (...l) => { const r = new Uint8Array(l.reduce((a, x) => a + x.length, 0)); let p = 0; for (const x of l) { r.set(x, p); p += x.length; } return r; };
const hkdf = async (salt, ikm, info, n) => new Uint8Array(await C.deriveBits({ name: "HKDF", hash: "SHA-256", salt, info }, await C.importKey("raw", ikm, "HKDF", false, ["deriveBits"]), n * 8));
export async function chaves() {
  const k = await C.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]);
  return { pub: b64(await C.exportKey("raw", k.publicKey)), priv: JSON.stringify(await C.exportKey("jwk", k.privateKey)) };
}
export async function cifrar(e, texto) {
  const ua = de64(e.p256dh), auth = de64(e.auth), salt = crypto.getRandomValues(new Uint8Array(16)), as = await C.generateKey(EC, true, ["deriveBits"]);
  const pub = new Uint8Array(await C.exportKey("raw", as.publicKey)), seg = new Uint8Array(await C.deriveBits({ name: "ECDH", public: await C.importKey("raw", ua, EC, false, []) }, as.privateKey, 256));
  const ikm = await hkdf(auth, seg, junta(te.encode("WebPush: info\0"), ua, pub), 32), cek = await hkdf(salt, ikm, te.encode("Content-Encoding: aes128gcm\0"), 16), nonce = await hkdf(salt, ikm, te.encode("Content-Encoding: nonce\0"), 12);
  const corpo = new Uint8Array(await C.encrypt({ name: "AES-GCM", iv: nonce }, await C.importKey("raw", cek, "AES-GCM", false, ["encrypt"]), junta(te.encode(texto), new Uint8Array([2]))));
  return junta(salt, new Uint8Array([0, 0, 16, 0, 65]), pub, corpo);
}
export async function assina(endpoint, v) {
  const p = (o) => b64(te.encode(JSON.stringify(o))), t = p({ typ: "JWT", alg: "ES256" }) + "." + p({ aud: new URL(endpoint).origin, exp: Math.floor(Date.now() / 1000) + 12 * 3600, sub: "https://nibgrandecircular.github.io/escalas/" });
  const k = await C.importKey("jwk", JSON.parse(v.priv), { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  return `vapid t=${t}.${b64(await C.sign({ name: "ECDSA", hash: "SHA-256" }, k, te.encode(t)))}, k=${v.pub}`;
}
export async function enviar(e, msg, v) {
  const r = await fetch(e.endpoint, { method: "POST", redirect: "error", signal: AbortSignal.timeout(10000), headers: { Authorization: await assina(e.endpoint, v), "Content-Encoding": "aes128gcm", "Content-Type": "application/octet-stream", TTL: "43200", Urgency: "high" }, body: await cifrar(e, JSON.stringify(msg)) });
  await r.body?.cancel(); return r.status;
}
