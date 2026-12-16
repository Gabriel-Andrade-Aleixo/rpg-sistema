import test from 'node:test';
import assert from 'node:assert/strict';
import { getPool, closePool } from '../lib/postgres.js';
import { saveCharacterToDatabase } from '../lib/catalogStore.js';

test('duplicação só aceita a origem do proprietário e mantém o histórico do servidor', async t => {
  process.env.DATABASE_URL = 'postgresql://localhost/test';
  const pool = getPool();
  t.after(closePool);
  const original = {
    id: 'char_original', name: 'Origem', level: 3, syncRevision: 8,
    levelHistory: [{ level: 3, hpAdded: 11 }], visibility: 'private',
  };
  const copies = [];
  t.mock.method(pool, 'query', async () => ({ rows: [{ migrations: 1, characters: 1, media_assets: 1 }] }));
  t.mock.method(pool, 'connect', async () => ({
    release() {},
    async query(sql, args) {
      if (sql.includes('FOR UPDATE')) return { rows: copies.filter(row => row.data.id === args[0]) };
      if (sql.includes('FOR SHARE')) {
        assert.match(sql, /owner_user_id = \$2 AND deleted_at IS NULL/);
        return { rows: args[0] === original.id && args[1] === 'owner' ? [{ data: original }] : [] };
      }
      if (sql.includes('INSERT INTO characters')) {
        copies.push({ data: JSON.parse(args[3]), owner_user_id: args[1] });
        return { rows: copies };
      }
      return { rows: [] };
    },
  }));
  const copy = { id: 'char_copy', level: 10, visibility: 'public' };
  const options = { duplicateOf: original.id, prepare: (data, { source }) => {
    assert.equal(source, original);
    return data;
  } };
  await assert.rejects(saveCharacterToDatabase(copy, [], 'other', options), /não encontrada/);
  const saved = await saveCharacterToDatabase(copy, [], 'owner', options);
  assert.equal(saved.level, 3);
  assert.equal(saved.visibility, 'private');
  assert.deepEqual(saved.levelHistory, original.levelHistory);
  assert.equal(saved.syncRevision, 1);
  assert.equal(original.syncRevision, 8);
  await assert.rejects(saveCharacterToDatabase(saved, [], 'owner', options), /novo identificador/);
  assert.equal(copies.length, 1);
});
