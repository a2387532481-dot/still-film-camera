import { readFile, mkdir, writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';

const source = new URL('../../FilmCameraCore/presets.json', import.meta.url);
const destination = new URL('../src/data/presets.json', import.meta.url);
const expected = [
  ['cpm35', 'CPM35', '4:3', true, false],
  ['fuji-nc', 'Fuji NC', '4:3', true, false],
  ['d-classic', 'D Classic', '1:1', true, false],
  ['ccd-r', 'CCD-R', '4:3', false, false],
  ['135-half', '135 Half', '3:2', true, false],
  ['gr3-neg', 'GR3 Neg', '4:3', true, false],
  ['lumix-l', 'Lumix L', '16:9', false, false],
  ['inst-p', 'Inst P', '4:3', true, true],
];

const presets = JSON.parse(await readFile(source, 'utf8'));
for (const [id, name, aspectRatio, supportsDateStamp, hasInstantFrame] of expected) {
  const preset = presets.find((item) => item.id === id);
  if (
    !preset ||
    preset.name !== name ||
    preset.aspectRatio !== aspectRatio ||
    preset.supportsDateStamp !== supportsDateStamp ||
    preset.hasInstantFrame !== hasInstantFrame
  ) {
    throw new Error(`Unexpected source preset: ${id}. Check FilmCameraCore/presets.json.`);
  }
}
if (presets.length !== expected.length) throw new Error('Review newly added source presets before syncing.');
await mkdir(new URL('../src/data/', import.meta.url), { recursive: true });
const output = `${JSON.stringify(presets, null, 2)}\n`;
if (process.argv.includes('--check')) {
  if (await readFile(destination, 'utf8') !== output) throw new Error('Presets are stale. Run npm run sync:presets.');
  console.log(`All ${presets.length} presets match FilmCameraCore.`);
} else {
  await writeFile(destination, output);
  console.log(`Synced ${presets.length} presets to ${fileURLToPath(destination)}`);
}
