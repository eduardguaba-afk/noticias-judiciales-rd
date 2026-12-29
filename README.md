# Monitor judicial RD

App web (Flutter) con sentencias, jurisprudencia y noticias judiciales de República Dominicana. No es un sitio oficial.

## De dónde sale cada cosa

- **Sentencias**: lista pública del Tribunal Constitucional (se consulta cada 3 horas).
- **Jurisprudencia**: índice de los PDF «Principales Decisiones» de la Suprema Corte de Justicia, desde 2025. Solo se publica un criterio
  si su texto aparece en la sentencia citada; los que no pasan esa comprobación se omiten.
- **Noticias**: Poder Judicial, TSE, ENJ, Ministerio Público, medios dominicanos y Google Noticias.
- **Policía**: todo lo anterior que menciona a la Policía.
- El buscador de sentencias de la Suprema Corte devolvía cero resultados el 28-12-2026. Se consulta en cada vuelta: si vuelve, sus
  sentencias entran solas.

## Usarla en este equipo

```powershell
pip install pymupdf
python recolector/recolectar.py
flutter build web --release
python -m http.server 8096 --bind 127.0.0.1 --directory build/web
```

## Publicarla

Repositorio público en GitHub con **Settings > Pages > Source: GitHub Actions**. La tarea se repite cada 40 minutos.
