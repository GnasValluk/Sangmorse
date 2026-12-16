# Sangmorse landing page

Static, dependency-free landing page for the project, published to GitHub
Pages by `.github/workflows/pages.yml`.

- Live site: <https://gnasvalluk.github.io/Sangmorse/>
- Entry point: `index.html`
- Styles: `assets/css/style.css`
- Behaviour: `assets/js/main.js` (light/dark theme, VI/EN switch, screenshot
  lightbox, mobile menu, scroll reveal)
- Fonts and screenshots are bundled under `assets/` so the page also works
  offline and from `file://`.

## Preview locally

Open `site/index.html` directly in a browser, or serve the folder:

```powershell
cd site
python -m http.server 8080
```

Then open <http://localhost:8080>.

## Updating content

Vietnamese copy lives in `site/index.html`; English strings are in the `en`
object in `site/assets/js/main.js`. Screenshots come from the root
`screenshots/` folder — copy updated files into `site/assets/img/` before
publishing. Add `?lang=en` to the URL to force English on first load.
