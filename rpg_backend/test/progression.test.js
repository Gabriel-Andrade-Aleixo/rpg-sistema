import test from 'node:test';
import assert from 'node:assert/strict';
import { classes } from '../data/class-rules.js';
import { withSystemRules } from '../lib/systemCatalog.js';
import { evaluateFormula, validateAndNormalizeCharacter } from '../lib/characterRules.js';
import { replaceMetadataBlock } from '../lib/catalogStore.js';
import { classXpRequired } from '../lib/experienceRules.js';
import { armorClassValue, attributeBreakdown, classXpRequired as webXpRequired, evaluateRuleFormula, parseClass, recalculateCharacter } from '../../rpg_web/lib/catalogEngine.js';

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

test('XP de sessão só altera o saldo uma vez, inclusive sem subir de nível', () => {
  const previous = validateAndNormalizeCharacter({
    id: 'char_xp_test', name: 'Teste', raceId: race.id, classId: 'mage', level: 1,
    maxHp: 17, currentHp: 17, attributes: {}, classXp: 0, classXpTotal: 0,
    levelHistory: [{ level: 1, hpMethod: 'fixed', hpAdded: 17 }],
  }, catalog, { previous: null });
  const record = { id: 'session_1', amount: 9 };
  const save = (changes, base = previous) => validateAndNormalizeCharacter({ ...base, ...changes }, catalog, { previous: base });
  const paid = save({ classXp: 9, classXpTotal: 9, classXpHistory: [record] });
  const rejectsXp = error => error.details?.errors.some(message => message.includes('XP'));
  assert.throws(() => validateAndNormalizeCharacter({
    ...previous, levelHistory: [{ ...previous.levelHistory[0], xpSpent: 10 }],
  }, catalog, { previous: null }), rejectsXp);
  assert.throws(() => save({ classXp: 10 }, paid), rejectsXp);
  assert.throws(() => save({ classXp: 10, classXpTotal: 10 }, paid), rejectsXp);
  assert.throws(() => save({ classXp: 18, classXpTotal: 18, classXpHistory: [record, record] }), rejectsXp);
  assert.throws(() => save({ classXpHistory: [{ ...record, amount: 10 }] }, paid), rejectsXp);
  assert.equal(save({}, paid).classXp, 9);
  assert.deepEqual(save({ classXpHistory: [] }, paid).classXpHistory, [record]);
  const next = { level: 2, classXp: 0, maxHp: 24, currentHp: 24,
    levelHistory: [{ level: 2, hpMethod: 'fixed', hpAdded: 7, xpSpent: 10 }, ...paid.levelHistory] };
  assert.throws(() => save(next, paid), rejectsXp);
  const advanced = save({ ...next, classXpTotal: 10, classXpHistory: [{ id: 'session_2', amount: 1 }, record] }, paid);
  assert.equal(advanced.classXp, 0);
  assert.equal(advanced.classXpTotal, 10);
});

// V0.5.2, ficha com CON 3, DES 3, INT 2, CAR 1 e FÉ 1, antes dos ganhos de classe.
// HP inicial (sem o ganho do nível 1), fixo, dado, base híbrida, dado híbrido.
const healthCases = {
  barbarian: [32, 8, 12, 6, 6], mage: [19, 7, 10, 3, 6],
  spectral_archer: [24, 6, 8, 4, 4], tactical_maestro: [23, 6, 8, 4, 4],
  cleric: [25, 7, 10, 5, 6], paladin: [27, 8, 12, 6, 6],
  rogue: [21, 5, 8, 4, 4], ranger: [23, 6, 10, 5, 4],
  bard: [21, 5, 8, 4, 4], fighter: [27, 7, 10, 5, 6],
  swordsman: [23, 5, 8, 4, 4],
};

test('níveis 1 a 10 custam 285 XP, com 75 XP adicionais para Excelência', () => {
  const costs = [10, 15, 20, 25, 30, 35, 45, 50, 55, 75];
  for (const getCost of [classXpRequired, webXpRequired]) {
    assert.deepEqual(costs.map((_, i) => getCost(i + 1)), costs);
  }
});

