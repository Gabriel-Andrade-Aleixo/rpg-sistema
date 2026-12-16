const f = (base, terms = {}) => ({ base, terms });
const hp = (initial, fixed, roll, hybrid) => ({ initial, perLevel: { fixed, roll, hybrid } });
const progression = (from, to, grants) => ({ from, to, perLevel: grants });

export const classes = {
  Bárbaro: {
    id: 'barbarian', legacyHybridOnly: true, defense: f(0, { dexterity: .5, constitution: .5 }),
    hp: hp(f(20, { constitution: 3 }), f(8, { constitution: 1 }), { die: 12, ...f(0, { constitution: 1 }) }, { die: 6, ...f(6, { constitution: 1 }) }),
    attributeProgression: [progression(1, 3, { constitution: 1 }), progression(4, 10, { strength: 1, constitution: 1 })],
    allowedCombatXpAttributes: ['strength', 'constitution', 'dexterity'],
  },
  Mago: {
    id: 'mage', legacyHybridOnly: true, defense: f(0, { dexterity: .4, constitution: .4, intelligence: .2 }),
    hp: hp(f(10, { constitution: 3 }), f(7, { constitution: 1 }), { die: 10, ...f(0, { constitution: 1 }) }, { die: 6, ...f(3, { constitution: 1 }) }),
    mana: f(10, { intelligence: 3 }),
    attributeProgression: [progression(1, 10, { intelligence: 1 })],
    allowedCombatXpAttributes: ['intelligence', 'charisma'],
  },
  'Arqueiro Espectral': {
    id: 'spectral_archer', legacyHybridOnly: true, defense: f(0, { constitution: .4, dexterity: .2, intelligence: .4 }),
    usesWeapons: true,
    hp: hp(f(10, { constitution: 2, dexterity: 2 }), f(6, { constitution: 1 }), { die: 8, ...f(0, { constitution: 1 }) }, { die: 4, ...f(4, { constitution: 1 }) }),
    mana: f(15, { intelligence: 1, dexterity: 2 }), resources: [{ id: 'foco', name: 'Foco', maximum: f(6, { intelligence: 2 }) }, { id: 'cadencia', name: 'Cadência', maximum: f(3), initial: 0 }],
    actions: [
      { id: 'infusion_precision', name: 'Flecha de Precisão', manaCost: 1, focusCost: 0, damage: 'dano da flecha', effect: '+2 no teste de ataque; ignora penalidades leves' },
      { id: 'infusion_impact', name: 'Flecha de Impacto', manaCost: 2, focusCost: 0, damage: 'dano base +1; dano base +2 com 3 Cadência', effect: '+1 dano; +2 dano com 3 Cadência' },
      { id: 'infusion_piercing', name: 'Flecha Perfurante', manaCost: 2, focusCost: 0, damage: 'dano da flecha', effect: 'Ignora redução leve/moderada e, com 3 Cadência, forte. Não ignora imunidades.' },
      { id: 'infusion_kinetic', name: 'Flecha Cinética', manaCost: 1, focusCost: 0, damage: 'dano da flecha', effect: 'Empurra 1 m ou reduz o movimento em 1 m por 2 rodadas' },
      { id: 'infusion_spectral', name: 'Flecha Espectral', manaCost: 2, focusCost: 0, damage: 'dano base; até 2 ataques encadeados', effect: 'Ao acertar, pode atacar outro alvo a até 6m, no máximo 2 vezes e sem outras infusões' },
    ],
    infusionRules: { maximumPerTurn: 4, maximumPerAttack: 1, cadence2: '+1 no primeiro ataque; a partir do nível 3, +1 em todos os ataques', cadence3: '-1 PM, mínimo 1; +1d4 de dano, ou +1d8 em crítico', threeOrMoreAttacks: '+1 PM' },
    attributeProgression: [progression(1, 3, { dexterity: 1 }), progression(4, 10, { dexterity: 1, intelligence: 1 })],
    allowedCombatXpAttributes: ['dexterity', 'intelligence'],
  },
  'Maestro Tático': {
    id: 'tactical_maestro', legacyHybridOnly: true, defense: f(0, { dexterity: .4, charisma: .4, intelligence: .2 }),
    hp: hp(f(10, { constitution: 3, charisma: 2 }), f(6, { constitution: 1 }), { die: 8, ...f(0, { constitution: 1 }) }, { die: 4, ...f(4, { constitution: 1 }) }),
    mana: f(7, { intelligence: 1, charisma: 2 }), resources: [{ id: 'compasso', name: 'Compasso', maximum: f(3), initial: 0 }],
    attributeProgression: [progression(1, 3, { charisma: 1 }), progression(4, 10, { charisma: 1, intelligence: 1 })],
    allowedCombatXpAttributes: ['charisma', 'intelligence'],
  },
  Clérigo: {
    id: 'cleric', legacyHybridOnly: true, defense: f(0, { dexterity: .2, constitution: .4, faith: .4 }),
    hp: hp(f(16, { constitution: 3 }), f(7, { constitution: 1 }), { die: 10, ...f(0, { constitution: 1 }) }, { die: 6, ...f(5, { constitution: 1 }) }),
    mana: f(10, { intelligence: 1, faith: 2 }),
    divineResistance: { formula: '1d20 + floor(Humanidade / 10)', difficulty: [{ from: 81, to: 100, value: null }, { from: 51, to: 80, value: 15 }, { from: 26, to: 50, value: 18 }, { from: 11, to: 25, value: 18 }, { from: 1, to: 10, value: 19 }] },
    attributeProgression: [progression(1, 3, { faith: 1 }), progression(4, 10, { faith: 1, intelligence: 1 })],
    allowedCombatXpAttributes: ['faith', 'intelligence'],
  },
  Paladino: {
    id: 'paladin', defense: f(0, { dexterity: .2, constitution: .4, faith: .4 }),
    usesWeapons: true,
    hp: hp(f(18, { constitution: 3 }), f(8, { constitution: 1 }), { die: 12, ...f(0, { constitution: 1 }) }, { die: 6, ...f(6, { constitution: 1 }) }),
    divineResistance: { formula: '1d20 + floor(Humanidade / 10)', difficulty: [{ from: 81, to: 100, value: null }, { from: 51, to: 80, value: 15 }, { from: 26, to: 50, value: 18 }, { from: 11, to: 25, value: 18 }, { from: 1, to: 10, value: 19 }] },
    attributeProgression: [progression(1, 3, { faith: 1 }), progression(4, 10, { faith: 1, constitution: 1 })],
    allowedCombatXpAttributes: ['faith', 'strength', 'constitution', 'dexterity'],
  },
  Ladino: {
    id: 'rogue', defense: f(0, { constitution: .7, dexterity: .3 }),
    usesWeapons: true,
    hp: hp(f(12, { constitution: 3 }), f(5, { constitution: 1 }), { die: 8, ...f(0, { constitution: 1 }) }, { die: 4, ...f(4, { constitution: 1 }) }),
    attributeProgression: [progression(1, 3, { dexterity: 1 }), progression(4, 10, { dexterity: 1, intelligence: 1 })],
    allowedCombatXpAttributes: ['dexterity', 'intelligence'],
  },
  Ranger: {
    id: 'ranger', defense: f(0, { constitution: .6, dexterity: .3, intelligence: .1 }),
    usesWeapons: true,
    conditionalDefense: { enemyWithinTwoMeters: f(0, { dexterity: .6, constitution: .3, intelligence: .1 }) },
    hp: hp(f(14, { constitution: 3 }), f(6, { constitution: 1 }), { die: 10, ...f(0, { constitution: 1 }) }, { die: 4, ...f(5, { constitution: 1 }) }),
    attributeProgression: [progression(1, 3, { dexterity: 1 }), progression(4, 10, { dexterity: 1, intelligence: 1 })],
    allowedCombatXpAttributes: ['dexterity', 'intelligence'],
  },
  Bardo: {
    id: 'bard', defense: f(0, { constitution: .5, charisma: .25, intelligence: .25 }),
    hp: hp(f(12, { constitution: 3 }), f(5, { constitution: 1 }), { die: 8, ...f(0, { constitution: 1 }) }, { die: 4, ...f(4, { constitution: 1 }) }),
    mana: f(10, { charisma: 1, intelligence: .5 }),
    attributeProgression: [progression(1, 3, { charisma: 1 }), progression(4, 10, { charisma: 1, constitution: 1 })],
    allowedCombatXpAttributes: ['charisma', 'constitution'],
  },
  Lutador: {
    id: 'fighter', defense: f(0, { constitution: .4, strength: .3, dexterity: .3 }),
    usesWeapons: true,
    hp: hp(f(18, { constitution: 3 }), f(7, { constitution: 1 }), { die: 10, ...f(0, { constitution: 1 }) }, { die: 6, ...f(5, { constitution: 1 }) }),
    attributeProgression: [progression(1, 3, { strength: 1 }), progression(4, 10, { strength: 1, dexterity: 1 })],
    allowedCombatXpAttributes: ['strength', 'dexterity', 'constitution'],
  },
  Espadachim: {
    id: 'swordsman', defense: f(0, { dexterity: .4, constitution: .4, intelligence: .2 }),
    usesWeapons: true,
    hp: hp(f(12, { constitution: 3, dexterity: .5 }), f(5, { constitution: 1 }), { die: 8, ...f(0, { constitution: 1 }) }, { die: 4, ...f(4, { constitution: 1 }) }),
    attributeProgression: [progression(1, 3, { dexterity: 1 }), progression(4, 10, { dexterity: 1, constitution: 1 })],
    combatRules: { concentration: ['total', 'divided', 'broken'], maximumOpeningAttacksPerTurn: 1, instinctiveDodgeFromLevel: 2, openingAttackFromLevel: 3, doubleOpeningAttackFromLevel: 5, doubleSlashFromLevel: 8, guardStanceFromLevel: 9 },
  },
};
