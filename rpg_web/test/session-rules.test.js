import test from 'node:test';
import assert from 'node:assert/strict';

import { advanceSpectralTurn, infusionDamage, infusionManaCost, magicArrowDamage, spectralInfusions, useInfusion, useMagicArrow, useSpell } from '../lib/classActions.js';
import { changeHitPoints, recordDeathSave } from '../lib/deathSaves.js';
import { emptyCharacter } from '../lib/rpgData.js';
import { changeHumanity, manifestationAction, recoveryDifficulty } from '../lib/humanity.js';

test('Avatar, deterioração, auxílio e recuperação do receptáculo', () => {
  let c = changeHumanity({ ...emptyCharacter(), maxHp: 20, currentHp: 5, currentMana: 8 }, -100);
  assert.equal(c.resources.humanity, 1);
  assert.equal(changeHumanity(c, 1), c);
  c = changeHumanity(c, -1);
  assert.equal(manifestationAction(c, 'self', 20), c);
  c = manifestationAction(c, 'turn', 5);
  c = manifestationAction(c, 'self', 17);
  c = manifestationAction(c, 'ally', 16);
  assert.equal(recoveryDifficulty(c), 16);
  c = manifestationAction(c, 'turn', 4);
  assert.equal(c.currentHp, -6);
  const dead = manifestationAction(c, 'damage', 14);
  assert.equal(dead.resources.dead, 1);
  assert.equal(manifestationAction(dead, 'ally', 20), dead);
  c = manifestationAction(c, 'ally', 16);
  assert.deepEqual([c.currentHp, c.currentMana, c.resources.humanity, c.resources.divinity, c.resources.unconscious], [1, 0, 100, 0, 1]);
  assert.equal(recoveryDifficulty(c), 18);
  assert.ok(useSpell(c, {}, true).error);
});

test('três acertos contra a morte recuperam 1 de vida', () => {
  let character = { ...emptyCharacter(), maxHp: 20, currentHp: 0 };
  character = recordDeathSave(character, true);
  character = recordDeathSave(character, true);
  character = recordDeathSave(character, true);
  assert.equal(character.currentHp, 1);
  assert.equal(character.resources.deathSuccesses, 0);
});

test('cura limpa acertos, erros e estado morto', () => {
  const character = { ...emptyCharacter(), maxHp: 20, currentHp: 0, resources: { ...emptyCharacter().resources, deathSuccesses: 2, deathFailures: 3, dead: 1 } };
  const next = changeHitPoints(character, 4);
  assert.equal(next.currentHp, 4);
  assert.deepEqual([next.resources.deathSuccesses, next.resources.deathFailures, next.resources.dead], [0, 0, 0]);
});

test('Cadência reduz a infusão, não a manifestação; não consome Foco', () => {
  const character = { ...emptyCharacter(), currentMana: 10, resources: { ...emptyCharacter().resources, focoCurrent: 8, cadenciaCurrent: 3 } };
  const result = useInfusion(character, spectralInfusions.find((item) => item.id === 'impact'), { baseDamage: 5 });
  assert.equal(result.error, '');
  assert.equal(result.character.currentMana, 8);
  assert.equal(result.character.resources.focoCurrent, 8);
});

test('flechas mágicas calculam dano e penalidade de múltiplos ataques', () => {
  const impact = spectralInfusions.find((item) => item.id === 'impact');
  const spectral = spectralInfusions.find((item) => item.id === 'spectral');
  assert.deepEqual(infusionDamage(impact, 8, 3, 4), { hit: 14, miss: 0, cadenceBonus: 4 });
  assert.deepEqual(infusionDamage(spectral, 9, 0), { hit: 9, miss: 0, cadenceBonus: 0 });
  assert.equal(infusionManaCost(impact, 3, 3), 2);
});

test('Flecha Mágica causa 2d4 e a infusão aprimora o mesmo disparo', () => {
  assert.deepEqual(magicArrowDamage(3, 4), { dice: [3, 4], total: 7 });
  const spell = { id: 'arrow', successfulUses: 0 };
  const character = { ...emptyCharacter(), spells: [spell] };
  const result = useMagicArrow(character, spell, { successful: true, dice: magicArrowDamage(2, 4) });
  assert.equal(result.damage.total, 6);
  assert.match(result.character.actionHistory[0].result, /2d4 = 2 \+ 4 = 6/);
  assert.equal(result.character.spells[0].successfulUses, 1);
});

test('flecha maior tem custo próprio e sofrer dano não avança a rodada', () => {
  const character = { ...emptyCharacter(), level: 3, currentMana: 12, resources: { focoMax: 10, focoCurrent: 3, cadenciaCurrent: 2 } };
  const result = useMagicArrow(character, { id: 'arrow' }, { sides: 8, successful: false });
  assert.equal(result.character.currentMana, 6);
  assert.equal(result.attackBonus, 2);
  assert.equal(result.damage.total, 0);
  const hurt = advanceSpectralTurn(result.character, { tookDamage: true });
  assert.equal(hurt.resources.cadenciaCurrent, 1);
  assert.equal(hurt.resources.focoCurrent, 3);
  assert.equal(hurt.resources.spectralAttacks, 1);
  assert.equal(advanceSpectralTurn(hurt).resources.focoCurrent, 5);
});

test('falha comum consome metade arredondada; crítica consome tudo', () => {
  const character = { ...emptyCharacter(), currentMana: 9, resources: { humanity: 45 } };
  const spell = { id: 'divine', name: 'Luz', type: 'Divina', manaCost: 5, humanityCost: 3 };
  const failed = useSpell(character, spell, false).character;
  assert.equal(failed.currentMana, 7);
  assert.equal(failed.resources.humanity, 44);
  const critical = useSpell(character, spell, false, true).character;
  assert.equal(critical.currentMana, 4);
  assert.equal(critical.resources.humanity, 42);
  assert.equal(useSpell({ ...character, resources: { humanity: 10 } }, spell, true).character.resources.humanity, 10);
});

test('magia registra terceiro sucesso e desconta recursos', () => {
  const spell = { id: 'spell', name: 'Seta astral', manaCost: 2, focusCost: 1, humanityCost: 3, successfulUses: 2 };
  const character = { ...emptyCharacter(), currentMana: 10, resources: { ...emptyCharacter().resources, focoCurrent: 5 }, spells: [spell] };
  const result = useSpell(character, spell, true);
  assert.equal(result.error, '');
  assert.equal(result.character.spells[0].successfulUses, 3);
  assert.equal(result.character.resources.humanity, 97);
});

test('magia divina registra o bônus de 5% da Divindade', () => {
  const spell = { id: 'divine', name: 'Luz Julgadora', type: 'Divina', manaCost: 1, focusCost: 0, humanityCost: 0, successfulUses: 0 };
  const base = emptyCharacter();
  const character = { ...base, currentMana: 5, attributes: { ...base.attributes, faith: 7 }, resources: { ...base.resources, humanity: 40, divinity: 60 }, spells: [spell] };
  const result = useSpell(character, spell, true);
  assert.equal(result.damageBonus, 3);
  assert.match(result.character.actionHistory[0].result, /5% da Divindade/);
});
