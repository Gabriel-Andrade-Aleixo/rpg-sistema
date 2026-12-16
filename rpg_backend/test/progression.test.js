import test from 'node:test';
import assert from 'node:assert/strict';
import { classes } from '../data/class-rules.js';
import { withSystemRules } from '../lib/systemCatalog.js';
import { evaluateFormula, validateAndNormalizeCharacter } from '../lib/characterRules.js';
import { replaceMetadataBlock } from '../lib/catalogStore.js';
import { armorClassValue, attributeBreakdown, evaluateRuleFormula, recalculateCharacter } from '../../rpg_web/lib/catalogEngine.js';

const race = { id: 'neutral', category: 'Racas', name: 'Neutra', metadata: { type: 'race' } };
race.description = replaceMetadataBlock('', race.metadata);
const catalog = withSystemRules({ entries: [race, ...Object.entries(classes).map(([name, rule]) => ({
  name, id: rule.id, category: 'Classes', metadata: { id: rule.id, type: 'class' },
}))] });
const gains = {
  barbarian: ['constitution', 'strength'], mage: ['intelligence'],
  spectral_archer: ['dexterity', 'intelligence'], tactical_maestro: ['charisma', 'intelligence'],
  cleric: ['faith', 'intelligence'], paladin: ['faith', 'constitution'],
  rogue: ['dexterity', 'intelligence'], ranger: ['dexterity', 'intelligence'],
  bard: ['charisma', 'constitution'], fighter: ['strength', 'dexterity'],
  swordsman: ['dexterity', 'constitution'],
};

test('Defesa equivale à soma em percentuais inteiros em todas as combinações de 0 a 20', () => {
  for (const rule of Object.values(classes)) {
    for (const formula of [rule.defense, ...Object.values(rule.conditionalDefense || {})]) {
      const terms = Object.entries(formula.terms).map(([attribute, weight]) => ({ attribute, weight }));
      for (let index = 0; index < 21 ** terms.length; index++) {
        const attributes = {};
        let hundredths = formula.base * 100;
        terms.forEach(({ attribute, weight }, position) => {
          attributes[attribute] = Math.floor(index / 21 ** position) % 21;
          hundredths += attributes[attribute] * Math.round(weight * 100);
        });
        const expected = Math.floor(hundredths / 100);
        assert.equal(evaluateFormula(formula, attributes, {}), expected, rule.id);
        assert.equal(evaluateRuleFormula({ base: formula.base, terms }, { attributes }), expected, rule.id);
      }
    }
  }
});

test('V0.5.2: pontos normais, CA e mana coincidem nas onze classes e nos dez níveis', () => {
  assert.equal(Object.keys(classes).length, 11);
  for (const [classId, [primary, secondary]] of Object.entries(gains)) {
    const entry = catalog.entries.find(item => item.id === classId);
    for (const [base, totals] of [
      [3, [4, 5, 5.5, 6, 6.5, 7, 7.5, 8, 8.5, 9]],
      [10, [10.2, 10.4, 10.6, 10.8, 11, 11.2, 11.4, 11.6, 11.8, 12]],
    ]) {
      for (const [index, total] of totals.entries()) {
        const level = index + 1;
        const raw = { id: 'char_test', name: 'Teste', raceId: race.id, classId, level,
          attributes: { [primary]: base }, maxHp: 20, currentHp: 20, currentMana: 0, resources: {} };
        const api = validateAndNormalizeCharacter(raw, catalog);
        const web = recalculateCharacter(api, catalog);
        const label = `${classId} Nv.${level} base ${base}`;
        assert.equal(attributeBreakdown(web, primary).rawTotal, total, label);
        assert.equal(api.derivedStats.effectiveAttributes[primary], Math.floor(total), label);
        if (secondary) {
          const bonus = [0, 0, 0, 1, 2, 3, 4, 5, 5.5, 6][index];
          assert.equal(attributeBreakdown(web, secondary).rawTotal, bonus, label);
          assert.equal(api.derivedStats.effectiveAttributes[secondary], Math.floor(bonus), label);
        }
        assert.equal(armorClassValue(web, entry), api.derivedStats.armorClass, label);
        assert.equal(web.maxMana, api.maxMana, label);
      }
    }
  }
});

test('Fúria aplica bônus direto somente enquanto o Bárbaro está consciente em combate', () => {
  for (const [currentHp, bonus] of [[100, 0], [81, 0], [80, 1], [60, 2], [1, 4], [0, 0]]) {
    const api = validateAndNormalizeCharacter({
      id: 'char_test', name: 'Teste', raceId: race.id, classId: 'barbarian', level: 4,
      attributes: { strength: 5 }, maxHp: 100, currentHp, currentMana: 0,
      combatContext: { inCombat: true }, resources: { rage: 1 },
    }, catalog);
    assert.equal(api.derivedStats.effectiveAttributes.strength, 5 + bonus);
    assert.equal(attributeBreakdown(recalculateCharacter(api, catalog), 'strength').rawTotal, 5.5 + bonus);
  }
});

test('HP negativo apenas em Manifestação Divina Total, sem cura e com limite definitivo', () => {
  const raw = { id: 'char_test', name: 'Teste', raceId: race.id, classId: 'cleric',
    level: 1, attributes: {}, maxHp: 20, currentHp: -6, currentMana: 0, resources: { humanity: 0 } };
  const api = validateAndNormalizeCharacter(raw, catalog);
  assert.equal(recalculateCharacter(api, catalog).currentHp, -6);
  assert.throws(() => validateAndNormalizeCharacter({ ...raw, resources: { humanity: 1 } }, catalog));
  assert.throws(() => validateAndNormalizeCharacter({ ...raw, currentHp: -5 }, catalog, { previous: api }));
  assert.equal(validateAndNormalizeCharacter({ ...raw, currentHp: -20 }, catalog).resources.dead, 1);
});

test('catálogo da beta mantém ficha híbrida antiga e recusa nova onde o método saiu', () => {
  const raw = { id: 'char_test', name: 'Teste', raceId: race.id, classId: 'spectral_archer',
    level: 1, attributes: {}, maxHp: 18, currentHp: 18, currentMana: 0, hpProgressionMode: 'hybrid',
    levelHistory: [{ level: 1, hpMethod: 'hybrid', die: 'd4', rollResult: 2, hpAdded: 18 }],
    classXp: 10, classXpTotal: 10, xpSystemVersion: 3 };
  assert.throws(() => validateAndNormalizeCharacter(raw, catalog, { previous: null }),
    error => error.details.errors.some(message => message.includes('vida fixa ou rolagem')));
  const next = { ...raw, level: 2, maxHp: 24, classXp: 0, levelHistory: [
    { level: 2, hpMethod: 'hybrid', die: 'd4', rollResult: 2, hpAdded: 6, xpSpent: 10 },
    ...raw.levelHistory,
  ] };
  assert.equal(validateAndNormalizeCharacter(next, catalog, { previous: raw }).maxHp, 24);
});
