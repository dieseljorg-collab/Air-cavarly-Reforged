// Renders the logo and icons from logo.html / icon.html into assets/ui/ with the Chromium
// that Playwright ships: node tools/logo/render.js   (run from the project root)
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');
const here = __dirname;
const out = path.join(here, '..', '..', 'assets', 'ui');

(async () => {
  const b = await chromium.launch();
  const p = await b.newPage({ deviceScaleFactor: 1 });
  const logo = fs.readFileSync(path.join(here, 'logo.html'), 'utf8');
  // the icon is the logo's emblem alone (everything before the wordmark), on a square
  const head = logo.slice(0, logo.indexOf('<svg'));
  const defs = logo.slice(logo.indexOf('<defs>'), logo.indexOf('</defs>') + 7);
  const emblem = logo.slice(logo.indexOf('<!-- EMBLEM'), logo.indexOf('<!-- WORDMARK'));
  const iconHtml = head + '<svg id="logo" width="512" height="512" viewBox="0 0 512 512" xmlns="http://www.w3.org/2000/svg">'
    + defs + '<rect width="512" height="512" fill="BGFILL"/><g transform="translate(EMX,EMY) scale(EMS) translate(-700,-175)">'
    + emblem + '</g></svg></body></html>';
  async function shot(src, file, subs, size, transparent) {
    let html = src === 'icon' ? iconHtml : fs.readFileSync(path.join(here, src), 'utf8');
    for (const [k, v] of Object.entries(subs)) html = html.split(k).join(v);
    const tmp = path.join(here, '_render.html');
    fs.writeFileSync(tmp, html);
    await p.goto('file://' + tmp);
    await p.evaluate(() => document.fonts.ready);
    if (size) await p.evaluate(([w, h]) => {
      const s = document.getElementById('logo'); s.setAttribute('width', w); s.setAttribute('height', h);
    }, size);
    await p.locator('#logo').screenshot({ path: path.join(out, file), omitBackground: transparent });
    fs.unlinkSync(tmp);
  }
  const icon = { EMX: '232', EMY: '262', EMS: '0.64', BGFILL: '#1d2228' };
  await shot('logo.html', 'logo.png', { BGCLASS: '' }, null, true);
  await shot('logo.html', 'splash.png', { BGCLASS: '' }, [900, 360], true);
  await shot('logo.html', '../../tools/logo/_preview.png', { BGCLASS: 'bg' }, null, false);
  await shot('icon', 'icon.png', icon, null, false);
  await shot('icon', 'icon_192.png', icon, [192, 192], false);
  // Android adaptive icon: the emblem within the middle 66 %, background separately
  await shot('icon', 'icon_foreground_432.png', { EMX: '200', EMY: '220', EMS: '0.42', BGFILL: 'none' }, [432, 432], true);
  await shot('icon', 'icon_background_432.png', { EMX: '9999', EMY: '9999', EMS: '0.42', BGFILL: '#1d2228' }, [432, 432], false);
  await b.close();
})();
