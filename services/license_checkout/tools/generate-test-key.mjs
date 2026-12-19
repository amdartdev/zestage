import { generateKeyPairSync } from 'node:crypto';
import { writeFileSync } from 'node:fs';

const { privateKey, publicKey } = generateKeyPairSync('ed25519');
const seed = privateKey.export({ format: 'der', type: 'pkcs8' }).subarray(-32).toString('base64');
const verificationKey = publicKey.export({ format: 'der', type: 'spki' }).subarray(-32).toString('base64');
writeFileSync(
  new URL('../.dev.vars.test-key', import.meta.url),
  `LICENSE_PRIVATE_SEED_BASE64=${seed}\nLICENSE_PUBLIC_KEY_BASE64=${verificationKey}\n`,
  { flag: 'wx', mode: 0o600 },
);
console.log('Generated a separate test key in .dev.vars.test-key.');
console.log(`Test public key: ${verificationKey}`);
