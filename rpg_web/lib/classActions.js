import { changeHumanity, faithDamageBonus } from './humanity.js';
import { demonicDamageBonus, demonicSpellCost, isDemonicSpell } from './corruption.js';

function cannotAct(character) {
  return character.resources?.humanity === 0 || character.resources?.unconscious === 1;
}

export const spectralInfusions = [
  { id: 'precision', name: 'Precisão', manaCost: 1, focusCost: 0, effect: '+2 no teste de ataque (+1 quando aplicada em mais de um ataque) e ignora penalidades leves.' },
  { id: 'impact', name: 'Impacto', manaCost: 2, focusCost: 0, effect: '+1 dano; com 3 Cadência, +2 dano.' },
  { id: 'piercing', name: 'Perfurante', manaCost: 2, focusCost: 0, effect: 'Ignora redução leve/moderada e, com 3 Cadência, forte. Não ignora imunidades.' },
  { id: 'kinetic', name: 'Cinética', manaCost: 1, focusCost: 0, effect: 'Empurra 1 m ou reduz o movimento em 1 m por 2 rodadas.' },
  { id: 'spectral', name: 'Espectral', manaCost: 2, focusCost: 0, effect: 'Ao acertar, pode encadear até 2 ataques em outros alvos a até 6m; os ataques extras não recebem infusão.' },
];

export const spectralSpellPresets = [
  { name: 'Flecha Mágica', type: 'Espectral', topic: 'Flecha Mágica', description: 'Manifestação: 1 PM para 2d4, 3 PM para 2d6 ou 6 PM para 2d8.', damage: '2d4', range: 'Alcance do arco', manaCost: 1, focusCost: 0, humanityCost: 0, actionType: 'spectral_arrow', actionId: 'spectral_arrow' },
  ...spectralInfusions.map((infusion) => ({ name: `Infusão: ${infusion.name}`, type: 'Espectral', topic: 'Flecha Mágica · Aprimoramentos', description: infusion.effect, damage: infusion.id === 'impact' ? '2d4 +1; com 3 Cadência, 2d4 +2' : infusion.id === 'spectral' ? '2d4; até 2 ataques encadeados' : '2d4', range: 'Alcance do arco', manaCost: infusion.manaCost, focusCost: infusion.focusCost, humanityCost: 0, actionType: 'spectral_infusion', actionId: infusion.id })),
];

export const arrowCosts = { 4: 1, 6: 3, 8: 6 };

export function magicArrowDamage(firstDie = null, secondDie = null, sides = 4) {
  const d1 = firstDie === null ? Math.floor(Math.random() * sides) + 1 : Math.min(sides, Math.max(1, Number(firstDie) || 1));
  const d2 = secondDie === null ? Math.floor(Math.random() * sides) + 1 : Math.min(sides, Math.max(1, Number(secondDie) || 1));
  return { dice: [d1, d2], total: d1 + d2 };
}

export function infusionManaCost(infusion, cadence = 0, attacksThisTurn = 1) {
  const cadenceReduction = Number(cadence) >= 3 ? 1 : 0;
  const multipleAttackPenalty = Number(attacksThisTurn) >= 3 ? 1 : 0;
  return Math.max(1, Number(infusion.manaCost) - cadenceReduction + multipleAttackPenalty);
}

export function infusionDamage(infusion, baseDamage, cadence = 0, cadenceDamage = 0) {
  const base = Math.max(0, Number(baseDamage) || 0);
  const cadenceBonus = Number(cadence) >= 3 ? Math.max(0, Number(cadenceDamage) || 0) : 0;
  if (infusion.id === 'impact') return { hit: base + (cadence >= 3 ? 2 : 1) + cadenceBonus, miss: 0, cadenceBonus };
  return { hit: base + cadenceBonus, miss: 0, cadenceBonus };
}

function actionRecord(name, manaSpent, focusSpent, humanitySpent, result = '') {
  return { id: `action_${Date.now()}_${Math.random().toString(16).slice(2)}`, name, manaSpent, focusSpent, humanitySpent, result, createdAt: new Date().toISOString() };
}

