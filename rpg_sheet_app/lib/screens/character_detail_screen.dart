import 'dart:convert';

import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../domain/calculators/attribute_calculator.dart';
import '../domain/calculators/combat_calculator.dart';
import '../domain/calculators/skill_calculator.dart';
import '../domain/services/character_export_service.dart';
import '../domain/services/class_action_service.dart';
import '../domain/services/character_recalculation_service.dart';
import '../domain/services/combat_technique_service.dart';
import '../domain/services/death_save_service.dart';
import '../domain/services/experience_service.dart';
import '../domain/services/swordsman_combat_service.dart';
import '../domain/services/humanity_service.dart';
import '../domain/services/corruption_service.dart';
import '../models/catalog_models.dart';
import '../models/character.dart';
import '../models/character_records.dart';
import '../models/rpg_rule_models.dart';
import '../repositories/character_repository.dart';
import '../services/trello_parser_service.dart';
import '../utils/id_generator.dart';
import '../presentation/screens/level_up/level_up_screen.dart';
import '../presentation/screens/inventory/inventory_management_screen.dart';
import '../presentation/widgets/dice_result_modal.dart';
import '../presentation/widgets/roll_history_list.dart';
import '../presentation/widgets/rpg_image.dart';
import '../presentation/widgets/stat_breakdown_card.dart';
import '../widgets/section_card.dart';

class CharacterDetailScreen extends StatefulWidget {
  const CharacterDetailScreen({
    super.key,
    required this.character,
    required this.repository,
    required this.catalog,
    this.onEdit,
  });

  final Character character;
  final CharacterRepository repository;
  final OfficialCatalog catalog;
  final VoidCallback? onEdit;

  @override
  State<CharacterDetailScreen> createState() => _CharacterDetailScreenState();
}

class _CharacterDetailScreenState extends State<CharacterDetailScreen> {
  static const _attributes = AttributeCalculator();
  static const _skills = SkillCalculator();
  static const _combat = CombatCalculator();
  static const _experience = ExperienceService();
  static const _humanity = HumanityService();
  static const _corruption = CorruptionService();
  static const _deathSaves = DeathSaveService();
  static const _classActions = ClassActionService();
  static const _techniques = CombatTechniqueService();
  static const _swordsman = SwordsmanCombatService();
  static const _parser = TrelloParserService();
  static const _export = CharacterExportService();
  final _recalculation = CharacterRecalculationService();
  late Character _character;
  int _tabIndex = 0;
  int _arrowSides = 4;
  int get _arrowCost => ClassActionService.arrowCosts[_arrowSides]!;
  AttributeId _swordsmanAttackAttribute = AttributeId.dexterity;
  bool _swordsmanSpecializedSword = false;
  bool _swordsmanAreaAttack = false;

  CatalogEntry? get _race => widget.catalog.findById(_character.raceId);
  CatalogEntry? get _class => widget.catalog.findById(_character.classId);

  @override
  void initState() {
    super.initState();
    _character = _recalculation.recalculate(widget.character, widget.catalog);
  }

