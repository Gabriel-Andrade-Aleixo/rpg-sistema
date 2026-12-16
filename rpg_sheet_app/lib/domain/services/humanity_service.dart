import '../../models/character.dart';
import '../../models/character_records.dart';
import '../../utils/id_generator.dart';

enum ManifestationAction { turn, damage, self, ally }

class HumanityStatus {
  const HumanityStatus({
    required this.name,
    required this.description,
    this.resistanceDifficulty,
    this.playable = true,
  });

  final String name;
  final String description;
  final int? resistanceDifficulty;
  final bool playable;
}

class HumanityService {
  const HumanityService();

  int humanity(Character character) =>
      (character.resources['humanity'] ?? 100).clamp(0, 100);

  int divinity(Character character) => 100 - humanity(character);

  int resistanceBonus(Character character) => humanity(character) ~/ 10;

  int divineAccuracyBonus(Character character) {
    if (!getFaithDamageBonus(character)) return 0;
    return (divinity(character) ~/ 15).clamp(0, 5);
  }

  bool getFaithDamageBonus(Character character) {
    final value = humanity(character);
    return value >= 1 && value <= 50;
  }

  int faithDamageBonus(Character character) {
    if (!getFaithDamageBonus(character)) return 0;
    return (divinity(character) * .05).floor();
  }

  HumanityStatus status(Character character, {String className = ''}) =>
      statusFor(humanity(character), className: className);

  HumanityStatus statusFor(int rawHumanity, {String className = ''}) {
    final value = rawHumanity.clamp(0, 100);
    if (value == 0) {
      return const HumanityStatus(
        name: 'Manifestação Divina Total',
        description:
            'Personagem injogável. Só pode ser ferido por Magia Divina e sofre 1d20 + 2 por falha de recuperação a cada turno.',
        playable: false,
      );
    }
    if (value == 1) {
      return const HumanityStatus(
        name: 'Estado de Avatar',
        resistanceDifficulty: 19,
        description:
            'CA +6 contra ataques não divinos. Teste a cada turno; falha reduz a Humanidade para 0.',
      );
    }
    if (value <= 10) {
      return const HumanityStatus(
        name: 'Humanidade crítica',
        description:
            'Apenas Milagres reduzem Humanidade. Os bônus divinos continuam escalando.',
        resistanceDifficulty: 19,
      );
    }
    if (value <= 25) {
      return const HumanityStatus(
        name: 'Domínio divino severo',
        description: 'Falha pode provocar possessão temporária.',
        resistanceDifficulty: 18,
      );
    }
    if (value <= 50) {
      return const HumanityStatus(
        name: 'Influência divina',
        description:
            'Magias Divinas recebem +5% da Divindade em dano e bônus de acerto pela Divindade.',
        resistanceDifficulty: 18,
      );
    }
    if (value > 80) {
      return const HumanityStatus(
        name: 'Humanidade plena',
        description:
            'Sem influência divina suficiente para exigir teste de resistência.',
      );
    }
    final normalizedClass = _normalize(className);
    final divineClass =
        normalizedClass == 'clerigo' || normalizedClass == 'paladino';
    return HumanityStatus(
      name: 'Humanidade estável',
      description: 'Transformações mínimas e sem bônus ofensivos especiais.',
      resistanceDifficulty: divineClass ? 15 : 17,
    );
  }

  String _normalize(String value) => value
      .toLowerCase()
      .replaceAll(RegExp('[áàãâä]'), 'a')
      .replaceAll(RegExp('[éèêë]'), 'e')
      .replaceAll(RegExp('[íìîï]'), 'i')
      .replaceAll(RegExp('[óòõôö]'), 'o')
      .replaceAll(RegExp('[úùûü]'), 'u')
      .replaceAll('ç', 'c')
      .trim();

  Character spend(Character character, int amount, String reason) =>
      _change(character, -amount.abs(), reason);

  Character restore(Character character, int amount, String reason) =>
      _change(character, amount.abs(), reason);

  int recoveryDifficulty(Character character) =>
      18 -
      (character.resources['recoveryFailures'] ?? 0) -
      (character.resources['allyFailures'] ?? 0);

  Character applyManifestation(
    Character character,
    ManifestationAction action,
    int value,
  ) {
    final resources = Map<String, int>.of(character.resources);
    final maxHp = character.maxHp;
    if (humanity(character) != 0 ||
        resources['dead'] == 1 ||
        character.currentHp <= -maxHp ||
        value < 1 ||
        (action != ManifestationAction.damage && value > 20)) {
      return character;
    }
    final turn = action == ManifestationAction.turn;
    if (turn || action == ManifestationAction.damage) {
      if (turn && resources['recoveryReady'] == 1) return character;
      final damage =
          value + (turn ? 2 * (resources['recoveryFailures'] ?? 0) : 0);
      final hp = (character.currentHp - damage).clamp(-maxHp, maxHp);
      resources['dead'] = hp <= -maxHp ? 1 : 0;
      if (turn || resources['dead'] == 1) {
        resources['recoveryReady'] = hp <= 0 && resources['dead'] == 0 ? 1 : 0;
      }
      return character.copyWith(currentHp: hp, resources: resources);
    }
    final self = action == ManifestationAction.self;
    if (character.currentHp > 0 || (self && resources['recoveryReady'] != 1)) {
      return character;
    }
    if (value < recoveryDifficulty(character)) {
      final key = self ? 'recoveryFailures' : 'allyFailures';
      resources[key] = (resources[key] ?? 0) + 1;
      if (self) resources['recoveryReady'] = 0;
      return character.copyWith(resources: resources);
    }
    resources.addAll({
      'unconscious': 1,
      'recoveryReady': 0,
      'recoveryFailures': 0,
      'allyFailures': 0,
      'deathFailures': 0,
      'deathSuccesses': 0,
    });
    return _change(
      character.copyWith(currentHp: 1, currentMana: 0, resources: resources),
      100,
      'Recuperação do receptáculo',
      recovery: true,
    );
  }

  Character _change(
    Character character,
    int delta,
    String reason, {
    bool recovery = false,
  }) {
    final beforeHumanity = humanity(character);
    final beforeDivinity = divinity(character);
    if (delta > 0 && beforeHumanity <= 1 && !recovery) return character;
    final afterHumanity = (beforeHumanity + delta).clamp(
      beforeHumanity > 1 ? 1 : 0,
      100,
    );
    final actualChange = afterHumanity - beforeHumanity;
    final afterDivinity = (beforeDivinity - actualChange).clamp(0, 100);
    if (actualChange == 0) return character;
    final resources = Map<String, int>.of(character.resources)
      ..['humanity'] = afterHumanity
      ..['divinity'] = afterDivinity;
    final record = HumanityRecord(
      id: newId('humanity'),
      humanityBefore: beforeHumanity,
      humanityAfter: afterHumanity,
      divinityBefore: beforeDivinity,
      divinityAfter: afterDivinity,
      reason: reason.trim().isEmpty
          ? 'Ajuste definido pelo mestre'
          : reason.trim(),
      createdAt: DateTime.now(),
    );
    return character.copyWith(
      resources: resources,
      humanityHistory: [record, ...character.humanityHistory],
    );
  }
}
