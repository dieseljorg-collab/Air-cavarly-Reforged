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
  async function shot(src, file, subs, size, transparent) {
    let html = fs.readFileSync(path.join(here, src), 'utf8');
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
  const icon = { EMY: '262', EMS: '1.45', BGFILL: '#1d2228' };
  await shot('logo.html', 'logo.png', { BGCLASS: '' }, null, true);
  await shot('logo.html', 'splash.png', { BGCLASS: '' }, [900, 334], true);
  await shot('icon.html', 'icon.png', icon, null, false);
  await shot('icon.html', 'icon_192.png', icon, [192, 192], false);
  // Android adaptive icon: the emblem within the middle 66 %, background separately
  await shot('icon.html', 'icon_foreground_432.png', { EMY: '262', EMS: '0.95', BGFILL: 'none' }, [432, 432], true);
  await shot('icon.html', 'icon_background_432.png', { EMY: '9999', EMS: '0.95', BGFILL: '#1d2228' }, [432, 432], false);
  await b.close();
})();
