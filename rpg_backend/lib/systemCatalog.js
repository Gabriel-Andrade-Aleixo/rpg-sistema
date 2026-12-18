import { readFileSync } from 'node:fs';
import { classes } from '../data/class-rules.js';
import { normalizeText, replaceMetadataBlock } from './catalogStore.js';

const document = JSON.parse(readFileSync(new URL('../data/document-rules.json', import.meta.url), 'utf8'));
export const rulesVersion = '0.5.2-beta';

export function classDescription(name, metadata) {
  return replaceMetadataBlock(document.Classes[name].join('\n'), metadata);
}

// Serve the same formulas and text to both clients before a catalog sync.
// Never replace a newer or explicitly versioned campaign rule.
export function withSystemRules(catalog) {
  const names = new Map(Object.keys(classes).map(name => [normalizeText(name), name]));
  const missing = new Set(['Sistema de Magias', 'Turnos e Rodadas']);
  const entries = catalog.entries.map(entry => {
    const category = normalizeText(entry.category);
    const name = category === 'classes' ? names.get(normalizeText(entry.name)) : entry.name;
    if (category === 'sistema') missing.delete(name);
    if (entry.metadata?.rulesVersion) return entry;
    if (category === 'classes' && name) {
      const rule = classes[name];
      if (entry.metadata?.id && entry.metadata.id !== rule.id) return entry;
      const metadata = { ...entry.metadata, schemaVersion: 1, type: 'class', ...rule, rulesVersion };
      return { ...entry, metadata, description: classDescription(name, metadata) };
    }
    if (category === 'sistema' && ['Humanidade e Divindade', 'Sorte', 'Sistema de Magias', 'Turnos e Rodadas'].includes(name)) {
      return { ...entry, description: document.Sistema[name].join('\n') };
    }
    return entry;
  });
  for (const name of missing) {
    entries.push({
      id: 'system_' + normalizeText(name).replaceAll(' ', '_'), category: 'Sistema', name,
      description: document.Sistema[name].join('\n'), labels: [], attachments: [], metadata: { rulesVersion },
    });
  }
  return { ...catalog, entries, rulesVersion };
}
