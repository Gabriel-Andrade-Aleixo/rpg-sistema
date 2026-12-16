import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import AdmZip from 'adm-zip';

import { withSystemRules } from '../lib/systemCatalog.js';
import { closePool } from '../lib/postgres.js';
import { loadCatalogFromDatabase } from '../lib/catalogStore.js';

loadDotEnv();
const documentText = loadSystemDocument();

const f = (base, terms = {}) => ({ base, terms });
const hp = (initial, fixed, roll, hybrid) => ({
  initial,
  perLevel: { fixed, roll, hybrid },
});
const p = (from, to, perLevel) => ({ from, to, perLevel });

const expectedClasses = {
  Bárbaro: {
    id: 'barbarian',
    defense: f(0, { dexterity: .5, constitution: .5 }),
    hp: hp(f(20, { constitution: 3 }), f(8, { constitution: 1 }), { die: 12, ...f(0, { constitution: 1 }) }, { die: 6, ...f(6, { constitution: 1 }) }),
    attributeProgression: [p(1, 3, { constitution: 1 }), p(4, 10, { strength: 1, constitution: 1 })],
    allowedCombatXpAttributes: ['strength', 'constitution', 'dexterity'],
    text: 'A cada 20% de vida perdida',
  },
  Mago: {
    id: 'mage',
    defense: f(0, { dexterity: .4, constitution: .4, intelligence: .2 }),
    hp: hp(f(10, { constitution: 3 }), f(7, { constitution: 1 }), { die: 10, ...f(0, { constitution: 1 }) }, { die: 6, ...f(3, { constitution: 1 }) }),
    mana: f(10, { intelligence: 3 }),
    attributeProgression: [p(1, 10, { intelligence: 1 })],
    allowedCombatXpAttributes: ['intelligence', 'charisma'],
    text: 'Mana = 10 + (Inteligência × 3)',
  },
  'Arqueiro Espectral': {
    id: 'spectral_archer',
    defense: f(0, { constitution: .4, dexterity: .2, intelligence: .4 }),
    hp: hp(f(10, { constitution: 2, dexterity: 2 }), f(6, { constitution: 1 }), { die: 8, ...f(0, { constitution: 1 }) }, { die: 4, ...f(4, { constitution: 1 }) }),
    mana: f(15, { intelligence: 1, dexterity: 2 }),
    resources: [{ id: 'foco', name: 'Foco', maximum: f(6, { intelligence: 2 }) }, { id: 'cadencia', name: 'Cadência', maximum: f(3), initial: 0 }],
    attributeProgression: [p(1, 3, { dexterity: 1 }), p(4, 10, { dexterity: 1, intelligence: 1 })],
    allowedCombatXpAttributes: ['dexterity', 'intelligence'],
    text: 'Realiza 5 ataques',
  },
  'Maestro Tático': {
    id: 'tactical_maestro',
    defense: f(0, { dexterity: .4, charisma: .4, intelligence: .2 }),
    hp: hp(f(10, { constitution: 3, charisma: 2 }), f(6, { constitution: 1 }), { die: 8, ...f(0, { constitution: 1 }) }, { die: 4, ...f(4, { constitution: 1 }) }),
    mana: f(7, { intelligence: 1, charisma: 2 }),
    resources: [{ id: 'compasso', name: 'Compasso', maximum: f(3), initial: 0 }],
    attributeProgression: [p(1, 3, { charisma: 1 }), p(4, 10, { charisma: 1, intelligence: 1 })],
    allowedCombatXpAttributes: ['charisma', 'intelligence'],
    text: 'Pulso de Ritmo',
  },
  Clérigo: {
    id: 'cleric',
    defense: f(0, { dexterity: .2, constitution: .4, faith: .4 }),
    hp: hp(f(16, { constitution: 3 }), f(7, { constitution: 1 }), { die: 10, ...f(0, { constitution: 1 }) }, { die: 6, ...f(5, { constitution: 1 }) }),
    mana: f(10, { intelligence: 1, faith: 2 }),
    attributeProgression: [p(1, 3, { faith: 1 }), p(4, 10, { faith: 1, intelligence: 1 })],
    allowedCombatXpAttributes: ['faith', 'intelligence'],
    text: 'Mana = 10 + Inteligência + (Fé × 2)',
  },
  Paladino: {
    id: 'paladin',
    defense: f(0, { dexterity: .2, constitution: .4, faith: .4 }),
    hp: hp(f(18, { constitution: 3 }), f(8, { constitution: 1 }), { die: 12, ...f(0, { constitution: 1 }) }, { die: 6, ...f(6, { constitution: 1 }) }),
    attributeProgression: [p(1, 3, { faith: 1 }), p(4, 10, { faith: 1, constitution: 1 })],
    allowedCombatXpAttributes: ['faith', 'strength', 'constitution', 'dexterity'],
    text: 'Finalizar um combate sem gastar Humanidade',
  },
  Ladino: {
    id: 'rogue',
    defense: f(0, { constitution: .7, dexterity: .3 }),
    hp: hp(f(12, { constitution: 3 }), f(5, { constitution: 1 }), { die: 8, ...f(0, { constitution: 1 }) }, { die: 4, ...f(4, { constitution: 1 }) }),
    attributeProgression: [p(1, 3, { dexterity: 1 }), p(4, 10, { dexterity: 1, intelligence: 1 })],
    allowedCombatXpAttributes: ['dexterity', 'intelligence'],
    text: '1d20 + Inteligência + (Destreza ÷ 2)',
  },
  Ranger: {
    id: 'ranger',
    defense: f(0, { constitution: .6, dexterity: .3, intelligence: .1 }),
    conditionalDefense: { enemyWithinTwoMeters: f(0, { dexterity: .6, constitution: .3, intelligence: .1 }) },
    hp: hp(f(14, { constitution: 3 }), f(6, { constitution: 1 }), { die: 10, ...f(0, { constitution: 1 }) }, { die: 4, ...f(5, { constitution: 1 }) }),
    attributeProgression: [p(1, 3, { dexterity: 1 }), p(4, 10, { dexterity: 1, intelligence: 1 })],
    allowedCombatXpAttributes: ['dexterity', 'intelligence'],
    text: 'Defesa = (Destreza × 60%) + (Constituição × 30%) + (Inteligência × 10%)',
  },
  Bardo: {
    id: 'bard',
    defense: f(0, { constitution: .5, charisma: .25, intelligence: .25 }),
    hp: hp(f(12, { constitution: 3 }), f(5, { constitution: 1 }), { die: 8, ...f(0, { constitution: 1 }) }, { die: 4, ...f(4, { constitution: 1 }) }),
    mana: f(10, { charisma: 1, intelligence: .5 }),
    attributeProgression: [p(1, 3, { charisma: 1 }), p(4, 10, { charisma: 1, constitution: 1 })],
    allowedCombatXpAttributes: ['charisma', 'constitution'],
    text: '10 + Carisma + (Inteligência ÷ 2)',
  },
  Lutador: {
    id: 'fighter',
    defense: f(0, { constitution: .4, strength: .3, dexterity: .3 }),
    hp: hp(f(18, { constitution: 3 }), f(7, { constitution: 1 }), { die: 10, ...f(0, { constitution: 1 }) }, { die: 6, ...f(5, { constitution: 1 }) }),
    attributeProgression: [p(1, 3, { strength: 1 }), p(4, 10, { strength: 1, dexterity: 1 })],
    allowedCombatXpAttributes: ['strength', 'dexterity', 'constitution'],
    text: 'Nível 9 — Sequência Avançada',
  },
  Espadachim: {
    id: 'swordsman',
    usesWeapons: true,
    defense: f(0, { dexterity: .4, constitution: .4, intelligence: .2 }),
    hp: hp(f(12, { constitution: 3, dexterity: .5 }), f(5, { constitution: 1 }), { die: 8, ...f(0, { constitution: 1 }) }, { die: 4, ...f(4, { constitution: 1 }) }),
    attributeProgression: [p(1, 3, { dexterity: 1 }), p(4, 10, { dexterity: 1, constitution: 1 })],
    combatRules: { concentration: ['total', 'divided', 'broken'], maximumOpeningAttacksPerTurn: 1, instinctiveDodgeFromLevel: 2, openingAttackFromLevel: 3, doubleOpeningAttackFromLevel: 5, doubleSlashFromLevel: 8, guardStanceFromLevel: 9 },
    text: 'Nível 9 — Postura de Guarda',
  },
};

