// Prévia de link por casal (WhatsApp, Instagram, Telegram...).
// Robôs de prévia não executam JavaScript, então o título/descrição/imagem precisam vir prontos no HTML.
// Esta função (Netlify Edge) só age para esses robôs e para o endereço da imagem /og/<codigo>.
// Pessoas continuam recebendo a página normal, sem nenhum atraso.

const SUPABASE_URL = "https://htpjrrqoncbdvpfdmnkq.supabase.co";
const ANON_KEY = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Imh0cGpycnFvbmNiZHZwZmRtbmtxIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTQwMDEyNzUsImV4cCI6MjEwOTU3NzI3NX0.C9UAlPfCFakWWNfgxrnAA71w9qcsZ-cJirvgU9BZq7s";
const BOT = /whatsapp|facebookexternalhit|facebot|twitterbot|telegrambot|slackbot|linkedinbot|discordbot|skypeuripreview|googlebot|bingbot|embedly|pinterest|vkshare/i;
const RESERVED = /^(index|painel|anamnese|padrinhos|lua-de-mel|og)$/i;
const SLUG = /^[a-z0-9][a-z0-9-]{2,39}$/i;
const MONTHS = ["Janeiro", "Fevereiro", "Março", "Abril", "Maio", "Junho", "Julho", "Agosto", "Setembro", "Outubro", "Novembro", "Dezembro"];

export const config = { path: "/*", excludedPath: ["/*.png", "/*.jpg", "/*.jpeg", "/*.ico", "/*.css", "/*.js", "/*.svg", "/*.webp"] };

const esc = (t) => String(t == null ? "" : t).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");

async function rest(path, slug) {
  const r = await fetch(SUPABASE_URL + "/rest/v1/" + path, {
    headers: { apikey: ANON_KEY, Authorization: "Bearer " + ANON_KEY, "x-couple-slug": slug },
  });
  if (!r.ok) return null;
  const rows = await r.json();
  return Array.isArray(rows) && rows[0] ? rows[0] : null;
}

function dateBR(iso) {
  const m = String(iso || "").match(/^(\d{4})-(\d{2})-(\d{2})/);
  return m ? `${m[3]} de ${MONTHS[parseInt(m[2], 10) - 1]} de ${m[1]}` : "";
}

export function setMeta(html, attr, name, value) {
  const re = new RegExp('(<meta[^>]*?' + attr + '="' + name + '"[^>]*?content=")[^"]*(")', "i");
  return html.replace(re, (_, a, b) => a + esc(value) + b);
}

export function buildPage(html, o) {
  html = html.replace(/<title>[^<]*<\/title>/i, "<title>" + esc(o.title) + "</title>");
  html = setMeta(html, "name", "description", o.description);
  html = setMeta(html, "property", "og:title", o.title);
  html = setMeta(html, "property", "og:description", o.description);
  html = setMeta(html, "property", "og:image", o.image);
  html = setMeta(html, "property", "og:site_name", o.siteName);
  return html;
}

async function ogImage(slug, origin) {
  const row = await rest("og_cards?select=image&limit=1", slug);
  const m = row && /^data:(image\/(?:png|jpeg));base64,(.+)$/.exec(row.image || "");
  if (!m) return Response.redirect(origin + "/og-image.png", 302);
  const bin = atob(m[2]);
  const bytes = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
  return new Response(bytes, { headers: { "content-type": m[1], "cache-control": "public, max-age=300" } });
}

export default async (request) => {
  try {
    const url = new URL(request.url);
    const seg = url.pathname.replace(/^\/+|\/+$/g, "");

    // Imagem da prévia: /og/<codigo-do-casal>
    let m = /^og\/([a-z0-9][a-z0-9-]{2,39})$/i.exec(seg);
    if (m) return await ogImage(m[1].toLowerCase(), url.origin);

    // Daqui para a frente só mexe para robôs de prévia
    if (!BOT.test(request.headers.get("user-agent") || "")) return;

    let slug = "", kind = "";
    const q = (url.searchParams.get("c") || "").toLowerCase();
    if (SLUG.test(seg) && !RESERVED.test(seg)) { slug = seg.toLowerCase(); kind = "site"; }
    else if ((seg === "" || seg === "index.html") && SLUG.test(q)) { slug = q; kind = "site"; }
    else if ((m = /^padrinhos\/([a-z0-9][a-z0-9-]{2,39})$/i.exec(seg))) { slug = m[1].toLowerCase(); kind = "padrinhos"; }
    else if (seg === "padrinhos.html" && SLUG.test(q)) { slug = q; kind = "padrinhos"; }
    else if ((m = /^lua-de-mel\/([a-z0-9]{6,32})$/i.exec(seg))) {
      // página da festa: código público próprio (não é o código de acesso do casal)
      const r = await fetch(SUPABASE_URL + "/rest/v1/rpc/luademel_public", {
        method: "POST",
        headers: { apikey: ANON_KEY, Authorization: "Bearer " + ANON_KEY, "Content-Type": "application/json" },
        body: JSON.stringify({ p_token: m[1].toLowerCase() }),
      });
      const d = r.ok ? await r.json() : null;
      if (!d || !d.couple_display) return;
      const tpl2 = await fetch(new URL("/lua-de-mel.html", url.origin));
      if (!tpl2.ok) return;
      const page2 = buildPage(await tpl2.text(), {
        title: `Operação Lua de Mel ✈️ — ${d.couple_display}`,
        description: "Ajude os noivos a embarcar: doe qualquer valor por Pix.",
        image: `${url.origin}/og-image.png`,
        siteName: d.couple_display,
      });
      return new Response(page2, { headers: { "content-type": "text/html; charset=utf-8", "cache-control": "public, max-age=60" } });
    }
    if (!slug) return;

    const s = await rest("settings?select=couple_display,wedding_date,city,updated_at&limit=1", slug);
    if (!s || !s.couple_display) return;
    const card = await rest("og_cards?select=updated_at&limit=1", slug);

    const tpl = await fetch(new URL(kind === "site" ? "/index.html" : "/padrinhos.html", url.origin));
    if (!tpl.ok) return;
    const names = s.couple_display;
    const when = dateBR(s.wedding_date);
    let page;
    if (kind === "site") {
      page = buildPage(await tpl.text(), {
        title: `Casamento de ${names} 💍`,
        description: [when, s.city].filter(Boolean).join(" • ") + (when || s.city ? " — " : "") + "Confirme sua presença, deixe um recado e escolha um presente.",
        image: card ? `${url.origin}/og/${slug}?v=${encodeURIComponent(card.updated_at || "")}` : `${url.origin}/og-image.png`,
        siteName: names,
      });
    } else {
      page = buildPage(await tpl.text(), {
        title: `${names} querem você como padrinho 🤍`,
        description: "Temos uma pergunta importante para você. Abra o convite.",
        image: `${url.origin}/og-padrinhos.png`,
        siteName: names,
      });
    }
    return new Response(page, { headers: { "content-type": "text/html; charset=utf-8", "cache-control": "public, max-age=60" } });
  } catch (e) {
    return; // qualquer falha: segue com a página padrão
  }
};
