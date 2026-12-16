import '../../models/catalog_models.dart';
import '../../models/character.dart';
import '../../models/character_records.dart';
import '../../models/official_rule_models.dart';
import '../../models/rpg_rule_models.dart';
import '../../services/trello_parser_service.dart';
import '../calculators/ability_calculator.dart';
import '../calculators/attribute_calculator.dart';
import '../calculators/equipment_calculator.dart';
import '../calculators/proficiency_calculator.dart';
import '../calculators/official_formula_calculator.dart';

class CharacterRecalculationService {
  CharacterRecalculationService({
    TrelloParserService parser = const TrelloParserService(),
  }) : _parser = parser,
       _equipment = EquipmentCalculator(parser);

  final TrelloParserService _parser;
  final EquipmentCalculator _equipment;
  static const _proficiencies = ProficiencyCalculator();
  static const _abilities = AbilityCalculator();
  static const _formulas = OfficialFormulaCalculator();

  Character recalculate(Character character, OfficialCatalog catalog) {
    final raceEntry = catalog.findById(character.raceId);
    final classEntry = catalog.findById(character.classId);
    if (raceEntry == null || classEntry == null) return character;
    final normalizedCharacter = character.copyWith(
      raceId: raceEntry.id,
      classId: classEntry.id,
    );
    final race = _parser.parseRace(raceEntry, normalizedCharacter.raceVariant);
    final characterClass = _parser.parseClass(classEntry);
    final raging =
        characterClass.mechanics['id'] == 'barbarian' &&
        character.combatContext['inCombat'] == true &&
        character.currentHp > 0 &&
        character.currentHp <= character.maxHp &&
        character.resources['dead'] != 1 &&
        character.resources['rage'] == 1;
    final choice = _raceChoiceModifiers(
      normalizedCharacter,
      race,
      classEntry,
      characterClass,
    );
    final modifiers = [
      ...race.modifiers,
      ...choice,
      ..._conditionalRaceModifiers(normalizedCharacter, race),
      ...characterClass.modifiers,
      ..._classProgressionModifiers(
        normalizedCharacter,
        classEntry,
        characterClass,
        race,
        choice.firstOrNull,
      ),
      ...normalizedCharacter.permanentAttributeBonuses.entries
          .where((entry) => entry.value != 0)
          .map(
            (entry) => Modifier(
              id: 'permanent_${entry.key.name}',
              sourceId: normalizedCharacter.id,
              sourceName: 'Progressão permanente',
              sourceType: 'experience',
              targetType: 'attribute',
              targetId: entry.key.name,
              value: entry.value,
              description: 'Bônus permanente obtido por conversão de XP.',
            ),
          ),
      ..._equipment.modifiers(normalizedCharacter, catalog),
      if (raging)
        Modifier(
          id: 'rage',
          sourceId: classEntry.id,
          sourceName: 'Fúria',
          sourceType: 'combat',
          targetType: 'attribute',
          targetId: 'strength',
          value: 5 * (character.maxHp - character.currentHp) ~/ character.maxHp,
        ),
    ];
    final manaFormula =
        characterClass.manaFormula ??
        const OfficialFormula(
          base: 5,
          terms: {'intelligence': 1, 'constitution': .5},
        );
    final maximumMana =
        _formulas.evaluate(
          manaFormula,
          normalizedCharacter,
          modifiers: modifiers,
        ) +
        normalizedCharacter.level -
        1;
    final currentMana = _nextCurrent(
      normalizedCharacter.currentMana,
      normalizedCharacter.maxMana,
      maximumMana,
    );
    final resources = Map<String, int>.of(normalizedCharacter.resources);
    if (!raging) resources.remove('rage');
    for (final resource in characterClass.resourceRules) {
      final maximum = _formulas.evaluate(
        resource.maximum,
        normalizedCharacter,
        modifiers: modifiers,
      );
      final maxKey = '${resource.id}Max';
      final currentKey = '${resource.id}Current';
      resources[currentKey] =
          resources[maxKey] == null && resource.initial != null
          ? resource.initial!
          : _nextCurrent(
              resources[currentKey] ?? 0,
              resources[maxKey] ?? 0,
              maximum,
            );
      resources[maxKey] = maximum;
    }
    return normalizedCharacter.copyWith(
      modifiers: modifiers,
      proficiencies: _proficiencies.calculate(
        normalizedCharacter,
        race,
        characterClass,
      ),
      abilities: _abilities.calculate(
        normalizedCharacter,
        race,
        characterClass,
      ),
      currentHp: normalizedCharacter.currentHp.clamp(
        resources['humanity'] == 0 ? -normalizedCharacter.maxHp : 0,
        normalizedCharacter.maxHp,
      ),
      maxMana: maximumMana,
      currentMana: currentMana,
      resources: resources,
    );
  }

