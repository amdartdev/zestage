import { execFileSync } from 'node:child_process';
import { readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { hashLicenseId } from '../src/license.mjs';

const serviceRoot = resolve(fileURLToPath(new URL('..', import.meta.url)));
const repoRoot = resolve(serviceRoot, '..', '..');
const defaultOutputPath = resolve(repoRoot, 'lib/core/licensing/revoked_licenses.dart');

function parseArgs(argv) {
  const options = {
    env: 'production',
    database: 'zestage-license-orders',
    ids: null,
    input: null,
    output: defaultOutputPath,
  };
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === '--env' && i + 1 < argv.length) {
      options.env = argv[++i];
      if (options.env === 'test') options.database = 'zestage-license-orders-test';
    } else if (arg === '--database' && i + 1 < argv.length) {
      options.database = argv[++i];
    } else if (arg === '--ids' && i + 1 < argv.length) {
      options.ids = argv[++i].split(',').map((s) => s.trim()).filter(Boolean);
    } else if (arg === '--input' && i + 1 < argv.length) {
      options.input = argv[++i];
    } else if (arg === '--output' && i + 1 < argv.length) {
      options.output = resolve(argv[++i]);
    }
  }
  return options;
}

function loadIdsFromD1(options) {
  const wranglerBin = resolve(serviceRoot, 'node_modules/wrangler/bin/wrangler.js');
  const args = [
    wranglerBin, 'd1', 'execute', options.database,
    ...(options.env && options.env !== 'test' ? ['--env', options.env] : []),
    '--remote', '--json', '--command',
    'SELECT license_id FROM license_orders WHERE revoked_at IS NOT NULL ORDER BY license_id ASC',
  ];
  const raw = execFileSync(process.execPath, args, {
    cwd: serviceRoot,
    encoding: 'utf8',
    stdio: ['ignore', 'pipe', 'inherit'],
  });
  const parsed = JSON.parse(raw);
  const rows = Array.isArray(parsed) ? (parsed[0]?.results ?? []) : (parsed?.results ?? []);
  return rows.map((row) => row.license_id).filter((id) => typeof id === 'string' && id.trim());
}

function loadIdsFromFile(filePath) {
  const parsed = JSON.parse(readFileSync(filePath, 'utf8'));
  const list = Array.isArray(parsed) ? parsed : (parsed?.licenseIds ?? []);
  return list
    .map((entry) => (typeof entry === 'string' ? entry : entry?.license_id ?? entry?.licenseId))
    .filter((id) => typeof id === 'string' && id.trim());
}

export function renderRevokedLicensesDart(hashes) {
  const sorted = Array.from(new Set(hashes)).sort();
  const entries = sorted.length === 0
    ? ''
    : `\n${sorted.map((hash) => `  '${hash}',`).join('\n')}\n`;
  return `// GENERATED CODE — DO NOT EDIT BY HAND.
// Updated by \`services/license_checkout/tools/sync-revocations.mjs\`.
//
// Contains lowercase hex SHA-256 hashes of revoked Zestage license IDs.
// Storing hashes keeps verification 100% offline with zero customer PII.
const Set<String> kRevokedLicenseIdHashes = <String>{${entries}};
`;
}

async function main() {
  const options = parseArgs(process.argv.slice(2));
  const ids = options.ids ?? (options.input ? loadIdsFromFile(options.input) : loadIdsFromD1(options));
  const hashes = [];
  for (const id of ids) {
    hashes.push(await hashLicenseId(id));
  }
  const dartSource = renderRevokedLicensesDart(hashes);
  writeFileSync(options.output, dartSource, 'utf8');
  console.log(`Synced ${new Set(hashes).size} revoked license hash(es) to ${options.output}`);
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  main().catch((error) => {
    console.error(error?.message ?? error);
    process.exitCode = 1;
  });
}