const expectedRaces = {
  'Thri-kreen': { attributeBonuses: { dexterity: 1 }, variants: ['four_arms', 'wings'] },
  Vedalken: { variants: ['common', 'spiritual'] },
  Lizardfolk: { attributeBonuses: { strength: 1 }, statBonuses: { armorClass: 2 }, healingCapPercent: 75 },
  Genasi: { skillMinimums: { religiao: 6 }, immunities: ['fire'] },
  Bugbear: { attributeBonuses: { strength: 1, dexterity: 1 }, immunities: ['cold'] },
  Elfo: {
    attributeBonuses: { constitution: 1 },
    attributeChoice: { amount: 1, allowed: ['strength', 'dexterity', 'intelligence', 'charisma', 'faith'] },
    connection: { required: true, penaltyMasterDefined: true },
  },
};

const expectedSkills = {
  Acrobacia: { dexterity: 90, strength: 10 },
  Medicina: { intelligence: 60, constitution: 40 },
  'Percepção': { intelligence: 90, faith: 10 },
  'Intimidação': { strength: 60, constitution: 30, charisma: 10 },
  Religião: { faith: 100 },
  Furtividade: { dexterity: 70, intelligence: 30 },
};

try {
  assertDocumentRules(documentText);
  const offline = process.argv.includes('--offline');
  const catalog = offline
    ? withSystemRules({ entries: Object.keys(expectedClasses).map(name => ({ category: 'Classes', name })) })
    : await loadCatalogFromDatabase();
  const classEntries = entriesFor(catalog, 'Classes');
  const raceEntries = entriesFor(catalog, 'Racas');
  const skillEntries = entriesFor(catalog, 'Perícias');
  const systemEntries = entriesFor(catalog, 'Sistema');

  for (const [name, expected] of Object.entries(expectedClasses)) {
    const entry = findEntry(classEntries, name);
    assert.ok(entry, `Classe ausente: ${name}`);
    const metadata = metadataOf(entry);
    assert.equal(metadata?.type, 'class', `${name}: metadados de classe ausentes`);
    for (const field of ['id', 'usesWeapons', 'defense', 'hp', 'mana', 'resources', 'attributeProgression', 'allowedCombatXpAttributes', 'combatRules']) {
      if (!(field in expected)) continue;
      assert.deepEqual(metadata[field], expected[field], `${name}: ${field} diverge do documento`);
    }
    assert.ok(normalize(documentText).includes(normalize(expected.text)), `${name}: trecho não encontrado no DOCX`);
    assert.ok(normalize(entry.description).includes(normalize(expected.text)), `${name}: descrição atualizada não encontrada`);
  }

  if (offline) {
    console.log('DOCX e catálogo local conferidos: 11 classes. Nenhum acesso ao banco.');
  } else {
    auditDatabase(classEntries, raceEntries, skillEntries, systemEntries);
  }
} finally {
  await closePool();
}

