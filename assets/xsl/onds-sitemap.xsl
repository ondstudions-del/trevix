<?xml version="1.0" encoding="UTF-8"?>
<xsl:stylesheet version="1.0"
    xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:s="http://www.sitemaps.org/schemas/sitemap/0.9">
<xsl:output method="html" encoding="UTF-8" indent="yes"/>
<xsl:template match="/">
<html lang="es">
<head>
<meta charset="utf-8"/>
<meta name="viewport" content="width=device-width, initial-scale=1"/>
<meta name="robots" content="noindex"/>
<title>Sitemap · OOODAAA</title>
<style>
* { box-sizing: border-box; }
body {
  margin: 0;
  font-family: system-ui, -apple-system, "Segoe UI", sans-serif;
  background: #070b14;
  color: #e2e8f0;
  line-height: 1.5;
}
.wrap { max-width: 920px; margin: 0 auto; padding: 2rem 1.25rem 3rem; }
.brand {
  display: flex;
  align-items: center;
  gap: 0.75rem;
  margin-bottom: 1.5rem;
}
.brand h1 {
  margin: 0;
  font-size: 1.35rem;
  letter-spacing: -0.02em;
}
.brand p { margin: 0.2rem 0 0; font-size: 0.88rem; color: #94a3b8; }
.card {
  border: 1px solid rgba(148, 163, 184, 0.18);
  border-radius: 1rem;
  background: #111827;
  overflow: hidden;
  box-shadow: 0 20px 50px rgba(0,0,0,0.35);
}
table { width: 100%; border-collapse: collapse; }
th, td { text-align: left; padding: 0.85rem 1rem; border-bottom: 1px solid rgba(148,163,184,0.1); font-size: 0.9rem; }
th { color: #7dd3fc; font-size: 0.75rem; text-transform: uppercase; letter-spacing: 0.08em; background: rgba(47,92,255,0.1); }
td a { color: #93c5fd; word-break: break-all; text-decoration: none; }
td a:hover { text-decoration: underline; }
.muted { color: #64748b; font-size: 0.82rem; }
.foot { margin-top: 1.25rem; font-size: 0.85rem; color: #64748b; }
.foot a { color: #7dd3fc; }
</style>
</head>
<body>
<div class="wrap">
  <div class="brand">
    <div>
      <h1>Sitemap OOODAAA</h1>
      <p>ond-s.com</p>
    </div>
  </div>
  <p class="muted">Mapa de URLs indexables asociadas al portal OOODAAA. Las publicaciones enlazan a treviix.app.</p>
  <div class="card">
    <table>
      <thead>
        <tr>
          <th>URL</th>
          <th>Última modificación</th>
          <th>Frecuencia</th>
        </tr>
      </thead>
      <tbody>
        <xsl:for-each select="s:urlset/s:url">
          <tr>
            <td><a href="{s:loc}"><xsl:value-of select="s:loc"/></a></td>
            <td><xsl:value-of select="s:lastmod"/></td>
            <td><xsl:value-of select="s:changefreq"/></td>
          </tr>
        </xsl:for-each>
      </tbody>
    </table>
  </div>
  <p class="foot"><a href="https://ond-s.com/">← Volver a ond-s.com</a></p>
</div>
</body>
</html>
</xsl:template>
</xsl:stylesheet>