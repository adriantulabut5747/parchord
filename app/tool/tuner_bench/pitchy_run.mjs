// Runs pitchy (McLeod pitch method) on the bench signals.
import { readFileSync, writeFileSync } from 'node:fs';
import { PitchDetector } from 'pitchy';

const dir = process.argv[2];
const man = JSON.parse(readFileSync(`${dir}/manifest.json`, 'utf8'));
const out = {};
const N = 2048, H = 1024;
for (const e of man) {
  const buf = readFileSync(`${dir}/${e.name}.raw`);
  const x = new Float32Array(buf.buffer, buf.byteOffset, buf.byteLength / 4);
  const det = PitchDetector.forFloat32Array(N);
  const rows = [];
  for (let end = N; end <= x.length; end += H) {
    const [p, clarity] = det.findPitch(x.subarray(end - N, end), e.sr);
    const ok = clarity >= 0.9 && p >= 60 && p <= 1400;
    rows.push([end / e.sr, ok ? p : null]);
  }
  out[e.name] = { pitchy: rows };
}
writeFileSync(`${dir}/pitchy.json`, JSON.stringify(out));
console.log('pitchy done');