  Future<void> _persist(Character next) async {
    final compact = next.copyWith(
      rollHistory: next.rollHistory.take(30).toList(),
      experienceHistory: next.experienceHistory.take(20).toList(),
      classXpHistory: next.classXpHistory.take(20).toList(),
      humanityHistory: next.humanityHistory.take(20).toList(),
      corruptionHistory: next.corruptionHistory.take(20).toList(),
    );
    final recalculated = _recalculation.recalculate(compact, widget.catalog);
    setState(() => _character = recalculated);
    await widget.repository.queueCharacterSave(recalculated);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Ficha de personagem'),
      actions: [
        IconButton(
          tooltip: 'Exportar ficha',
          onPressed: _showExport,
          icon: const Icon(Icons.ios_share_outlined),
        ),
        IconButton(
          tooltip: 'Editar',
          onPressed: widget.onEdit,
          icon: const Icon(Icons.edit_outlined),
        ),
      ],
    ),
    body: _tabBody(),
    bottomNavigationBar: NavigationBar(
      selectedIndex: _tabIndex,
      labelBehavior:
          MediaQuery.sizeOf(context).width >= 375 &&
              MediaQuery.textScalerOf(context).scale(11) <= 12
          ? NavigationDestinationLabelBehavior.alwaysShow
          : NavigationDestinationLabelBehavior.onlyShowSelected,
      labelTextStyle: const WidgetStatePropertyAll(
        TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
      ),
      onDestinationSelected: (value) => setState(() => _tabIndex = value),
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.dashboard_outlined),
          selectedIcon: Icon(Icons.dashboard),
          label: 'Resumo',
        ),
        NavigationDestination(
          icon: Icon(Icons.sports_martial_arts_outlined),
          selectedIcon: Icon(Icons.sports_martial_arts),
          label: 'Combate',
        ),
        NavigationDestination(
          icon: Icon(Icons.auto_awesome_outlined),
          selectedIcon: Icon(Icons.auto_awesome),
          label: 'Magias',
        ),
        NavigationDestination(
          icon: Icon(Icons.trending_up_outlined),
          selectedIcon: Icon(Icons.trending_up),
          label: 'Evolução',
        ),
        NavigationDestination(
          icon: Icon(Icons.backpack_outlined),
          selectedIcon: Icon(Icons.backpack),
          label: 'Itens',
        ),
        NavigationDestination(
          icon: Icon(Icons.menu_book_outlined),
          selectedIcon: Icon(Icons.menu_book),
          label: 'História',
        ),
      ],
    ),
  );

  Widget _tabBody() {
    final sections = switch (_tabIndex) {
      0 => <Widget>[
        _resources(),
        SectionCard(title: 'Humanidade e Divindade', child: _humanitySection()),
        SectionCard(title: 'Corrupção', child: _corruptionSection()),
        SectionCard(title: 'Sorte', child: _luckSection()),
        SectionCard(
          title: 'Defesa e Classe de Armadura',
          child: _defenseSection(),
        ),
      ],
      1 => <Widget>[
        if (normalizeCatalogText(_class?.name ?? '') == 'barbaro')
          SwitchListTile(
            title: const Text('Fúria'),
            subtitle: Text(
              'Força e dano físico +${_character.modifiers.where((item) => item.id == 'rage').firstOrNull?.value ?? 0}',
            ),
            value: _character.resources['rage'] == 1,
            onChanged:
                _character.combatContext['inCombat'] == true &&
                    _character.currentHp > 0
                ? (active) => _persist(
                    _character.copyWith(
                      resources: {
                        ..._character.resources,
                        'rage': active ? 1 : 0,
                      },
                    ),
                  )
                : null,
          ),
        if (normalizeCatalogText(_class?.name ?? '') == 'arqueiro espectral')
          SectionCard(title: 'Flecha Mágica', child: _infusionSection()),
        if (normalizeCatalogText(_class?.name ?? '') == 'espadachim')
          SectionCard(
            title: 'Concentração do Espadachim',
            child: _swordsmanSection(),
          ),
        SectionCard(title: 'Técnicas de combate', child: _techniqueSection()),
        if (_hasRuleContext)
          SectionCard(
            title: 'Contexto de regras',
            child: _ruleContextSection(),
          ),
        SectionCard(title: 'Atributos', child: _attributeSection()),
        SectionCard(
          title: 'Proficiências e perícias',
          child: _proficiencySection(),
        ),
        SectionCard(title: 'Combate e rolagens', child: _combatSection()),
        SectionCard(
          title: 'Rolagens recentes',
          child: RollHistoryList(
            records: _character.rollHistory,
            onClear: () => _persist(_character.copyWith(rollHistory: [])),
          ),
        ),
      ],
      2 => <Widget>[
        SectionCard(
          title: 'Grimório do personagem',
          child: _spellbookSection(),
        ),
      ],
      3 => <Widget>[
        SectionCard(title: 'Experiência', child: _experienceSection()),
        SectionCard(
          title: 'Habilidades',
          child: _stringList(
            _character.abilities,
            'Nenhuma habilidade identificada no catálogo.',
          ),
        ),
        SectionCard(title: 'Histórico de evolução', child: _levelHistory()),
      ],
      4 => <Widget>[
        SectionCard(
          title: 'Equipamentos',
          trailing: IconButton(
            tooltip: 'Gerenciar inventário',
            onPressed: _openInventory,
            icon: const Icon(Icons.inventory_2_outlined),
          ),
          child: _itemList(_character.equipment),
        ),
        SectionCard(
          title: 'Inventário',
          child: _itemList(_character.inventory),
        ),
      ],
      _ => <Widget>[
        SectionCard(
          title: 'Personagem',
          child: Text(
            [
              if (_character.background.isNotEmpty)
                'Antecedente: ${_character.background}',
              _character.lore.isEmpty
                  ? 'Sem história cadastrada.'
                  : _character.lore,
            ].join('\n\n'),
          ),
        ),
        SectionCard(
          title: _race?.name ?? 'Raça',
          child: Text(
            _race?.displayDescription.isNotEmpty == true
                ? _race!.displayDescription
                : 'Descrição da raça indisponível.',
          ),
        ),
        if (_character.raceConnection.isNotEmpty)
          SectionCard(
            title: 'Conexão élfica',
            child: Text(
              [
                'Vínculo: ${_character.raceConnection}',
                'Estado: ${_character.combatContext['separatedFromConnection'] == true ? 'separado da conexão' : 'conexão presente'}',
                'Penalidade ao se separar: ${_character.raceConnectionPenalty.isEmpty ? 'definida pelo Mestre conforme a força da conexão' : _character.raceConnectionPenalty}',
              ].join('\n\n'),
            ),
          ),
        SectionCard(
          title: _class?.name ?? 'Classe',
          child: Text(
            _class?.displayDescription.isNotEmpty == true
                ? _class!.displayDescription
                : 'Descrição da classe indisponível.',
          ),
        ),
        SectionCard(
          title: 'Regras da mesa · V0.5.2 Beta',
          child: Column(
            children: [
              for (final entry in widget.catalog.entriesFor('sistema'))
                ExpansionTile(
                  key: PageStorageKey('rule_${entry.id}'),
                  title: Text(entry.name),
                  children: [Text(entry.displayDescription)],
                ),
            ],
          ),
        ),
        SectionCard(
          title: 'Anotações',
          child: Text(
            _character.notes.isEmpty
                ? 'Sem anotações.'
                : _character.notes.join('\n'),
          ),
        ),
      ],
    };
    return ListView(
      key: PageStorageKey('character_${_character.id}_tab_$_tabIndex'),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        _header(),
        if (widget.repository.syncError(_character.id).isNotEmpty) ...[
          const SizedBox(height: 12),
          Card(
            color: Theme.of(context).colorScheme.errorContainer,
            child: ListTile(
              leading: const Icon(Icons.sync_problem_outlined),
              title: const Text('Sincronização pendente'),
              subtitle: Text(widget.repository.syncError(_character.id)),
            ),
          ),
        ],
        const SizedBox(height: 12),
        ...sections,
      ],
    );
  }

  Widget _header() => Card(
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 520;
          final parsed = _class == null ? null : _parser.parseClass(_class!);
          final formula =
              _character.combatContext['enemyWithinTwoMeters'] == true
              ? parsed?.conditionalDefenseFormula ?? parsed?.defenseFormula
              : parsed?.defenseFormula;
          final armor = _combat.armorClass(_character, formula);
          final xpCost = _experience.classXpRequired(_character.level);
          final identity = Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(7),
                child: RpgImage(
                  url: _character.imageUrl,
                  width: compact ? 76 : 92,
                  height: compact ? 76 : 92,
                  icon: Icons.person_outline,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'CA $armor · ${_character.classXp}/$xpCost XP',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.secondary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _character.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${_race?.name ?? 'Raça indisponível'} · ${_class?.name ?? 'Classe indisponível'} · Nível ${_character.level}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          );
          final levelButton = FilledButton.icon(
            onPressed: _class == null ? null : _levelUp,
            icon: const Icon(Icons.trending_up),
            label: Text(
              _character.level >= 10
                  ? 'Registrar XP / Excelência'
                  : _character.classXp >= xpCost
                  ? 'Subir de nível'
                  : 'Registrar XP',
            ),
          );
          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [identity, const SizedBox(height: 12), levelButton],
            );
          }
          return Row(
            children: [
              Expanded(child: identity),
              const SizedBox(width: 16),
              levelButton,
            ],
          );
        },
      ),
    ),
  );

  Widget _resources() => SectionCard(
    title: 'Vida e recursos',
    child: Column(
      children: [
        if (_humanity.humanity(_character) == 0)
          _manifestationControl()
        else
          _healthControl(),
        if (_character.resources['unconscious'] == 1) ...[
          const Text('Inconsciente'),
          TextButton(
            onPressed: () => _persist(
              _character.copyWith(
                resources: {..._character.resources, 'unconscious': 0},
              ),
            ),
            child: const Text('Concluir descanso curto'),
          ),
        ],
        const SizedBox(height: 16),
        _resourceControl(
          'Mana',
          _character.currentMana,
          _character.maxMana,
          (value) => _persist(_character.copyWith(currentMana: value)),
        ),
        for (final entry in _character.resources.entries.where(
          (entry) => entry.key.endsWith('Max'),
        )) ...[
          const SizedBox(height: 16),
          _resourceControl(
            entry.key.substring(0, entry.key.length - 3),
            _character
                    .resources['${entry.key.substring(0, entry.key.length - 3)}Current'] ??
                0,
            entry.value,
            (value) {
              final id = entry.key.substring(0, entry.key.length - 3);
              _persist(
                _character.copyWith(
                  resources: {..._character.resources, '${id}Current': value},
                ),
              );
            },
          ),
        ],
        if (_character.currentHp == 0 &&
            _humanity.humanity(_character) > 0) ...[
          const SizedBox(height: 16),
          _deathSaveControls(),
        ],
      ],
    ),
  );

  Widget _manifestationControl() {
    final hp = _character.currentHp;
    final maximum = _character.maxHp;
    final resources = _character.resources;
    if (resources['dead'] == 1 || hp <= -maximum) {
      return Text('Morte definitiva · $hp HP');
    }
    final bonus = 2 * (resources['recoveryFailures'] ?? 0);
    Widget action(String label, ManifestationAction kind) => OutlinedButton(
      onPressed: () async {
        final die = kind != ManifestationAction.damage;
        final value = await showDialog<int>(
          context: context,
          builder: (context) {
            int amount = 0;
            return StatefulBuilder(
              builder: (context, update) => AlertDialog(
                title: Text(label),
                content: TextField(
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: die ? 'Resultado do d20' : 'Dano divino',
                  ),
                  onChanged: (text) =>
                      update(() => amount = int.tryParse(text) ?? 0),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancelar'),
                  ),
                  FilledButton(
                    onPressed: amount > 0 && (!die || amount <= 20)
                        ? () => Navigator.pop(context, amount)
                        : null,
                    child: const Text('Aplicar'),
                  ),
                ],
              ),
            );
          },
        );
        if (mounted && value != null) {
          await _persist(_humanity.applyManifestation(_character, kind, value));
        }
      },
      child: Text(label),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Manifestação Divina Total · $hp / $maximum HP'),
        Text(
          'Deterioração: 1d20 + $bonus · Recuperação: CD ${_humanity.recoveryDifficulty(_character)} · Limite: ${-maximum} HP',
        ),
        Wrap(
          spacing: 8,
          children: [
            if (resources['recoveryReady'] == 1)
              action('Testar recuperação', ManifestationAction.self)
            else
              action('Deterioração do turno', ManifestationAction.turn),
            if (hp <= 0) action('Testar auxílio', ManifestationAction.ally),
            action('Aplicar dano divino', ManifestationAction.damage),
          ],
        ),
      ],
    );
  }

  Widget _healthControl() {
    final maximum = _character.maxHp.clamp(0, 999999);
    final current = _character.currentHp.clamp(0, maximum);
    final mechanics = _race == null
        ? const <String, dynamic>{}
        : _parser.parseRace(_race!, _character.raceVariant).mechanics;
    final reduction = ((mechanics['damageReduction'] as List?) ?? const [])
        .whereType<Map>()
        .where((rule) => rule['type']?.toString() == 'physical')
        .fold<int>(
          normalizeCatalogText(_class?.name ?? '') == 'barbaro' &&
                  _character.level >= 4
              ? 2
              : 0,
          (total, rule) => total + ((rule['value'] as num?)?.toInt() ?? 0),
        );
    final healingCap = (mechanics['healingCapPercent'] as num?)?.toInt() ?? 100;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Vida',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            Text('$current/$maximum'),
            IconButton(
              tooltip: 'Ajustar vida',
              onPressed: maximum <= 0
                  ? null
                  : () => _showHealthAdjustment(
                      reduction: reduction,
                      healingCap: healingCap,
                    ),
              icon: const Icon(Icons.tune),
            ),
          ],
        ),
        LinearProgressIndicator(
          value: maximum == 0 ? 0 : current / maximum,
          minHeight: 8,
        ),
        if (reduction > 0) ...[
          const SizedBox(height: 6),
          Text('Dano físico recebido é reduzido em $reduction.'),
        ],
        if (healingCap < 100) ...[
          const SizedBox(height: 4),
          Text(
            'Curas comuns alcançam no máximo $healingCap% da vida. Descanso longo cura tudo.',
          ),
        ],
      ],
    );
  }

  Future<void> _showHealthAdjustment({
    required int reduction,
    required int healingCap,
  }) async {
    final amount = TextEditingController(text: '1');
    var damageType = 'physical';
    final operation = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Ajustar Vida'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: amount,
                autofocus: true,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Quantidade'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: damageType,
                decoration: const InputDecoration(labelText: 'Tipo de dano'),
                items: const [
                  DropdownMenuItem(value: 'physical', child: Text('Físico')),
                  DropdownMenuItem(value: 'magical', child: Text('Mágico')),
                  DropdownMenuItem(value: 'divine', child: Text('Divino')),
                  DropdownMenuItem(value: 'other', child: Text('Outro')),
                ],
                onChanged: (value) =>
                    setDialogState(() => damageType = value ?? 'physical'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
            OutlinedButton(
              onPressed: () => Navigator.pop(context, 'damage:$damageType'),
              child: const Text('Aplicar dano'),
            ),
            OutlinedButton(
              onPressed: () => Navigator.pop(context, 'heal'),
              child: const Text('Curar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, 'rest'),
              child: const Text('Descanso longo'),
            ),
          ],
        ),
      ),
    );
    final value = int.tryParse(amount.text) ?? 0;
    amount.dispose();
    if (operation == null || value <= 0) return;
    final maximum = _character.maxHp;
    var target = _character.currentHp;
    if (operation.startsWith('damage:')) {
      final physical = operation == 'damage:physical';
      final vulnerable =
          _character.resources['rage'] == 1 &&
          (operation == 'damage:magical' || target * 5 < maximum);
      final damage = vulnerable ? value * 3 ~/ 2 : value;
      target -= (damage - (physical ? reduction : 0)).clamp(0, damage);
    } else if (operation == 'rest') {
      target = maximum;
    } else {
      final cap = (maximum * healingCap / 100).floor();
      if (target < cap) target = (target + value).clamp(0, cap);
    }
    final before = operation == 'rest'
        ? _character.copyWith(
            resources: {..._character.resources, 'unconscious': 0},
          )
        : _character;
    final next = _deathSaves.changeHitPoints(before, target.clamp(0, maximum));
    await _persist(
      next.currentHp < _character.currentHp &&
              normalizeCatalogText(_class?.name ?? '') == 'arqueiro espectral'
          ? _classActions.advanceSpectralTurn(next, tookDamage: true)
          : next,
    );
  }

  Widget _techniqueSection() {
    final characterClass = _class == null ? null : _parser.parseClass(_class!);
    if (!_techniques.canLearn(characterClass)) {
      final active = _character.combatContext['inCombat'] == true;
      return OutlinedButton(
        onPressed: () =>
            _persist(_techniques.setCombatState(_character, !active)),
        child: Text(active ? 'Encerrar combate' : 'Iniciar combate'),
      );
    }
    final inCombat = _character.combatContext['inCombat'] == true;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            Chip(
              avatar: Icon(
                inCombat ? Icons.sports_martial_arts : Icons.self_improvement,
                size: 18,
              ),
              label: Text(inCombat ? 'Combate ativo' : 'Fora de combate'),
            ),
            if (!inCombat)
              FilledButton.icon(
                onPressed: () =>
                    _persist(_techniques.setCombatState(_character, true)),
                icon: const Icon(Icons.sports_martial_arts),
                label: const Text('Iniciar combate'),
              ),
            if (inCombat) ...[
              OutlinedButton.icon(
                onPressed: () => _persist(_techniques.advanceTurn(_character)),
                icon: const Icon(Icons.update),
                label: const Text('Avançar turno'),
              ),
              OutlinedButton.icon(
                onPressed: () =>
                    _persist(_techniques.setCombatState(_character, false)),
                icon: const Icon(Icons.flag_outlined),
                label: const Text('Encerrar combate'),
              ),
            ],
            if (!inCombat)
              OutlinedButton.icon(
                onPressed: () => _showTechniqueEditor(),
                icon: const Icon(Icons.add),
                label: const Text('Treinar técnica'),
              ),
          ],
        ),
        const SizedBox(height: 10),
        const Text(
          'Técnicas são aprendidas por treinamento fora de combate. Golpes especiais podem ter uso único ou recarga em turnos.',
        ),
        const SizedBox(height: 12),
        if (_character.techniques.isEmpty)
          const Text('Nenhuma técnica aprendida.')
        else
          for (final technique in _character.techniques) ...[
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
                borderRadius: BorderRadius.circular(7),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    technique.name,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 3),
                  Text(_techniqueCostLabel(technique)),
                  Text(
                    '${_techniqueStateLabel(technique)} · ${technique.trainingHours}h de treino',
                  ),
                  Text(
                    'Aprendizado CD ${technique.learningDifficulty}: ${technique.trainingSuccesses}/3 · '
                    'Execução CD ${technique.executionDifficulty}: ${technique.executionSuccesses}/3 · '
                    'Domínio por treino: ${technique.masteryTrainingSuccesses}/5',
                  ),
                  if (technique.damage.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text('Dano/efeito: ${technique.damage}'),
                  ],
                  if (technique.description.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(technique.description),
                  ],
                  if (technique.training.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text('Treinamento: ${technique.training}'),
                  ],
                  if (inCombat && technique.usedThisCombat) ...[
                    const SizedBox(height: 6),
                    const Text('Já utilizada neste combate.'),
                  ],
                  if (inCombat && technique.cooldownRemaining > 0) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Disponível em ${technique.cooldownRemaining} turno(s).',
                    ),
                  ],
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton(
                        onPressed:
                            !inCombat ||
                                technique.usedThisCombat ||
                                technique.cooldownRemaining > 0 ||
                                technique.learningState == 'unlearned'
                            ? null
                            : () => _useTechnique(technique),
                        child: Text(
                          technique.learningState == 'partial'
                              ? 'Executar com sucesso'
                              : 'Usar',
                        ),
                      ),
                      if (!inCombat) ...[
                        if (technique.learningState != 'mastered') ...[
                          OutlinedButton(
                            onPressed: () => _recordTechniqueTraining(
                              technique,
                              succeeded: true,
                            ),
                            child: const Text('Treino: sucesso'),
                          ),
                          OutlinedButton(
                            onPressed: () => _recordTechniqueTraining(
                              technique,
                              succeeded: false,
                            ),
                            child: const Text('Treino: falha'),
                          ),
                        ],
                        OutlinedButton(
                          onPressed: () => _showTechniqueEditor(technique),
                          child: const Text('Editar'),
                        ),
                        TextButton(
                          onPressed: () => _persist(
                            _character.copyWith(
                              techniques: _character.techniques
                                  .where((item) => item.id != technique.id)
                                  .toList(),
                            ),
                          ),
                          child: const Text('Remover'),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
      ],
    );
  }

  String _techniqueCostLabel(CombatTechnique technique) =>
      switch (technique.costType) {
        'once_per_combat' => 'Uso único por combate',
        'cooldown' => 'Recarga: ${technique.cooldownTurns} turno(s)',
        _ => 'Sem limite especial',
      };

  String _techniqueStateLabel(CombatTechnique technique) =>
      switch (technique.learningState) {
        'mastered' => 'Dominada',
        'partial' => 'Aprendizado parcial',
        _ => 'Em treinamento',
      };

  Future<void> _recordTechniqueTraining(
    CombatTechnique technique, {
    required bool succeeded,
  }) async {
    final result = _techniques.recordTraining(
      _character,
      technique.id,
      succeeded: succeeded,
    );
    if (result.error.isNotEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(result.error)));
      }
      return;
    }
    await _persist(result.character);
  }

  Future<void> _useTechnique(CombatTechnique technique) async {
    final result = _techniques.use(
      _character,
      technique.id,
      executionSucceeded: technique.learningState == 'partial',
    );
    if (result.error.isNotEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(result.error)));
      }
      return;
    }
    await _persist(result.character);
  }

  Future<void> _showTechniqueEditor([CombatTechnique? existing]) async {
    final name = TextEditingController(text: existing?.name ?? '');
    final damage = TextEditingController(text: existing?.damage ?? '');
    final description = TextEditingController(
      text: existing?.description ?? '',
    );
    final training = TextEditingController(text: existing?.training ?? '');
    final cooldown = TextEditingController(
      text:
          '${existing?.cooldownTurns == 0 ? 1 : existing?.cooldownTurns ?? 1}',
    );
    final learningDifficulty = TextEditingController(
      text: '${existing?.learningDifficulty ?? 15}',
    );
    final executionDifficulty = TextEditingController(
      text: '${existing?.executionDifficulty ?? 10}',
    );
    var costType = existing?.costType ?? 'none';
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Treinar técnica' : 'Editar técnica'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: name,
                    maxLength: 120,
                    decoration: const InputDecoration(labelText: 'Nome'),
                  ),
                  TextField(
                    controller: damage,
                    maxLength: 200,
                    decoration: const InputDecoration(
                      labelText: 'Dano ou sequência',
                      hintText: 'Ex.: duas machadadas',
                    ),
                  ),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: costType,
                    decoration: const InputDecoration(
                      labelText: 'Limite de uso',
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'none',
                        child: Text('Sem limite especial'),
                      ),
                      DropdownMenuItem(
                        value: 'once_per_combat',
                        child: Text('Uso único por combate'),
                      ),
                      DropdownMenuItem(
                        value: 'cooldown',
                        child: Text('Recarga em turnos'),
                      ),
                    ],
                    onChanged: (value) =>
                        setDialogState(() => costType = value ?? 'none'),
                  ),
                  if (costType == 'cooldown')
                    TextField(
                      controller: cooldown,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Turnos de recarga',
                      ),
                    ),
                  TextField(
                    controller: learningDifficulty,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'CD de aprendizado',
                    ),
                  ),
                  TextField(
                    controller: executionDifficulty,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'CD de execução',
                    ),
                  ),
                  TextField(
                    controller: training,
                    maxLength: 500,
                    maxLines: 2,
                    decoration: const InputDecoration(labelText: 'Treinamento'),
                  ),
                  TextField(
                    controller: description,
                    maxLength: 1200,
                    maxLines: 4,
                    decoration: const InputDecoration(labelText: 'Descrição'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(existing == null ? 'Aprender' : 'Salvar'),
            ),
          ],
        ),
      ),
    );
    if (accepted == true) {
      final result = _techniques.save(
        _character,
        name: name.text,
        description: description.text,
        damage: damage.text,
        training: training.text,
        costType: costType,
        cooldownTurns: int.tryParse(cooldown.text) ?? 1,
        learningDifficulty: int.tryParse(learningDifficulty.text) ?? 15,
        executionDifficulty: int.tryParse(executionDifficulty.text) ?? 10,
        editingId: existing?.id ?? '',
      );
      if (result.error.isNotEmpty && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(result.error)));
      } else {
        await _persist(result.character);
      }
    }
    name.dispose();
    damage.dispose();
    description.dispose();
    training.dispose();
    cooldown.dispose();
    learningDifficulty.dispose();
    executionDifficulty.dispose();
  }

  bool get _hasRuleContext {
    final race = _race == null
        ? null
        : _parser.parseRace(_race!, _character.raceVariant);
    final characterClass = _class == null ? null : _parser.parseClass(_class!);
    final mechanics = race?.mechanics ?? const <String, dynamic>{};
    return characterClass?.conditionalDefenseFormula != null ||
        mechanics['conditionalRollBonuses'] is List ||
        mechanics['environmentEffects'] is List ||
        mechanics['conditionalCosts'] is List ||
        mechanics['statusEffects'] is List ||
        mechanics['connection'] is Map;
  }

  Widget _ruleContextSection() {
    final race = _race == null
        ? null
        : _parser.parseRace(_race!, _character.raceVariant);
    final characterClass = _class == null ? null : _parser.parseClass(_class!);
    final mechanics = race?.mechanics ?? const <String, dynamic>{};
    final options = <({String id, String label, String description})>[];
    if (characterClass?.conditionalDefenseFormula != null) {
      options.add((
        id: 'enemyWithinTwoMeters',
        label: 'Inimigo a menos de 2 m',
        description: 'Ativa a Defesa Adaptativa da classe.',
      ));
    }
    if (((mechanics['conditionalRollBonuses'] as List?) ?? const []).any(
      (rule) => rule is Map && rule['condition'] == 'dark_or_night',
    )) {
      options.add((
        id: 'darkOrNight',
        label: 'Escuro ou noite',
        description: 'Ativa bônus raciais condicionais de rolagem.',
      ));
    }
    final environments = (mechanics['environmentEffects'] as List?) ?? const [];
    if (environments.any(
      (rule) => rule is Map && rule['environment'] == 'quente',
    )) {
      options.add((
        id: 'hotEnvironment',
        label: 'Ambiente quente',
        description: 'Aplica a penalidade racial de deslocamento.',
      ));
    }
    if (environments.any(
      (rule) => rule is Map && rule['environment'] == 'gelo',
    )) {
      options.add((
        id: 'coldEnvironment',
        label: 'Ambiente gelado',
        description: 'Aplica a penalidade racial de deslocamento.',
      ));
    }
    if (mechanics['conditionalCosts'] is List) {
      options.add((
        id: 'withoutSunlight',
        label: 'Sem luz solar',
        description: 'O Mestre define o custo adicional de Humanidade.',
      ));
    }
    if (mechanics['statusEffects'] is List) {
      options.add((
        id: 'blinded',
        label: 'Cegueira',
        description: 'Aplica o lembrete de dano racial por turno.',
      ));
    }
    if (mechanics['connection'] is Map) {
      options.add((
        id: 'separatedFromConnection',
        label: 'Separado da conexão',
        description: 'Ativa a penalidade élfica definida pelo Mestre.',
      ));
    }
    final activeEffects = <String>[
      if (_character.combatContext['hotEnvironment'] == true)
        'Deslocamento: -2 m em ambiente quente.',
      if (_character.combatContext['coldEnvironment'] == true)
        'Deslocamento: -2 m em ambiente gelado.',
      if (_character.combatContext['withoutSunlight'] == true)
        'Custo adicional de Humanidade definido pelo Mestre.',
      if (_character.combatContext['blinded'] == true)
        'Cegueira: 1d4 de dano físico por turno.',
      if (_character.combatContext['separatedFromConnection'] == true &&
          mechanics['connection'] is Map)
        'Conexão élfica: ${_character.raceConnectionPenalty.isEmpty ? 'penalidade definida pelo Mestre conforme a força do vínculo' : _character.raceConnectionPenalty}.',
    ];
    return Column(
      children: [
        for (final option in options)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(option.label),
            subtitle: Text(option.description),
            value: _character.combatContext[option.id] == true,
            onChanged: (value) => _persist(
              _character.copyWith(
                combatContext: {..._character.combatContext, option.id: value},
              ),
            ),
          ),
        if (activeEffects.isNotEmpty) ...[
          const Divider(),
          for (final effect in activeEffects)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.rule_outlined),
              title: Text(effect),
            ),
        ],
      ],
    );
  }

  Widget _resourceControl(
    String label,
    int current,
    int max,
    ValueChanged<int> onChanged,
  ) {
    final safeMax = max.clamp(0, 999999);
    final safeCurrent = current.clamp(0, safeMax);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            IconButton(
              tooltip: 'Diminuir',
              onPressed: safeCurrent <= 0
                  ? null
                  : () => onChanged(safeCurrent - 1),
              icon: const Icon(Icons.remove_circle_outline),
            ),
            Text('$safeCurrent/$safeMax'),
            IconButton(
              tooltip: 'Aumentar',
              onPressed: safeCurrent >= safeMax
                  ? null
                  : () => onChanged(safeCurrent + 1),
              icon: const Icon(Icons.add_circle_outline),
            ),
            IconButton(
              tooltip: 'Ajustar quantidade',
              onPressed: safeMax <= 0
                  ? null
                  : () => _showResourceAdjustment(
                      label,
                      safeCurrent,
                      safeMax,
                      onChanged,
                    ),
              icon: const Icon(Icons.tune),
            ),
          ],
        ),
        LinearProgressIndicator(
          value: safeMax == 0 ? 0 : safeCurrent / safeMax,
          color: label == 'Mana'
              ? (Theme.of(context).brightness == Brightness.dark
                    ? AppColors.mana
                    : AppColors.lightMana)
              : null,
          minHeight: 8,
        ),
      ],
    );
  }

  Future<void> _showResourceAdjustment(
    String label,
    int current,
    int maximum,
    ValueChanged<int> onChanged,
  ) async {
    final amount = TextEditingController(text: '1');
    final operation = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Ajustar $label'),
        content: TextField(
          controller: amount,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Quantidade'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          OutlinedButton.icon(
            onPressed: () => Navigator.pop(context, -1),
            icon: const Icon(Icons.remove),
            label: const Text('Subtrair'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(context, 1),
            icon: const Icon(Icons.add),
            label: const Text('Somar'),
          ),
        ],
      ),
    );
    final value = int.tryParse(amount.text) ?? 0;
    amount.dispose();
    if (operation == null || value <= 0) return;
    onChanged((current + operation * value).clamp(0, maximum));
  }

  Widget _deathSaveControls() {
    final successes = _character.resources['deathSuccesses'] ?? 0;
    final failures = _character.resources['deathFailures'] ?? 0;
    final dead = _character.resources['dead'] == 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          dead ? 'Personagem morto' : 'Testes contra a morte',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        Text('Acertos $successes/3 · Erros $failures/3'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton(
              onPressed: dead
                  ? null
                  : () =>
                        _persist(_deathSaves.record(_character, success: true)),
              child: const Text('Registrar acerto'),
            ),
            OutlinedButton(
              onPressed: dead
                  ? null
                  : () => _persist(
                      _deathSaves.record(_character, success: false),
                    ),
              child: const Text('Registrar erro'),
            ),
            TextButton(
              onPressed: () => _persist(_deathSaves.reset(_character)),
              child: const Text('Zerar testes'),
            ),
          ],
        ),
        const Text('Com 3 acertos, o personagem retorna com 1 de vida.'),
      ],
    );
  }

  Widget _arrowPower() => DropdownButtonFormField<int>(
    isExpanded: true,
    initialValue: _arrowSides,
    decoration: const InputDecoration(labelText: 'Manifestação'),
    items: [
      for (final entry in ClassActionService.arrowCosts.entries)
        DropdownMenuItem(
          value: entry.key,
          child: Text('2d${entry.key} · ${entry.value} PM'),
        ),
    ],
    onChanged: (value) => setState(() => _arrowSides = value ?? 4),
  );

  Widget _infusionSection() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _arrowPower(),
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          OutlinedButton.icon(
            onPressed: () => _persist(
              _classActions.advanceSpectralTurn(_character, attacked: true),
            ),
            icon: const Icon(Icons.refresh),
            label: const Text('Novo turno · atacou'),
          ),
          OutlinedButton(
            onPressed: () => _persist(
              _classActions.advanceSpectralTurn(_character, attacked: false),
            ),
            child: const Text('Não atacou'),
          ),
          OutlinedButton(
            onPressed: () => _persist(
              _classActions.advanceSpectralTurn(_character, tookDamage: true),
            ),
            child: const Text('Sofreu dano'),
          ),
        ],
      ),
      const SizedBox(height: 10),
      for (final infusion in ClassActionService.infusions)
        Card(
          child: ListTile(
            title: Text('Infusão: ${infusion.name}'),
            subtitle: Text(
              '${infusion.effect}\n${_infusionDamageLabel(infusion)}\n${_infusionManaCost(infusion)} PM no total',
            ),
            isThreeLine: true,
            trailing: FilledButton(
              onPressed: () => _useInfusion(infusion),
              child: const Text('Aplicar'),
            ),
          ),
        ),
    ],
  );

  List<CharacterSpell> get _spectralSpellPresets => [
    CharacterSpell(
      id: 'preset_spectral_arrow',
      name: 'Flecha Mágica',
      type: 'Espectral',
      topic: 'Flecha Mágica',
      description:
          'Manifestação: 1 PM para 2d4, 3 PM para 2d6 ou 6 PM para 2d8.',
      manaCost: 1,
      damage: '2d4',
      range: 'Alcance do arco',
      actionType: 'spectral_arrow',
      actionId: 'spectral_arrow',
      createdAt: DateTime.now(),
    ),
    for (final infusion in ClassActionService.infusions)
      CharacterSpell(
        id: 'preset_${infusion.id}',
        name: 'Infusão: ${infusion.name}',
        type: 'Espectral',
        topic: 'Flecha Mágica · Aprimoramentos',
        description: infusion.effect,
        manaCost: infusion.manaCost,
        focusCost: infusion.focusCost,
        damage: switch (infusion.id) {
          'impact' => '2d4 +1; com 3 Cadência, 2d4 +2',
          'spectral' => '2d4; até 2 ataques encadeados',
          _ => '2d4',
        },
        range: 'Alcance do arco',
        actionType: 'spectral_infusion',
        actionId: infusion.id,
        createdAt: DateTime.now(),
      ),
  ];

  Future<void> _addSpectralPreset(CharacterSpell preset) => _persist(
    _character.copyWith(
      spells: [
        CharacterSpell(
          id: newId('spell'),
          name: preset.name,
          type: preset.type,
          topic: preset.topic,
          description: preset.description,
          manaCost: preset.manaCost,
          focusCost: preset.focusCost,
          humanityCost: preset.humanityCost,
          damage: preset.damage,
          range: preset.range,
          actionType: preset.actionType,
          actionId: preset.actionId,
          createdAt: DateTime.now(),
        ),
        ..._character.spells,
      ],
    ),
  );

  Widget _spellbookSection() {
    final spectralArcher =
        normalizeCatalogText(_class?.name ?? '') == 'arqueiro espectral';
    final ownedActionIds = _character.spells
        .map((spell) => spell.actionId)
        .where((id) => id.isNotEmpty)
        .toSet();
    final availableClassSpells = spectralArcher
        ? _spectralSpellPresets
              .where((spell) => !ownedActionIds.contains(spell.actionId))
              .toList()
        : <CharacterSpell>[];
    final grouped = <String, List<CharacterSpell>>{};
    for (final spell in _character.spells) {
      final topic = spell.topic.trim().isEmpty ? 'Sem tópico' : spell.topic;
      grouped.putIfAbsent(topic, () => []).add(spell);
    }
    final topics = grouped.keys.toList()
      ..sort((left, right) => left.compareTo(right));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            Chip(
              label: Text(
                'Mana ${_character.currentMana}/${_character.maxMana}',
              ),
            ),
            Chip(
              label: Text('Foco ${_character.resources['focoCurrent'] ?? 0}'),
            ),
            Chip(label: Text('Humanidade ${_humanity.humanity(_character)}')),
            Chip(label: Text('${_character.spells.length} magias')),
          ],
        ),
        const SizedBox(height: 12),
        if (spectralArcher) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              border: Border(
                left: BorderSide(
                  color: Theme.of(context).colorScheme.tertiary,
                  width: 3,
                ),
              ),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _arrowPower(),
                if (availableClassSpells.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: [
                      for (final spell in availableClassSpells)
                        OutlinedButton.icon(
                          onPressed: () => _addSpectralPreset(spell),
                          icon: const Icon(Icons.add),
                          label: Text(spell.name),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _addExistingSpell,
                icon: const Icon(Icons.library_add_outlined),
                label: const Text('Adicionar existente'),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.outlined(
              tooltip: 'Criar magia personalizada',
              onPressed: _addSpell,
              icon: const Icon(Icons.add),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (topics.isEmpty)
          const Center(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 36),
              child: Text(
                'Adicione magias do catálogo para montar o grimório.',
              ),
            ),
          )
        else
          for (final topic in topics)
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ExpansionTile(
                key: PageStorageKey('spell_topic_$topic'),
                initiallyExpanded: true,
                title: Text(topic),
                subtitle: Text('${grouped[topic]!.length} magia(s)'),
                children: [
                  for (final spell in grouped[topic]!) _spellTile(spell),
                ],
              ),
            ),
        if (_character.actionHistory.isNotEmpty)
          ExpansionTile(
            key: const PageStorageKey('Histórico de uso'),
            tilePadding: EdgeInsets.zero,
            title: const Text('Histórico de uso'),
            children: [
              for (final action in _character.actionHistory.take(20))
                ListTile(
                  title: Text(action.name),
                  subtitle: Text(
                    '${action.result} · ${action.manaSpent} PM · ${action.focusSpent} Foco · ${action.humanitySpent} Humanidade',
                  ),
                ),
            ],
          ),
      ],
    );
  }

  Widget _spellTile(CharacterSpell spell) {
    if (spell.actionType.startsWith('spectral_')) {
      final preset = _spectralSpellPresets
          .where((item) => item.actionId == spell.actionId)
          .firstOrNull;
      if (preset != null) {
        spell = CharacterSpell.fromJson({
          ...spell.toJson(),
          'description': preset.description,
          'focusCost': 0,
          'manaCost': preset.manaCost,
          'damage': preset.damage.replaceAll('2d4', '2d$_arrowSides'),
        });
      }
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(7),
            child: RpgImage(
              url: spell.imageUrl,
              width: 56,
              height: 56,
              icon: Icons.auto_awesome_outlined,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(spell.name, style: Theme.of(context).textTheme.titleSmall),
                Text(
                  '${spell.type}${spell.degree > 0 ? ' · Grau ${spell.degree}' : ''} · ${_spellManaCost(spell)} PM${spell.focusCost > 0 ? ' · ${spell.focusCost} Foco' : ''}${spell.humanityCost > 0 && !(spell.type == 'Divina' && _humanity.humanity(_character) <= 10) ? ' · ${spell.humanityCost} HM' : ''}',
                ),
                Text(
                  spell.mastered
                      ? 'Estável após 3 sucessos'
                      : '${spell.successfulUses}/3 usos bem-sucedidos',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (spell.damage.isNotEmpty)
                  Text(
                    'Dano/Efeito: ${spell.damage}${_corruption.isDemonicSpell(spell) && _corruption.damageBonus(_character) > 0 ? ' · +${_corruption.damageBonus(_character)} pela Corrupção' : ''}',
                  ),
                if (spell.range.isNotEmpty) Text('Alcance: ${spell.range}'),
                if (spell.description.isNotEmpty) Text(spell.description),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    FilledButton(
                      onPressed: () => _castSpell(spell, true),
                      child: const Text('Usar'),
                    ),
                    OutlinedButton(
                      onPressed: () => _castSpell(spell, false),
                      child: const Text('Falha'),
                    ),
                    if (!spell.actionType.startsWith('spectral_'))
                      OutlinedButton(
                        onPressed: () =>
                            _castSpell(spell, false, criticalFailure: true),
                        child: const Text('Falha crítica'),
                      ),
                    IconButton.outlined(
                      tooltip: 'Organizar tópico',
                      onPressed: () => _editSpellTopic(spell),
                      icon: const Icon(Icons.drive_file_move_outline),
                    ),
                    IconButton.outlined(
                      tooltip: 'Remover magia',
                      onPressed: () => _removeSpell(spell),
                      icon: const Icon(Icons.delete_outline),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Kept while old saves are migrated through the same casting helpers.
  // ignore: unused_element
  Widget _classActionsSection() {
    final spectralArcher =
        normalizeCatalogText(_class?.name ?? '') == 'arqueiro espectral';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (spectralArcher) ...[
          Text(
            'Flechas mágicas do Arqueiro Espectral',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const Text(
            'Informe o dano obtido com o arco ao usar. A ficha aplica o dano da infusão, a Cadência e a penalidade de PM por múltiplos ataques.',
          ),
          const SizedBox(height: 10),
          for (final infusion in ClassActionService.infusions)
            Card(
              child: ListTile(
                title: Text('Flecha ${infusion.name}'),
                subtitle: Text(
                  '${infusion.effect}\n${_infusionDamageLabel(infusion)}\n${_infusionManaCost(infusion)} PM · ${infusion.focusCost} Foco',
                ),
                isThreeLine: true,
                trailing: FilledButton(
                  onPressed: () => _useInfusion(infusion),
                  child: const Text('Usar'),
                ),
              ),
            ),
          const Divider(height: 28),
        ],
        Row(
          children: [
            Expanded(
              child: Text(
                'Grimório pessoal',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            IconButton(
              tooltip: 'Criar magia',
              onPressed: _addSpell,
              icon: const Icon(Icons.add_circle_outline),
            ),
          ],
        ),
        if (_character.spells.isEmpty)
          const Text('Nenhuma magia criada.')
        else
          for (final spell in _character.spells)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            spell.name,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Remover magia',
                          onPressed: () => _removeSpell(spell),
                          icon: const Icon(Icons.delete_outline),
                        ),
                      ],
                    ),
                    Text(
                      '${spell.type}${spell.degree > 0 ? ' · Grau ${spell.degree}' : ''} · ${_spellManaCost(spell)} PM · ${spell.focusCost} Foco · ${spell.humanityCost} Humanidade',
                    ),
                    Text(
                      spell.mastered
                          ? 'Estável após 3 sucessos'
                          : '${spell.successfulUses}/3 usos bem-sucedidos',
                    ),
                    if (spell.description.isNotEmpty) Text(spell.description),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        FilledButton(
                          onPressed: () => _castSpell(spell, true),
                          child: const Text('Usar com sucesso'),
                        ),
                        OutlinedButton(
                          onPressed: () => _castSpell(spell, false),
                          child: const Text('Registrar falha'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        if (_character.actionHistory.isNotEmpty)
          ExpansionTile(
            key: const PageStorageKey('Histórico de ações'),
            tilePadding: EdgeInsets.zero,
            title: const Text('Histórico de ações'),
            children: [
              for (final action in _character.actionHistory.take(20))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(action.name),
                  subtitle: Text(
                    '${action.result} · ${action.manaSpent} PM · ${action.focusSpent} Foco · ${action.humanitySpent} Humanidade',
                  ),
                ),
            ],
          ),
      ],
    );
  }

  int _infusionManaCost(SpectralInfusion infusion) {
    final cadence = _character.resources['cadenciaCurrent'] ?? 0;
    return _arrowCost + _classActions.infusionManaCost(infusion, cadence, 1);
  }

  String _infusionDamageLabel(SpectralInfusion infusion) =>
      switch (infusion.id) {
        'impact' => 'Dano: 2d$_arrowSides +1; +2 com 3 Cadência',
        'spectral' =>
          'Dano: 2d$_arrowSides; no acerto, até 2 ataques encadeados',
        _ => 'Dano: 2d$_arrowSides',
      };

  Future<void> _useInfusion(
    SpectralInfusion infusion, {
    bool successful = true,
    String spellId = '',
  }) async {
    final baseDamage = TextEditingController(text: '2');
    final attacks = TextEditingController(text: '1');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Infusão: ${infusion.name}'),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: baseDamage,
              autofocus: true,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Resultado dos 2d$_arrowSides',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: attacks,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Ataques no turno'),
            ),
            const SizedBox(height: 12),
            ValueListenableBuilder(
              valueListenable: attacks,
              builder: (context, value, _) {
                final count = (int.tryParse(value.text) ?? 1).clamp(1, 99);
                final extra = _classActions.infusionManaCost(
                  infusion,
                  _character.resources['cadenciaCurrent'] ?? 0,
                  count,
                );
                return Text(
                  '${_arrowCost + extra} PM ($_arrowCost da flecha + $extra da infusão)',
                );
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Aplicar infusão'),
          ),
        ],
      ),
    );
    final damage = (int.tryParse(baseDamage.text) ?? 0).clamp(0, 999999);
    final attackCount = (int.tryParse(attacks.text) ?? 1).clamp(1, 99);
    baseDamage.dispose();
    attacks.dispose();
    if (confirmed != true) return;
    final result = _classActions.useInfusion(
      _character,
      infusion,
      baseDamage: damage,
      sides: _arrowSides,
      successful: successful,
      spellId: spellId,
      attacksThisTurn: attackCount,
    );
    if (!result.succeeded) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(result.error)));
      }
      return;
    }
    await _persist(result.character);
  }

  Future<void> _addExistingSpell() async {
    var query = '';
    final owned = _character.spells
        .map((spell) => spell.catalogId)
        .where((id) => id.isNotEmpty)
        .toSet();
    final ownedActions = _character.spells
        .map((spell) => spell.actionId)
        .where((id) => id.isNotEmpty)
        .toSet();
    final selected = await showModalBottomSheet<CatalogEntry>(
      context: context,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) {
          final normalizedQuery = normalizeCatalogText(query);
          final available = widget.catalog.spells.where((entry) {
            final metadata = _ruleMetadata(entry);
            final className = metadata['className']?.toString() ?? '';
            final actionId = metadata['actionId']?.toString() ?? '';
            final allowedClass =
                className.isEmpty ||
                normalizeCatalogText(className) ==
                    normalizeCatalogText(_class?.name ?? '');
            return allowedClass &&
                (actionId.isEmpty || !ownedActions.contains(actionId)) &&
                !owned.contains(entry.id) &&
                normalizeCatalogText(
                  '${entry.name} ${entry.description} ${entry.labels.map((label) => label.name).join(' ')}',
                ).contains(normalizedQuery);
          }).toList();
          return SafeArea(
            child: SizedBox(
              height: MediaQuery.sizeOf(context).height * .78,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                    child: TextField(
                      autofocus: true,
                      decoration: const InputDecoration(
                        labelText: 'Buscar magia oficial',
                        prefixIcon: Icon(Icons.search),
                      ),
                      onChanged: (value) => setSheetState(() => query = value),
                    ),
                  ),
                  Expanded(
                    child: available.isEmpty
                        ? const Center(child: Text('Nenhuma magia disponível.'))
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                            itemCount: available.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 7),
                            itemBuilder: (context, index) {
                              final entry = available[index];
                              final spell = _catalogSpell(entry);
                              return Card(
                                child: ListTile(
                                  leading: ClipRRect(
                                    borderRadius: BorderRadius.circular(7),
                                    child: RpgImage(
                                      url: entry.imageUrl,
                                      width: 50,
                                      height: 50,
                                      icon: Icons.auto_awesome_outlined,
                                    ),
                                  ),
                                  title: Text(entry.name),
                                  subtitle: Text(
                                    '${spell.topic} · ${spell.manaCost} PM · ${spell.humanityCost} HM\n${spell.damage.isNotEmpty ? spell.damage : spell.description}',
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  isThreeLine: true,
                                  trailing: const Icon(
                                    Icons.add_circle_outline,
                                  ),
                                  onTap: () => Navigator.pop(context, entry),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (selected == null) return;
    await _persist(
      _character.copyWith(
        spells: [_catalogSpell(selected), ..._character.spells],
      ),
    );
  }

  CharacterSpell _catalogSpell(CatalogEntry entry) {
    final metadata = _ruleMetadata(entry);
    final costs = Map<String, dynamic>.from(
      (metadata['costs'] as Map?) ?? const {},
    );
    const schools = {
      'arcana': 'Arcana',
      'divina': 'Divina',
      'espectral': 'Espectral',
      'elemental': 'Elemental',
      'demoniaca': 'Demoníaca',
      'natural': 'Natural',
      'outra': 'Outra',
    };
    return CharacterSpell(
      id: newId('spell'),
      catalogId: entry.id,
      name: entry.name,
      type:
          schools[normalizeCatalogText('${metadata['school'] ?? ''}')] ??
          'Comum',
      topic: metadata['topic']?.toString().trim().isNotEmpty == true
          ? metadata['topic'].toString()
          : 'Sem tópico',
      description: _spellSummary(entry),
      manaCost: (costs['mana'] as num?)?.toInt() ?? 0,
      focusCost: (costs['focus'] as num?)?.toInt() ?? 0,
      humanityCost: (costs['humanity'] as num?)?.toInt() ?? 0,
      range: metadata['range']?.toString() ?? '',
      damage: metadata['damage']?.toString() ?? '',
      degree:
          (metadata['degree'] as num?)?.toInt() ??
          (metadata['level'] as num?)?.toInt() ??
          0,
      imageUrl: entry.imageUrl,
      actionType: metadata['actionType']?.toString() ?? '',
      actionId: metadata['actionId']?.toString() ?? '',
      createdAt: DateTime.now(),
    );
  }

  Map<String, dynamic> _ruleMetadata(CatalogEntry entry) {
    final match = RegExp(
      r'<!-- RPG_RULES_JSON_START -->([\s\S]*?)<!-- RPG_RULES_JSON_END -->',
    ).firstMatch(entry.description);
    if (match == null) return {};
    try {
      return Map<String, dynamic>.from(jsonDecode(match.group(1)!.trim()));
    } catch (_) {
      return {};
    }
  }

  String _spellSummary(CatalogEntry entry) => entry.displayDescription
      .split(RegExp(r'\r?\n'))
      .where(
        (line) =>
            line.isNotEmpty &&
            !line.startsWith('# ') &&
            !RegExp(
              r'^\*\*(Tipo|Nível|Tópico|Classe|Custo|Alcance|Dano/Efeito):\*\*',
              caseSensitive: false,
            ).hasMatch(line),
      )
      .join('\n')
      .trim();

  Future<void> _editSpellTopic(CharacterSpell spell) async {
    final controller = TextEditingController(text: spell.topic);
    final topic = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Organizar magia'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Tópico',
            hintText: 'Ex.: Favoritas, Grau 1, Cura',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (topic == null) return;
    await _persist(
      _character.copyWith(
        spells: _character.spells
            .map(
              (item) => item.id == spell.id
                  ? item.copyWith(topic: topic.isEmpty ? 'Sem tópico' : topic)
                  : item,
            )
            .toList(),
      ),
    );
  }

  Future<void> _castSpell(
    CharacterSpell spell,
    bool successful, {
    bool criticalFailure = false,
  }) async {
    if (spell.actionType == 'spectral_arrow') {
      final result = _classActions.useMagicArrow(
        _character,
        spell,
        successful: successful,
        sides: _arrowSides,
      );
      await _persist(result.character);
      return;
    }
    if (spell.actionType == 'spectral_infusion') {
      await _castSpectralInfusion(spell, successful);
      return;
    }
    final result = _classActions.useSpell(
      _character,
      spell,
      successful: successful,
      criticalFailure: criticalFailure,
    );
    if (!result.succeeded) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(result.error)));
      }
      return;
    }
    await _persist(result.character);
  }

  Future<void> _castSpectralInfusion(
    CharacterSpell spell,
    bool successful,
  ) async {
    final infusion = ClassActionService.infusions
        .where((item) => item.id == spell.actionId)
        .firstOrNull;
    if (infusion == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Infusão do catálogo não encontrada.')),
      );
      return;
    }
    await _useInfusion(infusion, successful: successful, spellId: spell.id);
  }

  Future<void> _removeSpell(CharacterSpell spell) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remover magia'),
        content: Text('Remover ${spell.name} do grimório?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remover'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _persist(
      _character.copyWith(
        spells: _character.spells.where((item) => item.id != spell.id).toList(),
      ),
    );
  }

  Future<void> _addSpell() async {
    final name = TextEditingController();
    final topic = TextEditingController(text: 'Sem tópico');
    final description = TextEditingController();
    final damage = TextEditingController();
    final range = TextEditingController();
    final mana = TextEditingController(text: '0');
    final focus = TextEditingController(text: '0');
    final humanity = TextEditingController(text: '0');
    var type = 'Comum';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Criar magia'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'Nome'),
                ),
                TextField(
                  controller: topic,
                  decoration: const InputDecoration(labelText: 'Tópico'),
                ),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: type,
                  decoration: const InputDecoration(labelText: 'Tipo'),
                  items:
                      const [
                            'Comum',
                            'Espiritual',
                            'Divina',
                            'Feitiço',
                            'Demoníaca',
                          ]
                          .map(
                            (value) => DropdownMenuItem(
                              value: value,
                              child: Text(value),
                            ),
                          )
                          .toList(),
                  onChanged: (value) =>
                      setDialogState(() => type = value ?? type),
                ),
                TextField(
                  controller: mana,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Custo de Mana'),
                ),
                TextField(
                  controller: focus,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Custo de Foco'),
                ),
                TextField(
                  controller: humanity,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Custo de Humanidade',
                  ),
                ),
                TextField(
                  controller: damage,
                  decoration: const InputDecoration(
                    labelText: 'Dano ou efeito',
                  ),
                ),
                TextField(
                  controller: range,
                  decoration: const InputDecoration(labelText: 'Alcance'),
                ),
                TextField(
                  controller: description,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(labelText: 'Descrição'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Criar'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true && name.text.trim().isNotEmpty) {
      await _persist(
        _character.copyWith(
          spells: [
            CharacterSpell(
              id: newId('spell'),
              name: name.text.trim(),
              type: type,
              topic: topic.text.trim().isEmpty
                  ? 'Sem tópico'
                  : topic.text.trim(),
              description: description.text.trim(),
              damage: damage.text.trim(),
              range: range.text.trim(),
              manaCost: (int.tryParse(mana.text) ?? 0).clamp(0, 999),
              focusCost: (int.tryParse(focus.text) ?? 0).clamp(0, 999),
              humanityCost: (int.tryParse(humanity.text) ?? 0).clamp(0, 100),
              createdAt: DateTime.now(),
            ),
            ..._character.spells,
          ],
        ),
      );
    }
    name.dispose();
    topic.dispose();
    description.dispose();
    damage.dispose();
    range.dispose();
    mana.dispose();
    focus.dispose();
    humanity.dispose();
  }

  Widget _humanitySection() {
    final humanity = _humanity.humanity(_character);
    final divinity = _humanity.divinity(_character);
    final status = _humanity.status(_character, className: _class?.name ?? '');
    final accuracyBonus = _humanity.divineAccuracyBonus(_character);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _humanityBar('Humanidade', humanity, 100),
        const SizedBox(height: 12),
        _humanityBar('Divindade', divinity, 100),
        const SizedBox(height: 14),
        Text(status.name, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(status.description),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            Chip(
              label: Text(
                status.resistanceDifficulty == null
                    ? (humanity == 1 ? 'CD Divina especial' : 'CD Divina —')
                    : 'CD Divina ${status.resistanceDifficulty}',
              ),
            ),
            Chip(
              label: Text(
                'Resistência +${_humanity.resistanceBonus(_character)}',
              ),
            ),
            Chip(label: Text('Acerto divino +$accuracyBonus')),
            if (_humanity.getFaithDamageBonus(_character))
              Chip(
                label: Text(
                  'Dano divino +${_humanity.faithDamageBonus(_character)} (5% da Divindade)',
                ),
              ),
            if (!status.playable)
              const Chip(label: Text('Personagem injogável')),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: humanity <= 0
                  ? null
                  : () => _changeHumanity(spend: true),
              icon: const Icon(Icons.local_fire_department_outlined),
              label: const Text('Gastar Humanidade'),
            ),
            OutlinedButton.icon(
              onPressed: humanity <= 1 || humanity >= 100
                  ? null
                  : () => _changeHumanity(spend: false),
              icon: const Icon(Icons.healing_outlined),
              label: const Text('Restaurar'),
            ),
            OutlinedButton.icon(
              onPressed: status.resistanceDifficulty == null
                  ? null
                  : _rollDivineResistance,
              icon: const Icon(Icons.casino_outlined),
              label: const Text('Resistência Divina'),
            ),
            OutlinedButton(
              onPressed: humanity <= 1 || humanity >= 100
                  ? null
                  : () => _persist(
                      _humanity.restore(
                        _character,
                        5,
                        'Recuperação ao fim do combate',
                      ),
                    ),
              child: const Text('Fim do combate +5'),
            ),
            OutlinedButton(
              onPressed: humanity <= 1 || humanity >= 100
                  ? null
                  : () => _persist(
                      _humanity.restore(
                        _character,
                        10,
                        'Recuperação após 5 turnos',
                      ),
                    ),
              child: const Text('5 turnos +10'),
            ),
            OutlinedButton(
              onPressed: humanity <= 1 || humanity >= 100
                  ? null
                  : () => _persist(
                      _humanity.restore(_character, 100, 'Descanso completo'),
                    ),
              child: const Text('Descanso completo'),
            ),
          ],
        ),
        if (_character.humanityHistory.isNotEmpty) ...[
          const Divider(height: 28),
          ExpansionTile(
            key: const PageStorageKey('Histórico de Humanidade'),
            tilePadding: EdgeInsets.zero,
            title: const Text('Histórico de Humanidade'),
            children: [
              for (final record in _character.humanityHistory.take(20))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(record.reason),
                  subtitle: Text(
                    'Humanidade ${record.humanityBefore} → ${record.humanityAfter} · '
                    'Divindade ${record.divinityBefore} → ${record.divinityAfter}',
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _luckSection() {
    final luck = (_character.resources['luck'] ?? 0).clamp(0, 3);
    final pending = _character.resources['pendingLuckBonus'] ?? 0;
    final last = _character.rollHistory.firstOrNull;
    final eligible =
        last != null &&
        (luck != 3 || last.die == 'd20' || last.type == 'damage');
    final description = switch (luck) {
      1 => 'Repete uma rolagem; o segundo resultado é obrigatório.',
      2 => 'Escolha entre repetir e manter o maior resultado ou adicionar +3.',
      3 => 'Transforma um d20 em 20 natural ou maximiza uma rolagem de dano.',
      _ => 'Nenhum efeito de Sorte ativo.',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            Chip(label: Text('Nível ativo $luck')),
            Chip(label: Text('Bônus pendente +$pending')),
          ],
        ),
        const SizedBox(height: 8),
        Text(description),
        if (last != null) Text('${last.name} · ${last.finalResult}'),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: luck == 0 || !eligible ? null : () => _useLuck(),
              icon: const Icon(Icons.auto_awesome),
              label: Text(luck == 2 ? 'Manter o maior' : 'Usar Sorte'),
            ),
            if (luck == 2)
              OutlinedButton(
                onPressed: eligible ? () => _useLuck(bonus: true) : null,
                child: const Text('Somar +3'),
              ),
            OutlinedButton(
              onPressed: luck == 0 && pending == 0
                  ? null
                  : () => _persist(
                      _character.copyWith(
                        resources: {
                          ..._character.resources,
                          'luck': 0,
                          'pendingLuckBonus': 0,
                        },
                      ),
                    ),
              child: const Text('Encerrar sessão'),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _useLuck({bool bonus = false}) async {
    final luck = (_character.resources['luck'] ?? 0).clamp(0, 3);
    final last = _character.rollHistory.firstOrNull;
    if (luck == 0 || last == null) return;
    final sides = int.tryParse(last.die.replaceFirst('d', ''));
    if (sides == null || sides < 2) return;
    final label = switch (luck) {
      1 => 'Segunda chance',
      2 => bonus ? '+3 no resultado' : 'Favor da Sorte',
      _ => 'Intervenção do Destino',
    };
    var roll = last;
    if (!bonus && luck != 3) {
      final reroll = await DiceResultModal.show(
        context,
        characterId: _character.id,
        type: last.type,
        name: label,
        sides: sides,
        modifiers: last.modifiers,
        penalties: last.penalties,
      );
      if (reroll == null) return;
      if (luck == 1 || reroll.finalResult >= last.finalResult) roll = reroll;
    }
    final modified = DiceRollRecord(
      id: newId('luck'),
      characterId: _character.id,
      name: label,
      type: last.type,
      die: last.die,
      rawResult: luck == 3 ? sides : roll.rawResult,
      finalResult:
          roll.finalResult +
          (bonus
              ? 3
              : luck == 3
              ? sides - last.rawResult
              : 0),
      modifiers: [
        ...roll.modifiers,
        if (bonus)
          Modifier(
            id: 'luck_bonus',
            sourceId: _character.id,
            sourceName: 'Sorte',
            sourceType: 'luck',
            targetType: 'roll',
            targetId: last.type,
            value: 3,
          ),
      ],
      penalties: last.penalties,
      createdAt: DateTime.now(),
      origin: 'luck',
    );
    await _persist(
      _character.copyWith(
        resources: {..._character.resources, 'luck': 0, 'pendingLuckBonus': 0},
        rollHistory: [modified, ..._character.rollHistory].take(30).toList(),
        actionHistory: [
          ActionUseRecord(
            id: newId('luck'),
            name: 'Sorte $luck',
            result: label,
            createdAt: DateTime.now(),
          ),
          ..._character.actionHistory,
        ].take(100).toList(),
      ),
    );
  }

  DiceRollRecord _applyPendingLuck(DiceRollRecord record) {
    final bonus = _character.resources['pendingLuckBonus'] ?? 0;
    if (bonus <= 0) return record;
    return DiceRollRecord(
      id: record.id,
      characterId: record.characterId,
      type: record.type,
      name: record.name,
      die: record.die,
      rawResult: record.rawResult,
      firstResult: record.firstResult,
      finalResult: record.finalResult + bonus,
      secondaryResult: record.secondaryResult,
      rollMode: record.rollMode,
      createdAt: record.createdAt,
      modifiers: [
        ...record.modifiers,
        Modifier(
          id: 'luck_bonus',
          sourceId: _character.id,
          sourceName: 'Sorte',
          sourceType: 'luck',
          targetType: 'roll',
          targetId: record.type,
          value: bonus,
        ),
      ],
      penalties: record.penalties,
      origin: record.origin,
    );
  }

  Future<void> _persistRoll(DiceRollRecord record, {String? swordsmanAction}) =>
      _persistRolls([record], swordsmanAction: swordsmanAction);

  Future<void> _persistRolls(
    List<DiceRollRecord> records, {
    String? swordsmanAction,
  }) async {
    final adjusted = [
      for (var index = 0; index < records.length; index++)
        index == 0 ? _applyPendingLuck(records[index]) : records[index],
    ];
    final next = swordsmanAction == null
        ? _character
        : _swordsman.markAction(_character, swordsmanAction);
    await _persist(
      next.copyWith(
        resources: {...next.resources, 'pendingLuckBonus': 0},
        rollHistory: [
          ...adjusted.reversed,
          ...next.rollHistory,
        ].take(30).toList(),
      ),
    );
  }

  Widget _swordsmanSection() {
    final state = _swordsman.state(_character);
    final inCombat = _character.combatContext['inCombat'] == true;
    final concentration = state.threats == 0
        ? 'Sem alvo focado'
        : switch (state.concentration) {
            0 => 'Total',
            1 => 'Dividida',
            _ => 'Quebrada',
          };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Concentração: $concentration · ${state.threats} ameaça(s)'),
        const SizedBox(height: 8),
        DropdownButtonFormField<int>(
          isExpanded: true,
          key: ValueKey('swordsman_threats_${state.threats}'),
          initialValue: state.threats,
          decoration: const InputDecoration(
            labelText: 'Ameaças que exigem atenção',
          ),
          items: [
            for (var count = 0; count <= 20; count++)
              DropdownMenuItem(value: count, child: Text('$count')),
          ],
          onChanged: (count) {
            if (count != null) {
              _persist(_swordsman.setThreats(_character, count));
            }
          },
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<AttributeId>(
          isExpanded: true,
          key: ValueKey(
            'swordsman_attribute_${_swordsmanAttackAttribute.name}',
          ),
          initialValue: _swordsmanAttackAttribute,
          decoration: const InputDecoration(labelText: 'Atributo do ataque'),
          items: const [
            DropdownMenuItem(
              value: AttributeId.dexterity,
              child: Text('Destreza'),
            ),
            DropdownMenuItem(value: AttributeId.strength, child: Text('Força')),
          ],
          onChanged: (value) {
            if (value != null) {
              setState(() => _swordsmanAttackAttribute = value);
            }
          },
        ),
        SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          title: const Text('Usando espada especializada (+1)'),
          value: _swordsmanSpecializedSword,
          onChanged: (value) =>
              setState(() => _swordsmanSpecializedSword = value),
        ),
        SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          title: const Text('Ataque em área contra Esquiva'),
          value: _swordsmanAreaAttack,
          onChanged: (value) => setState(() => _swordsmanAreaAttack = value),
        ),
        if (!inCombat)
          FilledButton.icon(
            onPressed: () =>
                _persist(_techniques.setCombatState(_character, true)),
            icon: const Icon(Icons.sports_martial_arts),
            label: const Text('Iniciar combate'),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton(
              onPressed: inCombat
                  ? () => _persist(_swordsman.startTurn(_character))
                  : null,
              child: const Text('Início do turno'),
            ),
            FilledButton(
              onPressed: inCombat ? () => _rollSwordsmanAttack() : null,
              child: const Text('Ataque de espada'),
            ),
            if (_character.level >= 2)
              OutlinedButton(
                onPressed: inCombat && !state.dodgeUsed
                    ? _rollSwordsmanDodge
                    : null,
                child: const Text('Esquiva Instintiva'),
              ),
            if (_character.level >= 3)
              OutlinedButton(
                onPressed:
                    inCombat &&
                        state.threats > 0 &&
                        !state.openingUsed &&
                        state.concentration < 2
                    ? () => _rollSwordsmanAttack(opening: true)
                    : null,
                child: const Text('Ataque de Abertura'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (_character.level >= 5)
          const Text(
            'Contra-Ataque Duplo: dois testes de ataque consecutivos, cada um com dano próprio se acertar.',
          ),
        const Text(
          'Concentração Total: +1 no acerto e na Esquiva contra o alvo focado. Em Concentração Dividida, a Abertura tem desvantagem. A Especialização só vale com o tipo de espada escolhido.',
        ),
      ],
    );
  }

  Future<void> _rollSwordsmanAttack({bool opening = false}) async {
    final state = _swordsman.state(_character);
    final base = _attributes
        .calculate(_character, _swordsmanAttackAttribute, _character.modifiers)
        .total;
    final modifiers = <Modifier>[
      Modifier(
        id: 'swordsman_attribute',
        sourceId: _character.id,
        sourceName: _swordsmanAttackAttribute.label,
        sourceType: 'attribute',
        targetType: 'roll',
        targetId: 'attack',
        value: base,
      ),
      if (_swordsmanSpecializedSword)
        Modifier(
          id: 'swordsman_specialization',
          sourceId: _character.id,
          sourceName: 'Especialização em Espada',
          sourceType: 'class',
          targetType: 'roll',
          targetId: 'attack',
          value: 1,
        ),
      if (state.threats > 0 && state.concentration == 0)
        Modifier(
          id: 'swordsman_focus',
          sourceId: _character.id,
          sourceName: 'Concentração Total',
          sourceType: 'class',
          targetType: 'roll',
          targetId: 'attack',
          value: 1,
        ),
    ];
    final result = await DiceResultModal.show(
      context,
      characterId: _character.id,
      type: 'attack',
      name: opening
          ? (_character.level >= 5
                ? 'Ataque de Abertura · golpe 1 de 2'
                : 'Ataque de Abertura')
          : 'Ataque de espada',
      sides: 20,
      modifiers: modifiers,
      rollMode: opening && state.concentration == 1 ? 'disadvantage' : 'normal',
    );
    if (result == null) return;
    if (opening && _character.level >= 5 && mounted) {
      final second = await DiceResultModal.show(
        context,
        characterId: _character.id,
        type: 'attack',
        name: 'Ataque de Abertura · golpe 2 de 2',
        sides: 20,
        modifiers: modifiers,
        rollMode: state.concentration == 1 ? 'disadvantage' : 'normal',
      );
      if (second != null) {
        await _persistRolls([result, second], swordsmanAction: 'opening');
      } else {
        await _persistRoll(result, swordsmanAction: 'opening');
      }
    } else {
      await _persistRoll(result, swordsmanAction: opening ? 'opening' : null);
    }
  }

  Future<void> _rollSwordsmanDodge() async {
    final state = _swordsman.state(_character);
    final entries = widget.catalog.skills
        .where((item) => normalizeCatalogText(item.name) == 'acrobacia')
        .toList();
    final entry = entries.isEmpty ? null : entries.first;
    final value = entry == null
        ? 0
        : _skills.officialValue(_character, _parser.parseSkill(entry));
    final proficient = _character.proficiencies.any(
      (item) => normalizeCatalogText(item).contains('acrobacia'),
    );
    final modifiers = <Modifier>[
      Modifier(
        id: 'swordsman_acrobatics',
        sourceId: entry?.id ?? _character.id,
        sourceName: 'Acrobacia',
        sourceType: 'skill',
        targetType: 'roll',
        targetId: 'acrobatics',
        value: value,
      ),
      if (proficient)
        Modifier(
          id: 'swordsman_proficiency',
          sourceId: _character.id,
          sourceName: 'Proficiência',
          sourceType: 'proficiency',
          targetType: 'roll',
          targetId: 'acrobatics',
          value: value,
        ),
      ..._character.modifiers.where(
        (item) =>
            item.targetType == 'skillRoll' &&
            normalizeCatalogText(item.targetId) == 'acrobacia',
      ),
      if (state.threats > 0 && state.concentration < 2)
        Modifier(
          id: 'swordsman_dodge_focus',
          sourceId: _character.id,
          sourceName: 'Concentração',
          sourceType: 'class',
          targetType: 'roll',
          targetId: 'acrobatics',
          value: 1,
        ),
    ];
    final result = await DiceResultModal.show(
      context,
      characterId: _character.id,
      type: 'skill',
      name: 'Esquiva Instintiva',
      sides: 20,
      modifiers: modifiers,
      rollMode: _swordsmanAreaAttack ? 'disadvantage' : 'normal',
    );
    if (result != null) await _persistRoll(result, swordsmanAction: 'dodge');
  }

  Widget _humanityBar(String label, int value, int maximum) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          Text('$value/$maximum'),
        ],
      ),
      const SizedBox(height: 6),
      LinearProgressIndicator(value: value / maximum, minHeight: 8),
    ],
  );

  Widget _corruptionSection() {
    final corruption = _corruption.value(_character);
    final status = _corruption.status(_character);
    final zoneActive = _character.resources['demonicZoneActive'] == 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _humanityBar('Corrupção', corruption, 100),
        const SizedBox(height: 14),
        Text(status.name, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(status.description),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            Chip(
              label: Text(
                'Dano demoníaco +${_corruption.damageBonus(_character)}',
              ),
            ),
            Chip(
              label: Text(
                'Custo demoníaco +${_corruption.damageBonus(_character)} PM',
              ),
            ),
            Chip(
              label: Text(
                'Dano na zona +${_corruption.incomingZoneDamageBonus(_character)}',
              ),
            ),
            if (status.demonicOnly)
              const Chip(label: Text('Ataques apenas demoníacos')),
            if (!status.playable)
              const Chip(label: Text('Manifestação completa')),
          ],
        ),
        if (zoneActive) ...[
          const SizedBox(height: 10),
          const Text(
            'Zona ativa: vantagem em poderes demoníacos e uma rolagem adicional com vantagem a cada 5 turnos.',
          ),
        ],
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: corruption >= 100
                  ? null
                  : () => _changeCorruption(increase: true),
              icon: const Icon(Icons.add_circle_outline),
              label: const Text('Adicionar Corrupção'),
            ),
            OutlinedButton.icon(
              onPressed: corruption <= 0
                  ? null
                  : () => _changeCorruption(increase: false),
              icon: const Icon(Icons.remove_circle_outline),
              label: const Text('Reduzir'),
            ),
            if (status.canCreateZone)
              OutlinedButton.icon(
                onPressed: () => _persist(_corruption.toggleZone(_character)),
                icon: Icon(
                  zoneActive ? Icons.stop_circle_outlined : Icons.blur_circular,
                ),
                label: Text(zoneActive ? 'Encerrar zona' : 'Criar zona'),
              ),
            if (status.lastOrder)
              OutlinedButton.icon(
                onPressed: () => _persist(_corruption.advanceTurn(_character)),
                icon: const Icon(Icons.timer_outlined),
                label: const Text('Avançar turno'),
              ),
          ],
        ),
        if (_character.corruptionHistory.isNotEmpty) ...[
          const Divider(height: 28),
          ExpansionTile(
            key: const PageStorageKey('Histórico de Corrupção'),
            tilePadding: EdgeInsets.zero,
            title: const Text('Histórico de Corrupção'),
            children: [
              for (final record in _character.corruptionHistory.take(20))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(record.reason),
                  subtitle: Text(
                    'Corrupção ${record.before} → ${record.after}',
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Future<void> _changeCorruption({required bool increase}) async {
    final amount = TextEditingController(text: '1');
    final reason = TextEditingController(
      text: increase
          ? 'Influência do pacto demoníaco'
          : 'Purificação definida pelo mestre',
    );
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(increase ? 'Adicionar Corrupção' : 'Reduzir Corrupção'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: amount,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Quantidade'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reason,
              decoration: const InputDecoration(labelText: 'Motivo'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    final parsedAmount = int.tryParse(amount.text) ?? 0;
    final parsedReason = reason.text;
    amount.dispose();
    reason.dispose();
    if (confirmed != true || parsedAmount <= 0) return;
    await _persist(
      _corruption.change(
        _character,
        increase ? parsedAmount : -parsedAmount,
        parsedReason,
      ),
    );
  }

  Future<void> _changeHumanity({required bool spend}) async {
    final amount = TextEditingController(text: '1');
    final reason = TextEditingController(
      text: spend ? 'Uso de poder divino' : 'Restauração definida pelo mestre',
    );
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(spend ? 'Gastar Humanidade' : 'Restaurar Humanidade'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: amount,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Quantidade'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reason,
              decoration: const InputDecoration(labelText: 'Motivo'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    final parsedAmount = int.tryParse(amount.text) ?? 0;
    final parsedReason = reason.text;
    amount.dispose();
    reason.dispose();
    if (confirmed != true || parsedAmount <= 0) return;
    await _persist(
      spend
          ? _humanity.spend(_character, parsedAmount, parsedReason)
          : _humanity.restore(_character, parsedAmount, parsedReason),
    );
  }

  Future<void> _rollDivineResistance() async {
    final status = _humanity.status(_character, className: _class?.name ?? '');
    final difficulty = status.resistanceDifficulty;
    if (difficulty == null) return;
    final bonus = _humanity.resistanceBonus(_character);
    final result = await DiceResultModal.show(
      context,
      characterId: _character.id,
      type: 'divine_resistance',
      name: 'Resistência Divina · CD $difficulty',
      sides: 20,
      modifiers: [
        Modifier(
          id: 'humanity_resistance',
          sourceId: _character.id,
          sourceName: 'Humanidade ÷ 10',
          sourceType: 'humanity',
          targetType: 'roll',
          targetId: 'divineResistance',
          value: bonus,
        ),
      ],
    );
    if (result == null) return;
    final adjusted = _applyPendingLuck(result);
    await _persistRoll(result);
    if (mounted) {
      _message(
        adjusted.finalResult >= difficulty
            ? 'Resistência Divina bem-sucedida.'
            : 'Falha na Resistência Divina. Aplique o efeito do estado atual.',
      );
    }
  }

  Widget _attributeSection() => Column(
    children: [
      for (final attribute in AttributeId.values)
        Builder(
          builder: (context) {
            final breakdown = _attributes.calculate(
              _character,
              attribute,
              _character.modifiers,
            );
            return StatBreakdownCard(
              label: attribute.label,
              base: breakdown.base,
              total: breakdown.total,
              rawTotal: breakdown.rawTotal,
              modifiers: breakdown.modifiers,
              onRoll: () => _rollAttribute(attribute, breakdown),
            );
          },
        ),
    ],
  );

  Widget _proficiencySection() {
    if (widget.catalog.skills.isEmpty) {
      return const Text('Nenhuma perícia encontrada no catálogo oficial.');
    }
    return Column(
      children: [
        for (final entry in widget.catalog.skills)
          Builder(
            builder: (context) {
              final skill = _parser.parseSkill(entry);
              final value = _skills.officialValue(_character, skill);
              final proficient = _character.proficiencies.any(
                (item) =>
                    normalizeCatalogText(item) ==
                    normalizeCatalogText(entry.name),
              );
              final conditionalBonus = _character.modifiers
                  .where(
                    (item) =>
                        item.targetType == 'skillRoll' &&
                        item.targetId == normalizeCatalogText(entry.name),
                  )
                  .fold<int>(0, (total, item) => total + item.value.round());
              final rollValue =
                  value + (proficient ? value : 0) + conditionalBonus;
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(child: Text('+$rollValue')),
                title: Text(entry.name),
                subtitle: Text(
                  '${proficient ? 'Proficiente · valor bruto +$value · ' : ''}${conditionalBonus > 0 ? 'Bônus condicional +$conditionalBonus · ' : ''}${skill.terms.map((term) => '${AttributeId.values.firstWhere((item) => item.name == term.attributeId).label} ${(term.weight * 100).round()}%').join(' • ')}',
                ),
                trailing: IconButton(
                  tooltip: 'Rolar ${entry.name}',
                  onPressed: () => _rollSkill(entry.name, entry.id, value),
                  icon: const Icon(Icons.casino_outlined),
                ),
              );
            },
          ),
      ],
    );
  }

  int _spellManaCost(CharacterSpell spell) {
    if (spell.actionType == 'spectral_arrow') return _arrowCost;
    if (spell.actionType == 'spectral_infusion') {
      final infusion = ClassActionService.infusions
          .where((item) => item.id == spell.actionId)
          .firstOrNull;
      if (infusion != null) return _infusionManaCost(infusion);
    }
    return _corruption.isDemonicSpell(spell)
        ? _corruption.spellCost(_character, spell.manaCost)
        : spell.manaCost;
  }

  Widget _combatSection() {
    final demonicOnly = _corruption.status(_character).demonicOnly;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (demonicOnly) ...[
          const Text(
            'Com 50 ou mais de Corrupção, ataques só podem utilizar Magia Demoníaca.',
          ),
          const SizedBox(height: 10),
        ],
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: demonicOnly
                  ? null
                  : () => _rollSimple('attack', 'Ataque'),
              icon: const Icon(Icons.gps_fixed),
              label: const Text('Ataque'),
            ),
            OutlinedButton.icon(
              onPressed: demonicOnly
                  ? null
                  : () => _rollSimple('damage', 'Dano', sides: 6),
              icon: const Icon(Icons.flash_on_outlined),
              label: const Text('Dano'),
            ),
            OutlinedButton.icon(
              onPressed: () => _rollSimple('resistance', 'Resistência'),
              icon: const Icon(Icons.shield_outlined),
              label: const Text('Resistência'),
            ),
            OutlinedButton.icon(
              onPressed: () => _rollSimple('general', 'Teste geral'),
              icon: const Icon(Icons.casino_outlined),
              label: const Text('Teste geral'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _defenseSection() {
    final parsedClass = _class == null ? null : _parser.parseClass(_class!);
    final adaptive =
        _character.combatContext['enemyWithinTwoMeters'] == true &&
        parsedClass?.conditionalDefenseFormula != null;
    final formula = adaptive
        ? parsedClass?.conditionalDefenseFormula
        : parsedClass?.defenseFormula;
    final defense = _combat.defense(_character, formula);
    final armorClass = _combat.armorClass(_character, formula);
    final activeTerms =
        formula?.terms ?? const {'dexterity': .7, 'constitution': .3};
    final termValues = activeTerms.entries.map((entry) {
      final attribute = AttributeId.values
          .where((item) => item.name == entry.key)
          .firstOrNull;
      final value = attribute == null
          ? 0
          : _attributes
                .calculate(_character, attribute, _character.modifiers)
                .total;
      return (
        label: attribute?.label ?? entry.key,
        value: value,
        weight: entry.value,
        contribution: value * entry.value,
      );
    }).toList();
    final formulaBase = formula?.base ?? 0;
    final rawDefense =
        formulaBase +
        termValues.fold<double>(0, (sum, term) => sum + term.contribution);
    final statModifiers = _character.modifiers
        .where(
          (item) =>
              item.targetType == 'stat' &&
              (item.targetId == 'defense' ||
                  item.targetId == 'armorClass' ||
                  item.targetId == 'armorclass'),
        )
        .toList();
    final defenseBonus = statModifiers
        .where((item) => item.targetId == 'defense')
        .fold<num>(0, (sum, item) => sum + item.value);
    final roundedDefense = defense - defenseBonus;
    final armorClassBonus = statModifiers
        .where(
          (item) =>
              item.targetId == 'armorClass' || item.targetId == 'armorclass',
        )
        .fold<num>(0, (sum, item) => sum + item.value);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 380;
            final width = compact
                ? constraints.maxWidth
                : (constraints.maxWidth - 10) / 2;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                SizedBox(
                  width: width,
                  child: _defenseMetric('Defesa', defense),
                ),
                SizedBox(width: width, child: _defenseMetric('CA', armorClass)),
                if (_character.resources['humanity'] == 1)
                  SizedBox(
                    width: width,
                    child: _defenseMetric('CA não divina', armorClass + 6),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 10),
        if (adaptive) ...[
          const Chip(label: Text('Defesa Adaptativa ativa')),
          const SizedBox(height: 8),
        ],
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Cálculo bruto',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              for (final term in termValues)
                Text(
                  '${term.label}: ${term.value} × ${(term.weight * 100).round()}% = ${_formatDecimal(term.contribution)}',
                ),
              if (formulaBase != 0)
                Text('Base da fórmula: ${_formatSigned(formulaBase)}'),
              Text(
                'Soma bruta: ${_formatDecimal(rawDefense)} → arredondada para baixo: $roundedDefense',
              ),
              Text(
                'Defesa: $roundedDefense ${_formatSigned(defenseBonus)} = $defense',
              ),
              Text(
                'CA: 10 + $defense ${_formatSigned(armorClassBonus)} = $armorClass',
              ),
            ],
          ),
        ),
        if (statModifiers.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final modifier in statModifiers)
                Chip(
                  label: Text(
                    '${modifier.sourceName}: ${_formatSigned(modifier.value)} ${modifier.targetId == 'defense' ? 'Defesa' : 'CA'}',
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  String _formatDecimal(num value) {
    final text = value.toStringAsFixed(2);
    return text
        .replaceFirst(RegExp(r'\.00$'), '')
        .replaceFirst(RegExp(r'(\.\d)0$'), r'$1');
  }

  String _formatSigned(num value) =>
      '${value >= 0 ? '+' : '-'} ${_formatDecimal(value.abs())}';

  Widget _defenseMetric(String label, int value) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          Text('$value', style: Theme.of(context).textTheme.headlineSmall),
        ],
      ),
    );
  }

  Widget _experienceSection() {
    final classCost = _experience.classXpRequired(_character.level);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('XP de Classe'),
          subtitle: Text(
            _character.level >= 10
                ? 'Progresso para Excelência'
                : 'Necessário para o próximo nível',
          ),
          trailing: Text('${_character.classXp}/$classCost'),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('XP de Desenvolvimento'),
          subtitle: const Text('A cada 20 XP, converta em 1 PD'),
          trailing: Text('${_character.developmentXp}/20'),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Pontos de Desenvolvimento'),
          subtitle: const Text('Use em atributos ou perícias'),
          trailing: Text('${_character.developmentPoints} PD'),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: _registerDevelopmentXp,
              icon: const Icon(Icons.add_task),
              label: const Text('Registrar cena'),
            ),
            OutlinedButton.icon(
              onPressed: _character.developmentXp < 20
                  ? null
                  : () =>
                        _persist(_experience.convertDevelopmentXp(_character)),
              icon: const Icon(Icons.swap_horiz),
              label: const Text('Converter em PD'),
            ),
            OutlinedButton.icon(
              onPressed: _character.developmentPoints < 1
                  ? null
                  : _spendDevelopmentPoint,
              icon: const Icon(Icons.upgrade),
              label: const Text('Gastar PD'),
            ),
          ],
        ),
        if (_character.experienceHistory.isNotEmpty) ...[
          const Divider(height: 28),
          ExpansionTile(
            key: const PageStorageKey('Histórico de XP'),
            tilePadding: EdgeInsets.zero,
            title: const Text('Histórico de XP'),
            children: [
              for (final entry in _character.experienceHistory.take(20))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    child: Text(
                      entry.amount > 0 ? '+${entry.amount}' : '${entry.amount}',
                    ),
                  ),
                  title: Text(entry.description),
                  subtitle: Text('${entry.createdAt.toLocal()}'),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Future<void> _registerDevelopmentXp() async {
    var amount = 1;
    var description = 'Participação relevante';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Registrar XP de Desenvolvimento'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<int>(
                isExpanded: true,
                initialValue: amount,
                decoration: const InputDecoration(labelText: 'Contribuição'),
                items: const [
                  DropdownMenuItem(
                    value: 1,
                    child: Text('Participação relevante · 1 XP'),
                  ),
                  DropdownMenuItem(
                    value: 2,
                    child: Text('Boa contribuição · 2 XP'),
                  ),
                  DropdownMenuItem(
                    value: 3,
                    child: Text('Grande contribuição · 3 XP'),
                  ),
                  DropdownMenuItem(
                    value: 4,
                    child: Text('Feito excepcional · 4 XP'),
                  ),
                ],
                onChanged: (value) => setDialogState(() => amount = value ?? 1),
              ),
              const SizedBox(height: 12),
              TextFormField(
                initialValue: description,
                decoration: const InputDecoration(
                  labelText: 'Contexto da cena',
                ),
                onChanged: (value) => description = value,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Registrar'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true) {
      await _persist(
        _experience.registerDevelopmentXp(_character, amount, description),
      );
    }
  }

  Future<void> _spendDevelopmentPoint() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.auto_awesome),
              title: const Text('Aumentar atributo'),
              subtitle: const Text('Custa 1, 2 ou 5 PD conforme o valor atual'),
              onTap: () => Navigator.pop(context, 'attribute'),
            ),
            ListTile(
              leading: const Icon(Icons.psychology_outlined),
              title: const Text('Aumentar perícia'),
              subtitle: const Text('Custa 1 PD; limite de +5 por perícia'),
              onTap: () => Navigator.pop(context, 'skill'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'attribute') await _spendDevelopmentOnAttribute();
    if (choice == 'skill') await _spendDevelopmentOnSkill();
  }

  Future<void> _spendDevelopmentOnAttribute() async {
    var selected = AttributeId.values.first;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          final value = _attributes
              .calculate(_character, selected, _character.modifiers)
              .total;
          final cost = _experience.developmentAttributeCost(value);
          return AlertDialog(
            title: const Text('Aumentar atributo'),
            content: DropdownButtonFormField<AttributeId>(
              isExpanded: true,
              initialValue: selected,
              decoration: InputDecoration(labelText: 'Atributo · $cost PD'),
              items: [
                for (final item in AttributeId.values)
                  DropdownMenuItem(value: item, child: Text(item.label)),
              ],
              onChanged: (value) =>
                  setDialogState(() => selected = value ?? selected),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: _character.developmentPoints < cost || value >= 20
                    ? null
                    : () => Navigator.pop(context, true),
                child: const Text('Confirmar'),
              ),
            ],
          );
        },
      ),
    );
    if (confirmed == true) {
      final value = _attributes
          .calculate(_character, selected, _character.modifiers)
          .total;
      await _persist(
        _experience.spendDevelopmentOnAttribute(_character, selected, value),
      );
    }
  }

  Future<void> _spendDevelopmentOnSkill() async {
    if (widget.catalog.skills.isEmpty) return;
    var selected = widget.catalog.skills.first;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          final spent = _character.developmentSkillBonuses[selected.id] ?? 0;
          return AlertDialog(
            title: const Text('Aumentar perícia'),
            content: DropdownButtonFormField<CatalogEntry>(
              isExpanded: true,
              initialValue: selected,
              decoration: InputDecoration(labelText: 'Perícia · $spent/5'),
              items: [
                for (final item in widget.catalog.skills)
                  DropdownMenuItem(value: item, child: Text(item.name)),
              ],
              onChanged: (value) =>
                  setDialogState(() => selected = value ?? selected),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: spent >= 5
                    ? null
                    : () => Navigator.pop(context, true),
                child: const Text('Gastar 1 PD'),
              ),
            ],
          );
        },
      ),
    );
    if (confirmed == true) {
      await _persist(
        _experience.spendDevelopmentOnSkill(
          _character,
          selected.id,
          selected.name,
        ),
      );
    }
  }

  // Legacy helpers kept only to deserialize and inspect pre-V0.3 histories.
  // ignore: unused_element
  Future<void> _registerAreaXp() async {
    final areas = <String>{
      'Investigação',
      'Coleta',
      'Medicina',
      'Religião',
      'Furtividade',
      'Diplomacia',
      'Sobrevivência',
      ...widget.catalog.skills.map((entry) => entry.name),
    }.toList()..sort();
    var selectedArea = areas.first;
    var amount = 1;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Registrar XP de área'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: selectedArea,
                decoration: const InputDecoration(labelText: 'Área'),
                items: [
                  for (final area in areas)
                    DropdownMenuItem(value: area, child: Text(area)),
                ],
                onChanged: (value) =>
                    setDialogState(() => selectedArea = value ?? selectedArea),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                isExpanded: true,
                initialValue: amount,
                decoration: const InputDecoration(labelText: 'Impacto na cena'),
                items: const [
                  DropdownMenuItem(
                    value: 1,
                    child: Text('Participação leve · 1 XP'),
                  ),
                  DropdownMenuItem(
                    value: 2,
                    child: Text('Boa participação · 2 XP'),
                  ),
                  DropdownMenuItem(
                    value: 3,
                    child: Text('Destaque claro · 3 XP'),
                  ),
                  DropdownMenuItem(
                    value: 4,
                    child: Text('Performance excepcional · 4 XP'),
                  ),
                ],
                onChanged: (value) => setDialogState(() => amount = value ?? 1),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Registrar'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true) {
      await _persist(
        _experience.registerAreaXp(_character, selectedArea, amount),
      );
    }
  }

  // ignore: unused_element
  Future<void> _registerCombatXp() async {
    var base = 1;
    var participation = 1;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Registrar XP de combate'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<int>(
                isExpanded: true,
                initialValue: base,
                decoration: const InputDecoration(labelText: 'Dificuldade'),
                items: const [
                  DropdownMenuItem(value: 0, child: Text('Não participou · 0')),
                  DropdownMenuItem(value: 1, child: Text('Fácil · 1')),
                  DropdownMenuItem(value: 2, child: Text('Moderado · 2')),
                  DropdownMenuItem(value: 3, child: Text('Difícil · 3')),
                  DropdownMenuItem(value: 4, child: Text('Mortal · 4')),
                ],
                onChanged: (value) => setDialogState(() => base = value ?? 0),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                isExpanded: true,
                initialValue: participation,
                decoration: const InputDecoration(labelText: 'Participação'),
                items: const [
                  DropdownMenuItem(value: 0, child: Text('Sem adicional · 0')),
                  DropdownMenuItem(value: 1, child: Text('Pouca · 1')),
                  DropdownMenuItem(value: 2, child: Text('Moderada · 2')),
                  DropdownMenuItem(value: 3, child: Text('Bastante · 3')),
                  DropdownMenuItem(value: 4, child: Text('Carregou · 4')),
                ],
                onChanged: (value) =>
                    setDialogState(() => participation = value ?? 0),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text('Registrar ${base + participation} XP'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true) {
      await _persist(
        _experience.registerCombatXp(_character, base, participation),
      );
    }
  }

  Widget _stringList(List<String> values, String empty) => values.isEmpty
      ? Text(empty)
      : Column(
          children: [
            for (final value in values)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.bolt_outlined),
                title: Text(value),
              ),
          ],
        );

  Widget _itemList(List<InventoryItem> items) => items.isEmpty
      ? const Text('Nenhum item cadastrado.')
      : Column(
          children: [
            for (final item in items)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: RpgImage(
                    url: item.imageUrl,
                    width: 48,
                    height: 48,
                    icon: Icons.inventory_2_outlined,
                  ),
                ),
                title: Text('${item.name} ×${item.quantity}'),
                subtitle: Text(
                  [
                    item.type,
                    item.bonus,
                  ].where((value) => value.isNotEmpty).join('\n'),
                ),
              ),
          ],
        );

  Widget _levelHistory() => _character.levelHistory.isEmpty
      ? const Text('Nenhuma evolução registrada.')
      : Column(
          children: [
            for (final entry in _character.levelHistory)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(child: Text('${entry.level}')),
                title: Text('Nível ${entry.level} • +${entry.hpAdded} vida'),
                subtitle: Text(
                  '${entry.rollResult != null
                      ? '${entry.die}: ${entry.rollResult}'
                      : entry.hpMethod.startsWith('initial_')
                      ? 'HP inicial · método ${entry.hpMethod.replaceFirst('initial_', '')}'
                      : 'Valor fixo'}\nXP consumido: ${entry.xpSpent} • habilidade: ${entry.skillPoints} • classe: ${entry.classPoints}\n${entry.createdAt.toLocal()}',
                ),
              ),
          ],
        );

  // ignore: unused_element
  Future<void> _convertAreaXp(List<MapEntry<String, int>> eligible) async {
    var selectedArea = eligible.first.key;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Converter XP de área'),
          content: DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: selectedArea,
            decoration: const InputDecoration(labelText: 'Área'),
            items: [
              for (final entry in eligible)
                DropdownMenuItem(
                  value: entry.key,
                  child: Text('${entry.key} · ${entry.value} XP'),
                ),
            ],
            onChanged: (value) =>
                setDialogState(() => selectedArea = value ?? selectedArea),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Continuar'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    final skillEntry = widget.catalog.skills
        .where(
          (entry) =>
              normalizeCatalogText(entry.name) ==
              normalizeCatalogText(selectedArea),
        )
        .firstOrNull;
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Converter 20 XP de $selectedArea'),
        content: const Text(
          'A conversão em atributo exige aprovação do mestre.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          if (skillEntry != null)
            OutlinedButton(
              onPressed: () => Navigator.pop(context, 'skill'),
              child: Text('+1 ${skillEntry.name}'),
            ),
          for (final attribute in AttributeId.values)
            OutlinedButton(
              onPressed: () => Navigator.pop(context, attribute.name),
              child: Text('+1 ${attribute.label}'),
            ),
        ],
      ),
    );
    if (result == null) return;
    if (result == 'skill' && skillEntry != null) {
      await _persist(
        _experience.convertAreaToSkill(_character, selectedArea, skillEntry.id),
      );
      return;
    }
    final attribute = AttributeId.values
        .where((item) => item.name == result)
        .firstOrNull;
    if (attribute != null) {
      await _persist(
        _experience.convertAreaToAttribute(_character, selectedArea, attribute),
      );
    }
  }

  // ignore: unused_element
  Future<void> _convertCombatXp(List<AttributeId> targets) async {
    var selected = targets.first;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Converter 25 XP de combate'),
          content: DropdownButtonFormField<AttributeId>(
            isExpanded: true,
            initialValue: selected,
            decoration: const InputDecoration(labelText: 'Atributo permitido'),
            items: [
              for (final attribute in targets)
                DropdownMenuItem(
                  value: attribute,
                  child: Text(attribute.label),
                ),
            ],
            onChanged: (value) =>
                setDialogState(() => selected = value ?? selected),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Confirmar com o mestre'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true) {
      await _persist(
        _experience.convertCombatToAttribute(_character, selected),
      );
    }
  }

  Future<void> _rollSkill(String name, String id, int value) async {
    final proficient = _character.proficiencies.any(
      (item) => normalizeCatalogText(item) == normalizeCatalogText(name),
    );
    final modifiers = [
      Modifier(
        id: 'skill_$id',
        sourceId: id,
        sourceName: name,
        sourceType: 'skill',
        targetType: 'roll',
        targetId: id,
        value: value,
      ),
      if (proficient)
        Modifier(
          id: 'proficiency_$id',
          sourceId: _character.id,
          sourceName: 'Proficiência · valor bruto',
          sourceType: 'proficiency',
          targetType: 'roll',
          targetId: id,
          value: value,
        ),
      ..._character.modifiers.where(
        (item) =>
            item.targetType == 'skillRoll' &&
            item.targetId == normalizeCatalogText(name),
      ),
    ];
    final result = await DiceResultModal.show(
      context,
      characterId: _character.id,
      type: 'skill',
      name: name,
      sides: 20,
      modifiers: modifiers,
    );
    if (result != null) {
      await _persistRoll(result);
    }
  }

  Future<void> _rollAttribute(
    AttributeId attribute,
    StatBreakdown breakdown,
  ) async {
    final modifiers = [
      Modifier(
        id: 'attribute_${attribute.name}',
        sourceId: _character.id,
        sourceName: '${attribute.label} final',
        sourceType: 'attribute',
        targetType: 'roll',
        targetId: attribute.name,
        value: breakdown.total,
      ),
      ..._character.modifiers.where(
        (item) =>
            item.targetType == 'attributeRoll' &&
            item.targetId == attribute.name,
      ),
    ];
    final result = await DiceResultModal.show(
      context,
      characterId: _character.id,
      type: 'attribute',
      name: attribute.label,
      sides: 20,
      modifiers: modifiers,
    );
    if (result != null) {
      await _persistRoll(result);
    }
  }

  Future<void> _rollSimple(String type, String name, {int sides = 20}) async {
    final result = await DiceResultModal.show(
      context,
      characterId: _character.id,
      type: type,
      name: name,
      sides: sides,
    );
    if (result != null) {
      await _persistRoll(result);
    }
  }

  Future<void> _levelUp() async {
    final updated = await Navigator.of(context).push<Character>(
      MaterialPageRoute(
        builder: (_) => LevelUpScreen(
          character: _character,
          characterClass: _parser.parseClass(_class!),
          catalog: widget.catalog,
        ),
      ),
    );
    if (updated != null) await _persist(updated);
  }

  Future<void> _openInventory() async {
    final updated = await Navigator.of(context).push<Character>(
      MaterialPageRoute(
        builder: (_) => InventoryManagementScreen(
          character: _character,
          catalog: widget.catalog,
        ),
      ),
    );
    if (updated != null) await _persist(updated);
  }

  void _message(String value) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(value)));

  void _showExport() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: .8,
      builder: (context, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Text(
            'Prévia de exportação',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 12),
          SelectableText(_export.jsonPreview(_character)),
        ],
      ),
    ),
  );
}