function auditDatabase(classEntries, raceEntries, skillEntries, systemEntries) {
  for (const [name, expected] of Object.entries(expectedRaces)) {
    const entry = findEntry(raceEntries, name);
    assert.ok(entry, `Raça ausente: ${name}`);
    const metadata = metadataOf(entry);
    assert.equal(metadata?.type, 'race', `${name}: metadados de raça ausentes`);
    if (expected.variants) assert.deepEqual((metadata.variants || []).map((item) => item.id), expected.variants, `${name}: variantes`);
    if (expected.attributeBonuses) assert.deepEqual(metadata.attributeBonuses, expected.attributeBonuses, `${name}: atributos`);
    if (expected.statBonuses) assert.deepEqual(metadata.statBonuses, expected.statBonuses, `${name}: estatísticas`);
    if (expected.skillBonuses) assert.deepEqual(metadata.skillBonuses, expected.skillBonuses, `${name}: perícias`);
    if (expected.skillMinimums) assert.deepEqual(metadata.skillMinimums, expected.skillMinimums, `${name}: patamar de perícia`);
    if (expected.healingCapPercent) assert.equal(metadata.healingCapPercent, expected.healingCapPercent, `${name}: limite de cura`);
    if (expected.immunities) assert.deepEqual(metadata.immunities, expected.immunities, `${name}: imunidades`);
    if (expected.attributeChoice) {
      assert.equal(metadata.attributeChoice?.amount, expected.attributeChoice.amount, `${name}: valor da escolha de atributo`);
      assert.deepEqual(metadata.attributeChoice?.allowed, expected.attributeChoice.allowed, `${name}: atributos selecionáveis`);
    }
    if (expected.connection) assert.deepEqual(metadata.connection, expected.connection, `${name}: conexão racial`);
  }

  const attributeNames = {
    strength: 'forca', dexterity: 'destreza', constitution: 'constituicao',
    intelligence: 'inteligencia', charisma: 'carisma', faith: 'fe',
  };
  for (const [name, terms] of Object.entries(expectedSkills)) {
    const entry = findEntry(skillEntries, name);
    assert.ok(entry, `Perícia ausente: ${name}`);
    const description = normalize(entry.description);
    for (const [attribute, percent] of Object.entries(terms)) {
      assert.ok(description.includes(`${attributeNames[attribute]} ${percent}`), `${name}: peso de ${attribute} incorreto`);
    }
  }

  const humanityEntry = findEntry(systemEntries, 'Humanidade e Divindade');
  assert.ok(humanityEntry, 'Regra de Humanidade ausente');
  assert.ok(normalize(humanityEntry.description).includes('humanidade 10'), 'Fórmula de Resistência Divina divergente');
  const experienceEntry = findEntry(systemEntries, 'Experiencia e Nivel');
  assert.ok(experienceEntry, 'Regra de XP ausente');
  assert.ok(normalize(experienceEntry.description).includes('participacao na sessao 1'), 'XP automático de participação ausente');
  assert.ok(normalize(experienceEntry.description).includes('nivel 2 3 15 xp'), 'Custo de XP do nível 2 para 3 divergente');
  assert.ok(normalize(experienceEntry.description).includes('xp de desenvolvimento'), 'XP de Desenvolvimento ausente');
  assert.ok(normalize(experienceEntry.description).includes('20 xp o personagem recebe 1 ponto de desenvolvimento'), 'Conversão de XP em PD ausente');
  const corruptionEntry = findEntry(systemEntries, 'Corrupção e Magia Demoníaca');
  assert.ok(corruptionEntry, 'Regra de Corrupção ausente');
  assert.ok(normalize(corruptionEntry.description).includes('100 de corrupcao'), 'Faixa de 100 de Corrupção ausente');
  assert.ok(normalize(corruptionEntry.description).includes('manifestacao demoniaca'), 'Manifestação Demoníaca ausente');
  const techniquesEntry = findEntry(systemEntries, 'Técnicas de Combate Geral');
  assert.ok(techniquesEntry, 'Regra de Técnicas de Combate ausente');
  assert.ok(normalize(techniquesEntry.description).includes('treina la fora de combate'), 'Treinamento de técnicas fora de combate ausente');
  assert.ok(normalize(techniquesEntry.description).includes('uso limitado por combate'), 'Limite de uso por combate ausente');
  assert.ok(normalize(techniquesEntry.description).includes('recarga em turnos'), 'Recarga em turnos ausente');
  assert.equal(metadataOf(techniquesEntry)?.learnOutsideCombatOnly, true, 'Metadados das Técnicas de Combate ausentes');

  const unsupported = classEntries
    .filter((entry) => !metadataOf(entry))
    .map((entry) => entry.name)
    .sort();
  const unsupportedRaces = raceEntries
    .filter((entry) => !metadataOf(entry))
    .map((entry) => entry.name)
    .sort();

  console.log(`Auditoria do DOCX concluída: ${Object.keys(expectedClasses).length} classes, ${Object.keys(expectedRaces).length} raças, ${Object.keys(expectedSkills).length} perícias, Técnicas de Combate, Humanidade, Corrupção e XP corretos.`);
  console.log(`Classes de catálogo sem regras jogáveis: ${unsupported.join(', ') || 'nenhuma'}.`);
  console.log(`Raças de catálogo sem regras jogáveis: ${unsupportedRaces.join(', ') || 'nenhuma'}.`);
}