for (const [classId, [initial, fixed, roll, hybrid, hybridDie]] of Object.entries(healthCases)) {
  test(`${classId}: evolução contínua até o nível 10 nos três métodos de vida`, () => {
    const entry = catalog.entries.find(item => item.id === classId);
    const rules = parseClass(entry);
    const attributes = { constitution: 3, dexterity: 3, intelligence: 2, charisma: 1, faith: 1 };
    const methods = [
      ['fixed', fixed, 0, rules.hpPerLevelBaseFormula],
      ['roll', 0, roll, rules.hpPerLevelRollFormula],
      ['hybrid', hybrid, hybridDie, rules.hpPerLevelHybridFormula],
    ];
    for (const [method, base, sides, formula] of methods) {
      let previous = null;
      let maxHp = initial;
      for (const [index, xpSpent] of [0, 10, 15, 20, 25, 30, 35, 45, 50, 55].entries()) {
        const level = index + 1;
        const label = `${classId} ${method} Nv.${level}`;
        const constitution = classId === 'barbarian' ? [4, 5, 5, 6, 6, 7, 7, 8, 8, 9][index]
          : ['paladin', 'bard', 'swordsman'].includes(classId) ? [3, 3, 3, 4, 5, 5, 6, 6, 7, 7][index] : 3;
        const rollResult = sides ? (level % 2 ? 1 : sides) : null;
        const gain = base + constitution + (rollResult ?? 0);
        maxHp += gain;
        const record = { level, hpMethod: method, die: sides ? `d${sides}` : '', rollResult,
          hpAdded: index ? gain : maxHp, xpSpent };
        const request = {
          ...previous, id: 'char_test', name: 'Teste', raceId: race.id, classId, attributes,
          level, maxHp, currentHp: maxHp - 2, currentMana: 1, hpProgressionMode: method,
          levelHistory: [record, ...(previous?.levelHistory || [])],
          classXp: (previous?.classXp || 0) - xpSpent, classXpTotal: previous?.classXpTotal || 0,
        };
        const web = recalculateCharacter(request, catalog);
        assert.equal(evaluateRuleFormula(formula, web), base + constitution, label);
        if (!index) assert.equal(evaluateRuleFormula(rules.initialHpFormula, web), initial, label);
        if (index && method === 'fixed') {
          const total = previous.classXpTotal - previous.classXp + xpSpent - 1;
          const funding = { classXpTotal: total, classXpHistory: [{ id: 'campaign', amount: total }] };
          const short = { ...previous, ...funding, classXp: xpSpent - 1 };
          assert.throws(() => validateAndNormalizeCharacter({
            ...request, ...funding, classXp: 0,
          }, catalog, { previous: short }), error =>
            error.details.errors.some(message => message.includes(`consumir ${xpSpent} XP`)), label);
        }
        // As fichas híbridas anteriores à beta continuam evoluindo, sem recriar seu nível 1.
        const legacy = !index && method === 'hybrid' && entry.metadata.legacyHybridOnly;
        const saved = validateAndNormalizeCharacter(request, catalog, legacy ? {} : { previous });
        assert.equal(saved.maxHp, maxHp, label);
        assert.equal(saved.currentHp, maxHp - 2, label);
        assert.equal(saved.currentMana, 1, label);
        assert.equal(saved.maxMana, web.maxMana, label);
        assert.equal(saved.derivedStats.armorClass, armorClassValue(web, entry), label);
        assert.equal(saved.levelHistory.length, level, label);
        previous = index ? saved : validateAndNormalizeCharacter({
          ...saved, classXp: 360, classXpTotal: 360, classXpHistory: [{ id: 'campaign', amount: 360 }],
        }, catalog, { previous: saved });
      }
      assert.equal(previous.classXp, 75);
      assert.equal(previous.classXpTotal, 360);
      assert.throws(() => validateAndNormalizeCharacter({ ...previous, level: 11 }, catalog, { previous }));
    }
  });
}

test('ao ganhar Inteligência, Foco cheio acompanha o novo máximo e Foco gasto não se recupera', () => {
  const previous = validateAndNormalizeCharacter({
    id: 'char_foco', name: 'Teste', raceId: race.id, classId: 'spectral_archer',
    attributes: {}, level: 3, currentHp: 20, maxHp: 20, currentMana: 0,
  }, catalog);
  for (const current of [6, 3]) {
    const base = { ...previous, resources: { ...previous.resources, focoCurrent: current } };
    const request = { ...base, permanentAttributeBonuses: { intelligence: 1 } };
    const api = validateAndNormalizeCharacter(request, catalog, { previous: base });
    const web = recalculateCharacter(request, catalog);
    assert.equal(api.resources.focoMax, 8);
    assert.equal(api.resources.focoCurrent, current === 6 ? 8 : current);
    assert.equal(api.resources.focoCurrent, web.resources.focoCurrent);
  }
});

test('o teto de +20 não impede o último nível nem concede mana acima do limite', () => {
  const previous = validateAndNormalizeCharacter({
    id: 'char_cap', name: 'Teste', raceId: race.id, classId: 'mage',
    level: 9, attributes: { intelligence: 10 }, permanentAttributeBonuses: { intelligence: 9 },
    maxHp: 73, currentHp: 73, currentMana: 1, xpSystemVersion: 3, classXp: 55, classXpTotal: 285,
    levelHistory: Array.from({ length: 9 }, (_, i) => ({
      level: i + 1, hpMethod: 'fixed', hpAdded: i ? 7 : 17, xpSpent: i ? classXpRequired(i) : 0,
    })),
  }, catalog);
  const next = { ...previous, level: 10, maxHp: 80, currentHp: 80, classXp: 0,
    levelHistory: [{ level: 10, hpMethod: 'fixed', hpAdded: 7, xpSpent: 55 }, ...previous.levelHistory] };
  const api = validateAndNormalizeCharacter(next, catalog, { previous });
  assert.equal(api.derivedStats.effectiveAttributes.intelligence, 20);
  assert.equal(api.maxMana, 79);
  assert.equal(recalculateCharacter(next, catalog).maxMana, 79);
  assert.equal(api.classXp, 0);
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
