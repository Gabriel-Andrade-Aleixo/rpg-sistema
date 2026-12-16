export function humanityValue(character) {
  return clamp(character?.resources?.humanity ?? 100, 0, 100);
}

export function divinityValue(character) {
  return clamp(100 - humanityValue(character), 0, 100);
}

export function humanityStatus(character, classEntry = null) {
  const humanity = humanityValue(character);
  if (humanity === 0) return { name: 'Manifestação Divina Total', description: 'Personagem injogável. Só pode ser ferido por Magia Divina e sofre 1d20 + 2 por falha de recuperação a cada turno.', difficulty: null, playable: false };
  if (humanity === 1) return { name: 'Estado de Avatar', description: 'CA +6 contra ataques não divinos. Teste a cada turno; falha reduz a Humanidade para 0.', difficulty: 19, playable: true };
  if (humanity <= 10) return { name: 'Humanidade crítica', description: 'Apenas Milagres reduzem Humanidade. Os bônus divinos continuam escalando.', difficulty: 19, playable: true };
  if (humanity <= 25) return { name: 'Domínio divino severo', description: 'Falha pode provocar possessão temporária.', difficulty: 18, playable: true };
  if (humanity <= 50) return { name: 'Influência divina', description: 'Magias Divinas recebem +5% da Divindade em dano e bônus de acerto pela Divindade.', difficulty: 18, playable: true };
  if (humanity > 80) return { name: 'Humanidade plena', description: 'Sem influência divina suficiente para exigir teste de resistência.', difficulty: null, playable: true };
  const className = normalize(classEntry?.name || '');
  const divineClass = className === 'clerigo' || className === 'paladino';
  return { name: 'Humanidade estável', description: 'Transformações mínimas e sem bônus ofensivos especiais.', difficulty: divineClass ? 15 : 17, playable: true };
}

export function humanityResistanceBonus(character) {
  return Math.floor(humanityValue(character) / 10);
}

export function divineAccuracyBonus(character) {
  if (!hasFaithDamageBonus(character)) return 0;
  return Math.min(5, Math.floor(divinityValue(character) / 15));
}

export function hasFaithDamageBonus(character) {
  const humanity = humanityValue(character);
  return humanity >= 1 && humanity <= 50;
}

export function faithDamageBonus(character) {
  if (!hasFaithDamageBonus(character)) return 0;
  return Math.floor(divinityValue(character) * .05);
}

export function changeHumanity(character, delta, reason = '') {
  if (delta > 0 && humanityValue(character) <= 1) return character;
  return recordHumanity(character, delta, reason);
}

function recordHumanity(character, delta, reason) {
  const beforeHumanity = humanityValue(character);
  const beforeDivinity = divinityValue(character);
  const afterHumanity = clamp(beforeHumanity + Number(delta || 0), beforeHumanity > 1 ? 1 : 0, 100);
  const actualChange = afterHumanity - beforeHumanity;
  if (!actualChange) return character;
  const afterDivinity = clamp(beforeDivinity - actualChange, 0, 100);
  const record = {
    id: `humanity_${Date.now()}_${Math.random().toString(16).slice(2)}`,
    humanityBefore: beforeHumanity,
    humanityAfter: afterHumanity,
    divinityBefore: beforeDivinity,
    divinityAfter: afterDivinity,
    reason: reason.trim() || 'Ajuste definido pelo mestre',
    createdAt: new Date().toISOString(),
  };
  return {
    ...character,
    resources: { ...character.resources, humanity: afterHumanity, divinity: afterDivinity },
    humanityHistory: [record, ...(character.humanityHistory || [])],
  };
}

export function recoveryDifficulty({ resources }) {
  return 18 - (resources.recoveryFailures || 0) - (resources.allyFailures || 0);
}

export function manifestationAction(character, action, value) {
  const { currentHp, maxHp } = character;
  const resources = { ...character.resources };
  if (humanityValue(character) !== 0 || resources.dead || currentHp <= -maxHp ||
      !Number.isInteger(value) || value < 1 || (action !== 'damage' && value > 20)) return character;
  if (action === 'turn' || action === 'damage') {
    if (action === 'turn' && resources.recoveryReady) return character;
    const damage = value + (action === 'turn' ? 2 * (resources.recoveryFailures || 0) : 0);
    const hp = Math.max(-maxHp, currentHp - damage);
    resources.dead = Number(hp <= -maxHp);
    if (action === 'turn' || resources.dead) resources.recoveryReady = Number(hp <= 0 && !resources.dead);
    return { ...character, currentHp: hp, resources };
  }
  if (currentHp > 0 || !['self', 'ally'].includes(action) || (action === 'self' && !resources.recoveryReady)) return character;
  if (value < recoveryDifficulty(character)) {
    const key = action === 'self' ? 'recoveryFailures' : 'allyFailures';
    resources[key] = (resources[key] || 0) + 1;
    if (action === 'self') resources.recoveryReady = 0;
    return { ...character, resources };
  }
  Object.assign(resources, { unconscious: 1, recoveryReady: 0, recoveryFailures: 0, allyFailures: 0, deathFailures: 0, deathSuccesses: 0 });
  return recordHumanity({ ...character, currentHp: 1, currentMana: 0, resources }, 100, 'Recuperação do receptáculo');
}

function clamp(value, minimum, maximum) {
  return Math.min(maximum, Math.max(minimum, Number(value) || 0));
}

function normalize(value) {
  return String(value).normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().trim();
}
