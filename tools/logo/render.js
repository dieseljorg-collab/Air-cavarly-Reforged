// Renders the logo and icons from logo.html into assets/ui/ with the Chromium that Playwright
// ships: node tools/logo/render.js   (run from the project root; heli.png is from render_heli.py)
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');
const here = __dirname;
const out = path.join(here, '..', '..', 'assets', 'ui');
const page = fs.readFileSync(path.join(here, 'logo.html'), 'utf8');

// the aircraft, `s` wide, its body centred on x, y
const heli = (x, y, s, mask = '') => `<image href="heli.png" x="${x - s * 0.47}" y="${y - s * 0.5}" width="${s}" height="${s}" filter="url(#lift)"${mask}/>`;
const sun = (x, y, r, g = 1.6) => `<circle cx="${x}" cy="${y}" r="${r * g}" fill="url(#glow)"/><circle cx="${x}" cy="${y}" r="${r}" fill="url(#sun)"/>`;
const rays = (x, y) => Array.from({ length: 16 }, (_, i) =>
  `<path d="M${x},${y} L${x + 600 * Math.cos(i * Math.PI / 8 - 0.07)},${y + 600 * Math.sin(i * Math.PI / 8 - 0.07)} L${x + 600 * Math.cos(i * Math.PI / 8 + 0.07)},${y + 600 * Math.sin(i * Math.PI / 8 + 0.07)} Z" fill="#ffd27a" opacity="0.10"/>`).join('');
const ridge = '<path d="M0,430 L60,398 L118,420 L190,372 L250,410 L322,380 L392,418 L452,386 L512,412 L512,512 L0,512 Z" fill="#4a1c1e"/>'
  + '<path d="M0,466 L90,436 L170,462 L262,428 L350,464 L436,438 L512,460 L512,512 L0,512 Z" fill="#24101a"/>';
const sky = (r) => '<rect width="512" height="512" fill="url(#dusk)"/>' + rays(256, 262) + sun(256, 262, r) + ridge;

// AERIAL over ASSAULT, leaning forward, with a speed bar running out from AERIAL
const word = (x, y) => `<g transform="translate(${x},${y}) skewX(-9)" font-family="Russo" filter="url(#lift)" paint-order="stroke" stroke-linejoin="round">
  <text x="4" y="0" font-size="96" textLength="430" lengthAdjust="spacingAndGlyphs" fill="url(#steel)" stroke="#14171b" stroke-width="10">AERIAL</text>
  <path d="M462,-46 H838 l-8,14 H462 Z M462,-22 H740 l-8,14 H462 Z" fill="url(#molten)" stroke="#14171b" stroke-width="6"/>
  <text x="0" y="150" font-size="168" textLength="840" lengthAdjust="spacingAndGlyphs" fill="url(#molten)" stroke="#14171b" stroke-width="12">ASSAULT</text></g>`;

const VIEWS = {
  logo: { box: [1360, 420], body: sun(235, 205, 136, 1.5) + heli(235, 205, 500, ' mask="url(#fade)"') + word(480, 180) },
  icon: { box: [512, 512], body: sky(150) + heli(256, 258, 640) },
  icon_fg: { box: [512, 512], body: heli(256, 256, 452) },
  icon_bg: { box: [512, 512], body: sky(118) },
};

(async () => {
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: 1600, height: 900 } });
  async function shot(view, file, w, h, transparent, bg = '') {
    const v = VIEWS[view];
    const html = page.replace('BGCLASS', bg).replace('WIDTH', w).replace('HEIGHT', h)
      .replace('VIEWBOX', `0 0 ${v.box[0]} ${v.box[1]}`).replace('CONTENT', v.body);
    const tmp = path.join(here, '_render.html');
    fs.writeFileSync(tmp, html);
    await p.goto('file://' + tmp);
    await p.evaluate(() => document.fonts.ready);
    await p.locator('#logo').screenshot({ path: path.join(out, file), omitBackground: transparent });
    fs.unlinkSync(tmp);
  }
  await shot('logo', 'logo.png', 1360, 420, true);
  await shot('logo', 'splash.png', 900, 278, true);
  await shot('icon', 'icon.png', 512, 512, false);
  await shot('icon', 'icon_192.png', 192, 192, false);
  // Android adaptive icon: the phone cuts its own shape, so the aircraft stays in the middle 66 %
  await shot('icon_fg', 'icon_foreground_432.png', 432, 432, true);
  await shot('icon_bg', 'icon_background_432.png', 432, 432, false);
  await b.close();
})();