export function useInfusion(character, infusion, { baseDamage = 0, sides = 4, attacksThisTurn = 1, successful = true, critical = false, spellId = '' } = {}) {
  if (cannotAct(character)) return { character, error: 'O personagem não está no controle do corpo.' };
  const cadence = Number(character.resources?.cadenciaCurrent || 0);
  const used = Number(character.resources?.infusionsThisTurn || 0);
  const limit = Math.min(4, Math.max(1, Number(attacksThisTurn) || 1));
  if (used >= limit) return { character, error: `Limite de ${limit} infusão(ões) neste turno.` };
  if (infusion.id === 'spectral' && character.resources?.spectralInfusionUsedThisTurn) return { character, error: 'A Infusão Espectral só pode ser usada em uma flecha por turno.' };
  if (!arrowCosts[sides] || !Number.isInteger(Number(baseDamage)) || baseDamage < 2 || baseDamage > 2 * sides) {
    return { character, error: 'Informe um resultado válido para os dois dados da flecha.' };
  }
  const manaCost = arrowCosts[sides] + infusionManaCost(infusion, cadence, attacksThisTurn);
  const focusCost = infusion.focusCost;
  if (Number(character.resources?.focoCurrent || 0) < focusCost) return { character, error: 'Foco insuficiente.' };
  const cadenceRoll = cadence >= 3 ? Math.floor(Math.random() * (critical ? 8 : 4)) + 1 : 0;
  const damage = infusionDamage(infusion, baseDamage, cadence, cadenceRoll);
  const first = !character.resources?.spectralAttacks;
  const precision = infusion.id === 'precision';
  const attackBonus = (precision ? (character.resources?.precisionUsed ? 1 : 2) : 0)
    + (cadence >= 2 ? Number(first) + Number(character.level >= 3) : 0);
  const chain = infusion.id === 'spectral' && successful ? 2 : 0;
  const cadenceEffect = ' · Flecha 2d' + sides + '.';
  const damageEffect = successful && baseDamage > 0 ? ` Dano no acerto: ${damage.hit}.${damage.cadenceBonus ? ` Cadência +${damage.cadenceBonus}.` : ''}` : '';
  const mana = spendManaOrHealth(character, manaCost);
  return {
    character: {
      ...mana.character,
      resources: { ...mana.character.resources, focoCurrent: Number(character.resources?.focoCurrent || 0) - focusCost, spectralAttacks: Number(character.resources?.spectralAttacks || 0) + 1, precisionUsed: precision ? 1 : (character.resources?.precisionUsed || 0), infusionsThisTurn: used + 1, spectralInfusionUsedThisTurn: Number(infusion.id === 'spectral' || Boolean(character.resources?.spectralInfusionUsedThisTurn)), cadenciaCurrent: successful ? Math.min(3, cadence + 1) : cadence },
      spells: (character.spells || []).map((spell) => spell.id === spellId ? { ...spell, successfulUses: Number(spell.successfulUses || 0) + (successful ? 1 : 0) } : spell),
      actionHistory: [actionRecord(`Flecha Mágica · Infusão ${infusion.name}`, manaCost, focusCost, 0, `${successful ? 'Sucesso' : 'Falha'}. ${infusion.effect}${attackBonus ? ` Bônus de acerto +${attackBonus}.` : ''}${chain ? ` Até ${chain} ataques encadeados.` : ''}${cadenceEffect}${damageEffect}${mana.healthSpent ? ` Mana insuficiente: ${mana.healthSpent} de Vida consumida.` : ''}`), ...(character.actionHistory || [])].slice(0, 30),
    },
    error: '',
    damage,
    attackBonus,
    chainAttacks: chain,
  };
}

export function advanceSpectralTurn(character, { attacked = true, tookDamage = false } = {}) {
  const cadence = Number(character.resources?.cadenciaCurrent || 0);
  if (tookDamage) return { ...character, resources: { ...character.resources, cadenciaCurrent: Math.max(0, cadence - 1) } };
  return { ...character, resources: { ...character.resources, spectralAttacks: 0, precisionUsed: 0, infusionsThisTurn: 0, spectralInfusionUsedThisTurn: 0, cadenciaCurrent: !attacked ? Math.max(0, cadence - 1) : cadence, focoCurrent: Math.min(Number(character.resources?.focoMax || 0), Number(character.resources?.focoCurrent || 0) + 2) } };
}

export function useMagicArrow(character, spell, { successful = true, dice = null, sides = 4, critical = false } = {}) {
  if (cannotAct(character)) return { character, error: 'O personagem não está no controle do corpo.' };
  const cost = arrowCosts[sides];
  if (!cost) return { character, error: 'Potência de flecha inválida.' };
  const mana = spendManaOrHealth(character, cost);
  const damage = dice || magicArrowDamage(null, null, sides);
  const cadence = Number(character.resources?.cadenciaCurrent || 0);
  const bonus = successful && cadence >= 3 ? Math.floor(Math.random() * (critical ? 8 : 4)) + 1 : 0;
  const attackBonus = cadence >= 2 ? Number(!character.resources?.spectralAttacks) + Number(character.level >= 3) : 0;
  return {
    character: {
      ...mana.character,
      resources: { ...character.resources, spectralAttacks: Number(character.resources?.spectralAttacks || 0) + 1, cadenciaCurrent: successful ? Math.min(3, cadence + 1) : cadence },
      spells: (character.spells || []).map((item) => item.id === spell.id ? { ...item, successfulUses: Number(item.successfulUses || 0) + (successful ? 1 : 0) } : item),
      actionHistory: [actionRecord('Flecha Mágica', cost, 0, 0, `${successful ? 'Sucesso' : 'Falha'} · 2d${sides} = ${damage.dice.join(' + ')} = ${damage.total} · Cadência +${bonus} · ${successful ? damage.total + bonus : 0} de dano · Acerto +${attackBonus}`), ...(character.actionHistory || [])].slice(0, 30),
    },
    error: '',
    damage: { ...damage, total: successful ? damage.total + bonus : 0 },
    attackBonus,
  };
}

