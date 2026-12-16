import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rpg_sheet_app/core/theme/app_theme.dart';
import 'package:rpg_sheet_app/models/catalog_models.dart';
import 'package:rpg_sheet_app/models/character.dart';
import 'package:rpg_sheet_app/repositories/character_repository.dart';
import 'package:rpg_sheet_app/screens/character_detail_screen.dart';
import 'package:rpg_sheet_app/screens/character_form_screen.dart';
import 'package:rpg_sheet_app/services/backend_api_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final width in [320.0, 390.0]) {
    testWidgets('Criação e seis abas em ${width.toInt()} px', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 710);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = CharacterRepository(
        backendApiService: BackendApiService(baseUrl: ''),
      );
      String rules(Map<String, dynamic> data) =>
          '<!-- RPG_RULES_JSON_START -->\n${jsonEncode(data)}\n<!-- RPG_RULES_JSON_END -->';
      final catalog = OfficialCatalog(
        entries: [
          CatalogEntry(
            id: 'race',
            name: 'Thri-kreen',
            category: 'Racas',
            description: rules({'type': 'race'}),
          ),
          CatalogEntry(
            id: 'archer',
            name: 'Arqueiro Espectral',
            category: 'Classes',
            description: rules({
              'type': 'class',
              'id': 'spectral_archer',
              'defense': {
                'terms': {
                  'dexterity': .2,
                  'intelligence': .4,
                  'constitution': .4,
                },
              },
              'mana': {
                'base': 15,
                'terms': {'dexterity': 2, 'intelligence': 1},
              },
              'resources': [
                {
                  'id': 'foco',
                  'name': 'Foco',
                  'maximum': {'base': 6},
                },
                {
                  'id': 'cadencia',
                  'name': 'Cadência',
                  'maximum': {'base': 3},
                  'initial': 0,
                },
              ],
            }),
          ),
        ],
      );
      Widget app(Widget child) => MaterialApp(
        theme: width == 320 ? AppTheme.dark : AppTheme.light,
        home: MediaQuery(
          data: MediaQueryData(
            size: Size(width, 710),
            textScaler: TextScaler.linear(width == 320 ? 1.2 : 1),
          ),
          child: child,
        ),
      );
      await tester.pumpWidget(
        app(CharacterFormScreen(repository: repository, catalog: catalog)),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(
        app(
          CharacterDetailScreen(
            repository: repository,
            catalog: catalog,
            character: Character(
              id: 'char_layout',
              name: 'Guardião das Estrelas do Norte',
              playerName: 'Teste',
              raceId: 'race',
              classId: 'archer',
              level: 3,
              currentHp: 22,
              maxHp: 33,
            ),
          ),
        ),
      );
      for (var index = 0; index < 6; index++) {
        await tester.tap(find.byType(NavigationDestination).at(index));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'aba $index');
        final scroll = tester.state<ScrollableState>(
          find.byType(Scrollable).first,
        );
        while (scroll.position.extentAfter > 0) {
          scroll.position.jumpTo(
            (scroll.position.pixels + 420).clamp(
              0,
              scroll.position.maxScrollExtent,
            ),
          );
          await tester.pumpAndSettle();
          expect(
            tester.takeException(),
            isNull,
            reason: 'rolagem da aba $index',
          );
        }
      }
    });
  }
}
