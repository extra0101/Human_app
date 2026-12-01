import { copyFile, readFile, writeFile } from 'node:fs/promises';
import { resolve } from 'node:path';

const build = resolve(process.argv[2] ?? 'build/web');
const manifestPath = resolve(build, 'assets/FontManifest.json');
const indexPath = resolve(build, 'index.html');
const manifest = JSON.parse(await readFile(manifestPath, 'utf8'));
const roboto = manifest.find((family) => family.family === 'Roboto');

if (!roboto?.fonts.length) {
  throw new Error(`Roboto fonts are missing from ${manifestPath}`);
}

const index = await readFile(indexPath, 'utf8');
const preloads = [];
for (const font of roboto.fonts) {
  const webAsset = font.asset.replace(/\.ttf$/, '.woff2');
  const sourceFile = new URL(`../${webAsset}`, import.meta.url);
  await copyFile(sourceFile, resolve(build, 'assets', webAsset));
  font.asset = webAsset;
  const preload = `<link rel="preload" href="assets/${webAsset}" as="fetch" crossorigin>`;
  if (!index.includes(preload)) preloads.push(preload);
}

await writeFile(manifestPath, `${JSON.stringify(manifest)}\n`);
if (preloads.length) {
  await writeFile(
    indexPath,
    index.replace('  </head>', `    ${preloads.join('\n    ')}\n  </head>`),
  );
}

for (const filename of ['india_taste.jpg', 'taste_of_xian.png']) {
  const photo = new URL(`../assets/web_images/${filename}`, import.meta.url);
  await copyFile(photo, resolve(build, 'assets/assets/images', filename));
}
