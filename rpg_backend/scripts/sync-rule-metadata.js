import fs from 'node:fs';
import { classes } from '../data/class-rules.js';
import { classDescription, rulesVersion } from '../lib/systemCatalog.js';

import { closePool } from '../lib/postgres.js';
import {
  loadCatalogFromDatabase,
  normalizeText,
  replaceMetadataBlock,
  upsertCatalogEntry,
} from '../lib/catalogStore.js';

loadDotEnv();

const races = {
  'Thri-kreen': {
    id: 'thri_kreen', attributeBonuses: { dexterity: 1 }, traits: ['Resistência a calor', 'Vulnerabilidade a ataques congelantes'],
    variants: [
      { id: 'four_arms', name: 'Quatro braços', skillRollBonuses: { furtividade: 1 }, traits: ['Ambidestria', 'Pode usar duas armas em cada mão; não pode usar dois arcos longos'] },
      { id: 'wings', name: 'Asas', attributeRollBonuses: { dexterity: 1 }, traits: ['Possui asas'] },
    ],
  },
  Vedalken: {
    id: 'vedalken', variants: [
      { id: 'common', name: 'Comum' },
      { id: 'spiritual', name: 'Espiritual', attributeBonuses: { intelligence: 1 }, skillBonuses: { percepcao: 1 }, abilities: ['Conversar com espíritos'] },
    ],
  },
  Lizardfolk: {
    id: 'lizardfolk', attributeBonuses: { strength: 1 }, statBonuses: { armorClass: 2 },
    healingCapPercent: 75,
    environmentEffects: [{ environment: 'gelo', movementModifier: -2 }],
    traits: ['Levanta mais peso que o normal', 'Em regiões geladas perde 2m de deslocamento', 'Curas leves e médias recuperam no máximo 75% da vida; descanso longo cura tudo'],
  },
  Genasi: {
    id: 'genasi', skillMinimums: { religiao: 6 }, immunities: ['fire'],
    conditionalCosts: [{ resource: 'humanity', condition: 'without_sunlight', masterDefined: true }],
    traits: ['Começa no grau Religião 2 (valor mínimo 6)', 'Imunidade a fogo', 'Maior custo de humanidade sem luz solar; valor definido pelo Mestre', 'Família rica pode começar com artefato religioso de nível 2'],
  },
  Bugbear: {
    id: 'bugbear', attributeBonuses: { strength: 1, dexterity: 1 },
    immunities: ['cold'], damageReduction: [{ type: 'physical', value: 1 }],
    conditionalRollBonuses: [{ targetType: 'skillRoll', targetId: 'furtividade', value: 1, condition: 'dark_or_night' }],
    environmentEffects: [{ environment: 'quente', movementModifier: -2 }],
    statusEffects: [{ status: 'blinded', damagePerTurn: '1d4', damageType: 'physical' }],
    traits: ['Visão no escuro', '+1 Furtividade somente à noite ou em local escuro', '-1 dano físico recebido', 'Imunidade ao frio', 'Em local quente perde 2m de deslocamento', 'Cegueira causa 1d4 de dano físico por turno'],
  },
  Elfo: {
    id: 'elf', attributeBonuses: { constitution: 1 },
    attributeChoice: {
      id: 'versatile_attribute', amount: 1,
      allowed: ['strength', 'dexterity', 'intelligence', 'charisma', 'faith'],
    },
    connection: { required: true, penaltyMasterDefined: true },
    traits: ['Longevidade: +1 Constituição', 'Versatilidade: escolha outro atributo para receber +1', 'Cria uma conexão poderosa com algo, alguém ou algum ser', 'Separar-se da conexão aplica penalidade definida pelo Mestre conforme a força do vínculo'],
  },
};

const systemRules = {
  'Técnicas de Combate Geral': {
    schemaVersion: 1,
    type: 'system_rule',
    id: 'general_combat_techniques',
    learnOutsideCombatOnly: true,
    eligibility: { withoutMana: true, weaponUser: true },
    costs: ['none', 'once_per_combat', 'cooldown'],
  },
};

try {
  await updateEntries('Classes', classes, 'class');
  await updateEntries('Racas', races, 'race');
  await updateSystemEntries(systemRules);
  console.log(`Metadados sincronizados: ${Object.keys(classes).length} classes, ${Object.keys(races).length} raças e Técnicas de Combate.`);
} finally {
  await closePool();
}

async function updateSystemEntries(rules) {
  const catalog = await loadCatalogFromDatabase();
  const entries = catalog.entries.filter((entry) => normalizeText(entry.category) === normalizeText('Sistema'));
  for (const [name, metadata] of Object.entries(rules)) {
    const existing = entries.find((entry) => normalizeText(entry.name) === normalizeText(name));
    const description = replaceMetadataBlock(existing?.description || `# ${name}`, metadata);
    await upsertCatalogEntry('Sistema', {
      name,
      description,
      labels: [{ id: 'label_system_rule', name: 'Regra do Sistema', color: 'purple' }],
      metadata,
    });
  }
}

async function updateEntries(categoryName, rules, type) {
  const catalog = await loadCatalogFromDatabase();
  const entries = catalog.entries.filter((entry) => normalizeText(entry.category) === normalizeText(categoryName));
  for (const [name, rule] of Object.entries(rules)) {
    const existing = entries.find((entry) => normalizeText(entry.name) === normalizeText(name));
    const metadata = { schemaVersion: 1, type, ...rule, rulesVersion };
    const description = type === 'class'
      ? classDescription(name, metadata)
      : replaceMetadataBlock(existing?.description || `# ${name}`, metadata);
    await upsertCatalogEntry(categoryName, {
      name,
      description,
      labels: [{ id: `label_${type}`, name: type === 'class' ? 'Classe' : 'Raça', color: type === 'class' ? 'blue' : 'green' }],
      metadata,
    });
  }
}

function loadDotEnv() {
  const path = new URL('../.env', import.meta.url);
  if (!fs.existsSync(path)) return;
  for (const line of fs.readFileSync(path, 'utf8').split(/\r?\n/)) {
    const trimmed = line.trim(); if (!trimmed || trimmed.startsWith('#')) continue;
    const index = trimmed.indexOf('='); if (index < 0) continue;
    const name = trimmed.slice(0, index).trim(); if (!process.env[name]) process.env[name] = trimmed.slice(index + 1).trim();
  }
}