export function useSpell(character, spell, successful, criticalFailure = false) {
  if (cannotAct(character)) return { character, error: 'O personagem não está no controle do corpo.' };
  if (character.resources?.rage) return { character, error: 'Encerre a Fúria antes de conjurar.' };
  const demonic = isDemonicSpell(spell);
  const divine = String(spell.type || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase() === 'divina';
  const halfCost = !successful && !criticalFailure;
  const cost = value => Math.floor(Number(value || 0) / (halfCost ? 2 : 1));
  const humanityCost = divine && character.resources?.humanity <= 10 ? 0 : cost(spell.humanityCost);
  const manaCost = cost(demonic ? demonicSpellCost(character, spell.manaCost) : spell.manaCost);
  const corruptionBonus = demonic ? demonicDamageBonus(character) : 0;
  const divineBonus = divine ? faithDamageBonus(character) : 0;
  const requiredReligion = Number(spell.degree || spell.level || 0);
  if (divine && requiredReligion > religionGrade(character)) return { character, error: `Religião ${requiredReligion} é necessária para usar esta magia.` };
  if (Number(character.resources?.focoCurrent || 0) < Number(spell.focusCost || 0)) return { character, error: 'Foco insuficiente.' };
  if (Number(character.resources?.humanity ?? 100) < humanityCost) return { character, error: 'Humanidade insuficiente.' };
  const mana = spendManaOrHealth(character, manaCost);
  let next = { ...mana.character, resources: { ...mana.character.resources, focoCurrent: Number(character.resources?.focoCurrent || 0) - Number(spell.focusCost || 0) } };
  if (humanityCost) next = changeHumanity(next, -humanityCost, `Magia: ${spell.name}`);
  next.spells = (next.spells || []).map((item) => item.id === spell.id ? { ...item, successfulUses: Number(item.successfulUses || 0) + (successful ? 1 : 0) } : item);
  const corruptionEffect = demonic && corruptionBonus ? ` · dano demoníaco +${corruptionBonus}` : '';
  const divineEffect = divine && divineBonus ? ` · dano divino +${divineBonus} (5% da Divindade)` : '';
  next.actionHistory = [actionRecord(spell.name, manaCost, Number(spell.focusCost || 0), Number(character.resources?.humanity ?? 100) - Number(next.resources?.humanity ?? 100), `${successful ? 'Sucesso' : criticalFailure ? 'Falha crítica' : 'Falha'}${corruptionEffect}${divineEffect}${mana.healthSpent ? ` · ${mana.healthSpent} de Vida consumida por falta de Mana` : ''}`), ...(next.actionHistory || [])].slice(0, 30);
  return { character: next, error: '', damageBonus: corruptionBonus + divineBonus };
}

export function religionValue(character) {
  const faith = Number(character.attributes?.faith || 0) + (character.modifiers || []).filter((item) => item.targetType === 'attribute' && item.targetId === 'faith').reduce((sum, item) => sum + Number(item.value || 0), 0);
  const minimum = (character.modifiers || []).filter((item) => item.targetType === 'skillMinimum' && String(item.targetId || '').includes('relig')).reduce((value, item) => Math.max(value, Number(item.value || 0)), 0);
  return Math.max(0, Math.floor(faith), minimum, Number(character.skillBonuses?.religiao || 0) + Math.floor(faith));
}

export function religionGrade(character) {
  const value = religionValue(character);
  return value >= 10 ? 3 : value >= 6 ? 2 : 1;
}

function spendManaOrHealth(character, cost) {
  const mana = Math.max(0, Number(character.currentMana || 0));
  const healthSpent = Math.max(0, Number(cost || 0) - mana);
  return { healthSpent, character: { ...character, currentMana: Math.max(0, mana - cost), currentHp: Math.max(0, Number(character.currentHp || 0) - healthSpent) } };
}
