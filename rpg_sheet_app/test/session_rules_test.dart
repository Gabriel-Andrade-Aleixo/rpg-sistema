import 'package:flutter_test/flutter_test.dart';
import 'package:rpg_sheet_app/domain/calculators/proficiency_calculator.dart';
import 'package:rpg_sheet_app/domain/services/class_action_service.dart';
import 'package:rpg_sheet_app/domain/services/death_save_service.dart';
import 'package:rpg_sheet_app/domain/services/humanity_service.dart';
import 'package:rpg_sheet_app/models/character.dart';
import 'package:rpg_sheet_app/models/character_records.dart';

void main() {
  Character character({
    int hp = 20,
    int mana = 10,
    Map<String, int>? resources,
    List<String>? proficiencies,
  }) => Character(
    id: 'test',
    name: 'Teste',
    playerName: 'Jogador',
    raceId: 'race',
    classId: 'class',
    maxHp: 20,
    currentHp: hp,
    maxMana: 10,
    currentMana: mana,
    resources: resources,
    proficiencies: proficiencies,
  );

  test('proficiência adiciona novamente o valor bruto da perícia', () {
    const service = ProficiencyCalculator();
    expect(
      service.rawRollBonus(
        character(proficiencies: ['Furtividade']),
        'Furtividade',
        4,
      ),
      4,
    );
    expect(service.rawRollBonus(character(), 'Furtividade', 4), 0);
  });

  test('apenas as falhas próprias aumentam a deterioração da manifestação', () {
    const service = HumanityService();
    var c = service.spend(character(hp: 5), 100, 'Avatar');
    expect(service.humanity(c), 1);
    expect(service.restore(c, 5, 'Descanso'), same(c));
    c = service.spend(c, 1, 'Manifestação');
    c = service.applyManifestation(c, ManifestationAction.turn, 5);
    c = service.applyManifestation(c, ManifestationAction.self, 17);
    c = service.applyManifestation(c, ManifestationAction.ally, 16);
    expect(service.recoveryDifficulty(c), 16);
    c = service.applyManifestation(c, ManifestationAction.turn, 4);
    expect(c.currentHp, -6);
    final dead = service.applyManifestation(c, ManifestationAction.damage, 14);
    expect(dead.resources['dead'], 1);
    expect(
      service.applyManifestation(dead, ManifestationAction.ally, 20),
      same(dead),
    );
    c = service.applyManifestation(c, ManifestationAction.self, 16);
    expect(
      [
        c.currentHp,
        c.currentMana,
        service.humanity(c),
        service.divinity(c),
        c.resources['unconscious'],
      ],
      [1, 0, 100, 0, 1],
    );
    expect(service.recoveryDifficulty(c), 18);
  });

  test('três acertos contra a morte recuperam 1 de vida', () {
    const service = DeathSaveService();
    var current = character(hp: 0);
    current = service.record(current, success: true);
    current = service.record(current, success: true);
    current = service.record(current, success: true);
    expect(current.currentHp, 1);
    expect(current.resources['deathSuccesses'], 0);
  });

  test('Cadência só reduz a infusão e não consome Foco', () {
    const service = ClassActionService();
    final result = service.useInfusion(
      character(
        resources: {'focoMax': 8, 'focoCurrent': 8, 'cadenciaCurrent': 3},
      ),
      ClassActionService.infusions[1],
      baseDamage: 5,
    );
    expect(result.succeeded, isTrue);
    expect(result.character.currentMana, 8);
    expect(result.character.resources['focoCurrent'], 8);
    expect(
      result.character.actionHistory.single.result,
      contains('Flecha 2d4'),
    );
  });

  test('flechas mágicas calculam dano e custo por múltiplos ataques', () {
    const service = ClassActionService();
    final impact = ClassActionService.infusions[1];
    final spectral = ClassActionService.infusions[4];
    expect(service.infusionDamage(impact, 8, 3, 4).hit, 14);
    expect(service.infusionDamage(spectral, 9, 0).miss, 0);
    expect(service.infusionManaCost(impact, 3, 3), 2);
  });

  test('Flecha Mágica causa 2d4 antes de receber uma infusão', () {
    const service = ClassActionService();
    final damage = service.magicArrowDamage(3, 4);
    final spell = CharacterSpell(
      id: 'magic_arrow',
      name: 'Flecha Mágica',
      type: 'Espectral',
      actionType: 'spectral_arrow',
      actionId: 'spectral_arrow',
      damage: '2d4',
      createdAt: DateTime(2026),
    );
    final result = service.useMagicArrow(
      character().copyWith(spells: [spell]),
      spell,
      successful: true,
      firstDie: 3,
      secondDie: 4,
    );
    expect(damage.total, 7);
    expect(result.character.currentMana, 9);
    final stronger = service.useMagicArrow(
      character(),
      spell,
      successful: false,
      sides: 8,
    );
    expect(stronger.character.currentMana, 4);
    expect(
      stronger.character.actionHistory.single.result,
      contains('0 de dano'),
    );
    expect(
      result.character.actionHistory.first.result,
      contains('2d4 = 3 + 4 = 7'),
    );
    expect(result.character.spells.first.successfulUses, 1);
  });

  test('magia oficial preserva tópico e desconta mana e humanidade', () {
    const service = ClassActionService();
    final spell = CharacterSpell(
      id: 'spell_solar',
      catalogId: 'trello_solar',
      name: 'Sentença Solar',
      type: 'Divina',
      topic: 'Grau 1 · Utilidade e punição',
      manaCost: 1,
      humanityCost: 3,
      damage: '1d8 + Fé',
      createdAt: DateTime(2026),
    );
    final restored = CharacterSpell.fromJson(spell.toJson());
    final result = service.useSpell(
      character(resources: {'humanity': 100}).copyWith(spells: [restored]),
      restored,
      successful: true,
    );
    expect(restored.catalogId, 'trello_solar');
    expect(restored.topic, startsWith('Grau 1'));
    expect(result.character.currentMana, 9);
    expect(result.character.resources['humanity'], 97);
    expect(result.character.spells.single.successfulUses, 1);
  });
}
