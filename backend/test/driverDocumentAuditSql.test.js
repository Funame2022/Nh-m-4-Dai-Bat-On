const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const routeSource = fs.readFileSync(
  path.join(__dirname, '../src/routes/hoSoTaiXe.js'),
  'utf8',
);

test('JSONB audit values in driver document queries declare parameter types', () => {
  const jsonbCalls = [...routeSource.matchAll(/jsonb_build_object\(([^)]*)\)/gs)];
  const untypedParameters = jsonbCalls.flatMap(([, argumentsSql]) =>
    [...argumentsSql.matchAll(/\$\d+(?!::)/g)].map(([parameter]) => parameter),
  );

  assert.deepEqual(untypedParameters, []);
});
