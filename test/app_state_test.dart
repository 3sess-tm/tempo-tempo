import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tempo_tempo/app_services.dart';
import 'package:tempo_tempo/app_state.dart';
import 'package:tempo_tempo/game_data.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('25 denarii convert to one aureus', () {
    final coins = CoinBreakdown.fromAsses(28 * 16);

    expect(coins.aurei, 1);
    expect(coins.denarii, 3);
    expect(coins.sestertii, 0);
    expect(coins.asses, 0);
  });

  test('selected design updates the app palette with vivid colors', () async {
    final state = AppState(
      leaderboard: LeaderboardClient(),
      city: CityClient(),
    );
    addTearDown(state.dispose);
    state.catalog = await GameCatalog.load();

    final basePalette = state.catalog!.skins.first.palette;
    final vividPalette = state.activePalette;
    expect(vividPalette['present'], isNot(basePalette['present']));
    expect(vividPalette['paper'], isNot(basePalette['paper']));

    state.activeSkinId = 'mitternacht';
    expect(state.activePalette['paper'], isNot(vividPalette['paper']));
  });

  test('a newly created leaderboard account starts with zero earned asses', () async {
    SharedPreferences.setMockInitialValues({
      'drehscheibe-asse': '40',
      'drehscheibe-verdient': '100',
    });
    final submitted = <Map<String, Object?>>[];
    final leaderboard = LeaderboardClient(
      client: MockClient((request) async {
        if (request.method == 'POST') {
          submitted.add(jsonDecode(request.body) as Map<String, Object?>);
          return http.Response('{"ok":true}', 200);
        }
        return http.Response(
          request.url.queryParameters.containsKey('name')
              ? '{"account":null}'
              : '{"rows":[]}',
          200,
        );
      }),
    );
    final city = CityClient(
      client: MockClient((_) async {
        return http.Response(
          jsonEncode({
            'progress': 0,
            'currency': 0,
            'balance': 0,
            'earned': 0,
            'sites': {},
            'cities': {
              'rome': {'progress': 0, 'sites': {}, 'complete': false},
            },
            'unlockedCities': ['rome'],
          }),
          200,
        );
      }),
    );
    final state = AppState(leaderboard: leaderboard, city: city);
    addTearDown(state.dispose);

    await state.initialize();
    await state.submitNameAndBoard('Livia Neu', 'class-b');

    expect(state.earned, 0);
    expect(state.purse, 0);
    expect(submitted, isNotEmpty);
    expect(submitted.first['score'], 0);
    expect(submitted.first['balance'], 0);
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getString('drehscheibe-verdient'), '0');
    expect(preferences.getString('drehscheibe-asse'), '0');
  });

  test(
    'typed answers earn more and automatically advance to the next form',
    () async {
      SharedPreferences.setMockInitialValues({});
      final state = AppState(
        leaderboard: LeaderboardClient(),
        city: CityClient(),
      );
      addTearDown(state.dispose);
      await state.initialize();

      final round = state.practiceRound;
      state.setInput(state.practiceForm!.form);
      state.submitPractice();

      expect(state.practiceDone, isTrue);
      expect(state.purse, 8);

      await Future<void>.delayed(const Duration(milliseconds: 2000));

      expect(state.practiceRound, greaterThan(round));
      expect(state.practiceDone, isFalse);
      expect(state.practiceMessage, isEmpty);
      expect(state.purse, 8);
    },
  );

  test(
    'wheel dragging avoids notifying the whole app on each update',
    () async {
      final state = AppState(
        leaderboard: LeaderboardClient(),
        city: CityClient(),
      );
      addTearDown(state.dispose);
      state.catalog = await GameCatalog.load();

      var appNotifications = 0;
      var wheelNotifications = 0;
      state.addListener(() => appNotifications++);
      state.wheelChanges.addListener(() => wheelNotifications++);

      state.rotateRing('A', 1);
      expect(wheelNotifications, 1);
      expect(appNotifications, 0);

      state.finishRotation('A');
      expect(appNotifications, 1);
    },
  );
}