  List<Modifier> _conditionalRaceModifiers(
    Character character,
    OfficialRace race,
  ) {
    final rules =
        (race.mechanics['conditionalRollBonuses'] as List?) ?? const [];
    final result = <Modifier>[];
    for (var index = 0; index < rules.length; index++) {
      final raw = rules[index];
      if (raw is! Map) continue;
      final rule = Map<String, dynamic>.from(raw);
      final condition = rule['condition']?.toString() ?? '';
      final active = switch (condition) {
        'dark_or_night' => character.combatContext['darkOrNight'] == true,
        'without_sunlight' =>
          character.combatContext['withoutSunlight'] == true,
        _ => false,
      };
      if (!active) continue;
      result.add(
        Modifier(
          id: '${race.entry.id}_conditional_$index',
          sourceId: race.entry.id,
          sourceName: race.entry.name,
          sourceType: 'race_condition',
          targetType: rule['targetType']?.toString() ?? 'skillRoll',
          targetId: normalizeCatalogText(rule['targetId']?.toString() ?? ''),
          value: (rule['value'] as num?) ?? 0,
          description: 'Bônus racial ativo pelo contexto atual.',
        ),
      );
    }
    return result;
  }

  List<Modifier> _raceChoiceModifiers(
    Character character,
    OfficialRace race,
    CatalogEntry classEntry,
    OfficialCharacterClass characterClass,
  ) {
    final raw = race.mechanics['attributeChoice'];
    if (raw is! Map) return const [];
    final rule = Map<String, dynamic>.from(raw);
    final allowed = ((rule['allowed'] as List?) ?? const [])
        .map((item) => item.toString())
        .toList();
    if (!allowed.contains(character.raceAttributeChoice)) return const [];
    final selected = character.raceAttributeChoice;
    final attribute = AttributeId.values
        .where((item) => item.name == selected)
        .firstOrNull;
    if (attribute == null) return const [];
    final startingClassModifiers = _classProgressionModifiers(
      character.copyWith(level: 1),
      classEntry,
      characterClass,
      race,
      null,
    );
    final startingValue =
        (character.attributes[attribute] ?? 0) +
        [
              ...race.modifiers,
              ...characterClass.modifiers,
              ...startingClassModifiers,
            ]
            .where(
              (item) =>
                  item.targetType == 'attribute' && item.targetId == selected,
            )
            .fold<num>(0, (sum, item) => sum + item.value);
    return [
      Modifier(
        id: '${race.entry.id}_choice_${character.raceAttributeChoice}',
        sourceId: race.entry.id,
        sourceName: '${race.entry.name} · Versatilidade',
        sourceType: 'race_choice',
        targetType: 'attribute',
        targetId: character.raceAttributeChoice,
        value: AttributeCalculator.pointBonus(
          startingValue,
          (rule['amount'] as num?) ?? 0,
        ),
        description: 'Atributo escolhido na criação pela versatilidade racial.',
      ),
    ];
  }

  List<Modifier> _classProgressionModifiers(
    Character character,
    CatalogEntry classEntry,
    OfficialCharacterClass characterClass,
    OfficialRace race,
    Modifier? choice,
  ) {
    final points = <String, num>{};
    for (final range in characterClass.attributeProgression) {
      final attained =
          (character.level.clamp(range.from, range.to) - range.from + 1).clamp(
            0,
            range.to - range.from + 1,
          );
      if (character.level < range.from) continue;
      for (final grant in range.perLevel.entries) {
        if (!AttributeId.values.any((id) => id.name == grant.key)) continue;
        points[grant.key] = (points[grant.key] ?? 0) + grant.value * attained;
      }
    }
    return points.entries.map((grant) {
      final attribute = AttributeId.values.byName(grant.key);
      final start =
          (character.attributes[attribute] ?? 0) +
          [...race.modifiers, ...characterClass.modifiers]
              .where(
                (item) =>
                    item.targetType == 'attribute' &&
                    item.targetId == grant.key,
              )
              .fold<num>(0, (sum, item) => sum + item.value);
      final chosen = choice?.targetId == grant.key ? choice : null;
      final extra = chosen == null
          ? 0
          : (race.mechanics['attributeChoice']['amount'] as num?) ?? 0;
      final total = AttributeCalculator.pointBonus(start, grant.value + extra);
      return Modifier(
        id: '${classEntry.id}_level_${grant.key}',
        sourceId: classEntry.id,
        sourceName: '${classEntry.name} · ${grant.value.toInt()} pt',
        sourceType: 'class_level',
        targetType: 'attribute',
        targetId: grant.key,
        value: ((total - (chosen?.value ?? 0)) * 10).round() / 10,
        description: 'Pontos de classe convertidos pelo custo progressivo.',
      );
    }).toList();
  }

  int _nextCurrent(int current, int oldMaximum, int newMaximum) {
    if (oldMaximum != newMaximum &&
        (oldMaximum == 0 || current == oldMaximum)) {
      return newMaximum;
    }
    return current.clamp(0, newMaximum);
  }
}
