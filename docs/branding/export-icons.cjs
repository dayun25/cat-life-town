const path = require('node:path');
const fs = require('node:fs');
const sharp = require('sharp');

const art = path.join(__dirname, 'harbor-kitten.png');
const sky = path.join(__dirname, 'harbor-sky.svg');
const root = path.resolve(__dirname, '../..');
const out = path.join(root, 'assets/ui');
const png = { compressionLevel: 9 };

async function build() {
  const background = await sharp(sky, { density: 288 }).resize(432).removeAlpha().png(png).toBuffer();
  const subject = await sharp(art).resize(246).png().toBuffer();
  const foreground = await sharp({ create: { width: 432, height: 432, channels: 4, background: '#00000000' } })
    .composite([{ input: subject, left: 91, top: 94 }]).png(png).toBuffer();

  // Android adaptive icons keep important details inside a central 264 px circle.
  const pixels = await sharp(foreground).raw().toBuffer();
  for (let y = 0; y < 432; ++y) {
    for (let x = 0; x < 432; ++x) {
      if (pixels[(432 * y + x) * 4 + 3] > 15 && Math.hypot(x - 215.5, y - 215.5) > 132) {
        throw Error('Mascot exceeds the adaptive icon safe zone');
      }
    }
  }
  // Legacy launchers use a single rounded image. Export at 6x before downsampling.
  const scene = await sharp(sky, { density: 288 }).extract({ left: 288, top: 288, width: 1152, height: 1152 })
    .resize(1152).png().toBuffer();
  const mask = Buffer.from('<svg xmlns="http://www.w3.org/2000/svg" width="1152" height="1152"><rect width="1152" height="1152" rx="246" fill="white"/></svg>');
  const master = await sharp(scene).composite([
    { input: await sharp(art).resize(1074).png().toBuffer(), left: 33, top: 27 },
    { input: mask, blend: 'dest-in' }
  ]).png().toBuffer();
  if (process.argv[2]) {
    await sharp(master).resize(1024).png(png).toFile(process.argv[2]);
  }
  const legacy = await sharp(master).resize(192).png(png).toBuffer();
  fs.writeFileSync(path.join(out, 'app_foreground.png'), foreground);
  fs.writeFileSync(path.join(out, 'app_background.png'), background);
  fs.writeFileSync(path.join(out, 'app_icon.png'), legacy);
  const small = await sharp(master).resize(96).png(png).toBuffer();
  const svg = '<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="96" height="96" viewBox="0 0 96 96">\n' +
    '  <image width="96" height="96" xlink:href="data:image/png;base64,' + small.toString('base64') + '"/>\n</svg>\n';
  fs.writeFileSync(path.join(root, 'icon.svg'), svg);
}
build().catch(error => { console.error(error); process.exitCode = 1; });