function loadSystemDocument() {
  const scriptDirectory = path.dirname(fileURLToPath(import.meta.url));
  const documentPath = process.env.RPG_SYSTEM_DOCUMENT
    || path.resolve(scriptDirectory, '../../RPG SISTEMA V0.5.2 Beta (N oficial).docx');
  if (!fs.existsSync(documentPath)) {
    throw new Error(`Documento oficial não encontrado: ${documentPath}`);
  }
  const xml = new AdmZip(documentPath).readAsText('word/document.xml');
  return xml
    .replace(/<w:tab\/?\s*>/g, ' ')
    .replace(/<w:br\/?\s*>/g, '\n')
    .replace(/<\/w:p>/g, '\n')
    .replace(/<[^>]+>/g, '')
    .replace(/&amp;/g, '&')
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&quot;/g, '"')
    .replace(/&apos;/g, "'")
    .replace(/\s+/g, ' ')
    .trim();
}

function assertDocumentRules(text) {
  const normalized = normalize(text);
  const required = [
    'barbaro', 'mago', 'arqueiro espectral', 'maestro tatico', 'clerigo',
    'paladino', 'ladino', 'ranger', 'bardo', 'lutador', 'espadachim', 'thri-kreen',
    'vedalken', 'lizardfolk', 'genasi', 'bugbear', 'elfos',
    'tecnicas de combate geral', 'treina la fora de combate',
    'bonus de dano divino divindade 20',
    'defesa destreza 60 constituicao 30 inteligencia 10',
    'comecam o game com 1 em forca 1 em destreza e 1 em furtividade',
    'comecam o game com religiao 2',
  ];
  const missing = required.filter((value) => !normalized.includes(normalize(value)));
  assert.deepEqual(missing, [], `O documento oficial mudou ou está incompleto: ${missing.join(', ')}`);
}

function entriesFor(catalog, category) {
  return catalog.entries.filter((entry) => normalize(entry.category) === normalize(category));
}

function findEntry(entries, name) {
  return entries.find((entry) => normalize(entry.name) === normalize(name));
}

function metadataOf(entry) {
  if (entry?.metadata && Object.keys(entry.metadata).length) return entry.metadata;
  const match = String(entry?.description || '').match(/<!-- RPG_RULES_JSON_START -->([\s\S]*?)<!-- RPG_RULES_JSON_END -->/);
  if (!match) return null;
  return JSON.parse(match[1].trim());
}

function normalize(value) {
  return String(value).normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/[^a-z0-9]+/g, ' ').trim();
}

function loadDotEnv() {
  const path = new URL('../.env', import.meta.url);
  if (!fs.existsSync(path)) return;
  for (const line of fs.readFileSync(path, 'utf8').split(/\r?\n/)) {
    const trimmed = line.trim();
    if (!trimmed || trimmed.startsWith('#')) continue;
    const index = trimmed.indexOf('=');
    if (index < 0) continue;
    const name = trimmed.slice(0, index).trim();
    if (!process.env[name]) process.env[name] = trimmed.slice(index + 1).trim();
  }
}
