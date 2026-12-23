// Checks that apple/exact.json lists every core file, and that the Exact 3 contract declares the
// same types and operations as exact.json. Run: node scripts/check-declarations.mjs
import { readFileSync, readdirSync } from 'node:fs';

const root = new URL('../', import.meta.url);
const read = (path) => readFileSync(new URL(path, root), 'utf8');
const problems = [];

// The places where the two lines differ on purpose, as `Shape.field` or `operation.argument`,
// with the type on Exact 3. Null means Exact 3 does not have it.
const differences = {
  'HealthChanges.next': 'string?',
  'HealthSeries.start': 'number?',
  'healthStatistics.type': 'string',
  'HealthStatus.apple': null,
};
const onlyExact2 = ['AppleHealthStatus'];
const onlyExact3 = ['HealthNotice'];
const stream = 'healthChanged: HealthNotice lossless(128)';
// The only send that shows something on screen.
const presents = 'requestHealthAuthorization';

function sameSet(what, expected, actual) {
  for (const item of expected) if (!actual.includes(item)) problems.push(`${what}: ${item} is missing`);
  for (const item of actual) if (!expected.includes(item)) problems.push(`${what}: ${item} should not be there`);
  if (new Set(actual).size !== actual.length) problems.push(`${what}: something is listed twice`);
}

/** An exact.json type in the words of a module.contract, which has no enums. */
function plain(type) {
  if (typeof type !== 'string') return plain(type.type);
  if (type.endsWith('[]')) return `${plain(type.slice(0, -2))}[]`;
  const option = type.match(/^option<(.*)>$/);
  if (option) return `${plain(option[1])}?`;
  return type.startsWith('enum<') ? 'string' : type;
}

function expectedFields(owner, fields) {
  return Object.entries(fields).flatMap(([name, type]) => {
    const key = `${owner}.${name}`;
    const expected = key in differences ? differences[key] : plain(type);
    return expected === null ? [] : [`${name}: ${expected}`];
  });
}

function sameFields(what, expected, actual) {
  if (expected.join(', ') !== actual.join(', ')) {
    problems.push(
      `module.contract ${what} differs\n    expected ${expected.join(', ')}\n    found    ${actual.join(', ')}`,
    );
  }
}

const list = (text) => text.split(',').map((item) => item.trim()).filter(Boolean);

function parseContract(text) {
  const lines = text.split('\n').filter((line) => !line.trimStart().startsWith('//'));
  const start = lines.indexOf('module:');
  const header = lines.slice(0, start).join('\n');
  const contract = { types: {}, grants: [], operations: {}, streams: [] };
  for (const [, name, body] of header.matchAll(/^type (\w+) = \{([^}]*)\}/gm)) {
    contract.types[name] = list(body);
  }
  for (const line of lines.slice(start + 1).map((line) => line.trim()).filter(Boolean)) {
    const grant = line.match(/^requires (\S+)$/);
    const streamed = line.match(/^stream (.+)$/);
    const operation = line.match(/^(async|present) (\w+)\(([^)]*)\) -> (\S+)$/);
    if (grant) contract.grants.push(grant[1]);
    else if (streamed) contract.streams.push(streamed[1]);
    else if (operation) {
      const [, kind, name, args, answer] = operation;
      contract.operations[name] = { kind, args: list(args), answer };
    } else problems.push(`module.contract: cannot read "${line}"`);
  }
  return contract;
}

const shared = JSON.parse(read('exact.json'));
const apple = JSON.parse(read('apple/exact.json'));
const contract = parseContract(read('exact3/health/module.contract'));

const folder = '../Sources/AppleHealthCore/';
sameSet(
  'apple/exact.json sources.swift',
  ['AppleHealthModule.swift'].concat(
    readdirSync(new URL('Sources/AppleHealthCore/', root))
      .filter((name) => name.endsWith('.swift'))
      .map((name) => folder + name),
  ),
  apple.sources.swift,
);

const shapes = { ...shared.shapes, ...apple.shapes };
const answers = new Set(shared.names.map((entry) => entry.answers));
const envelope = ['status: string', 'message: string?'];

sameSet(
  'module.contract types',
  Object.keys(shapes).filter((name) => !onlyExact2.includes(name)).concat(onlyExact3),
  Object.keys(contract.types),
);
for (const [name, fields] of Object.entries(shapes)) {
  if (!contract.types[name]) continue;
  const expected = expectedFields(name, fields);
  sameFields(name, answers.has(name) ? envelope.concat(expected) : expected, contract.types[name]);
}

sameSet('module.contract grants', shared.grants, contract.grants);
sameSet('module.contract streams', [stream], contract.streams);
sameSet(
  'module.contract operations',
  shared.names.map((entry) => entry.source ?? entry.send),
  Object.keys(contract.operations),
);
for (const entry of shared.names) {
  const name = entry.source ?? entry.send;
  const operation = contract.operations[name];
  if (!operation) continue;
  sameFields(name, expectedFields(name, entry.options ?? {}), operation.args);
  const kind = name === presents ? 'present' : 'async';
  if (operation.kind !== kind) problems.push(`module.contract ${name} must be ${kind}`);
  if (operation.answer !== entry.answers) {
    problems.push(`module.contract ${name} answers ${operation.answer}, expected ${entry.answers}`);
  }
}

if (problems.length) {
  console.error(`The declarations do not agree:\n${problems.map((text) => `  ${text}`).join('\n')}`);
  process.exit(1);
}
console.log('The declarations agree.');
