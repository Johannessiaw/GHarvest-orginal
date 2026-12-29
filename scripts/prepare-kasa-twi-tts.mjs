import { createHash } from 'node:crypto';
import { createWriteStream, createReadStream } from 'node:fs';
import { mkdir, rename, rm, stat } from 'node:fs/promises';
import { dirname, resolve } from 'node:path';
import { Readable, Transform } from 'node:stream';
import { createGunzip, createGzip } from 'node:zlib';
import { pipeline } from 'node:stream/promises';

const modelRevision = 'a803a9cfcb4252e34c7e6fc692b4e46168c4a7c5';
const modelUrl = `https://huggingface.co/Johannes2020/kasaTTS-mobile/resolve/${modelRevision}/model_quantized.onnx?download=true`;
const modelSha256 = '682c0739c7704f83baa5571ee08c5c18d0b4cd0fd483c2a74b14a11756203ec6';
const modelPath = resolve('android/app/src/main/assets/kasa-twi/model_quantized.onnx.gz.bin');
const rawPath = `${modelPath}.raw`;
const tempPath = `${modelPath}.download`;

async function hashFile(path, compressed = false) {
  const hash = createHash('sha256');
  const stream = createReadStream(path);
  for await (const chunk of compressed ? stream.pipe(createGunzip()) : stream) hash.update(chunk);
  return hash.digest('hex');
}

await mkdir(dirname(modelPath), { recursive: true });

try {
  const existingModel = await stat(modelPath);
  if (existingModel.isFile() && (await hashFile(modelPath, true)) === modelSha256) {
    console.log('Pinned offline Kasa Twi TTS model is already present.');
    process.exit(0);
  }
  await rm(modelPath);
} catch (error) {
  if (error.code !== 'ENOENT') throw error;
}

const response = await fetch(modelUrl);
if (!response.ok || !response.body) {
  throw new Error(`Could not download the Kasa Twi TTS model (HTTP ${response.status}).`);
}

const hash = createHash('sha256');
const hashingStream = new Transform({
  transform(chunk, encoding, callback) {
    hash.update(chunk);
    callback(null, chunk);
  },
});

try {
  await pipeline(Readable.fromWeb(response.body), hashingStream, createWriteStream(rawPath));
  const actualHash = hash.digest('hex');
  if (actualHash !== modelSha256) {
    throw new Error(`Kasa Twi TTS model checksum mismatch: expected ${modelSha256}, got ${actualHash}.`);
  }
  await pipeline(createReadStream(rawPath), createGzip({ level: 9 }), createWriteStream(tempPath));
  await rename(tempPath, modelPath);
  await rm(rawPath);
  console.log('Downloaded and verified the pinned offline Kasa Twi TTS model.');
} catch (error) {
  await rm(tempPath, { force: true });
  await rm(rawPath, { force: true });
  throw error;
}
