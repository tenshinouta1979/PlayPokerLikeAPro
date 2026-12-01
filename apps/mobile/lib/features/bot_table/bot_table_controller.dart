import 'package:flutter/foundation.dart';
import 'package:poker_engine/poker_engine.dart';

Future<BotTableMove> _botMove(BotTableTurn turn) => kIsWeb
    ? Future(() => decideBotTableTurn(turn, iterations: 48))
    : compute(decideBotTableTurn, turn, debugLabel: 'bot-decision');

Future<HeroAnalysis> _heroAnalysis(BotTableTurn turn) => kIsWeb
    ? Future(() => analyzeBotTableHero(turn, iterations: 120))
    : compute(analyzeBotTableHero, turn, debugLabel: 'hero-equity');

final class BotTableController extends ChangeNotifier {
  BotTableController({
    int? seed,
    this.move = _botMove,
    this.analyze = _heroAnalysis,
    this.botDelay = Duration.zero,
  }) : session = BotTableSession(seed: seed) {
    advance();
  }

  final BotTableSession session;
  final Future<BotTableMove> Function(BotTableTurn) move;
  final Future<HeroAnalysis> Function(BotTableTurn) analyze;
  final Duration botDelay;
  BotTableTurn? _heroTurn;
  HeroAnalysis? heroAnalysis;
  bool _disposed = false;
  bool _advancing = false;
  bool failed = false;

  BotTableView get view => session.view;
  bool get ready => view.heroTurn && heroAnalysis != null;

  Future<void> advance() async {
    if (_advancing || _disposed) return;
    _advancing = true;
    final retrying = failed;
    failed = false;
    if (retrying) notifyListeners();
    try {
      while (!_disposed && !view.complete) {
        final turn = session.turn();
        if (view.heroTurn) {
          final result = await analyze(turn);
          if (_disposed) return;
          _heroTurn = turn;
          heroAnalysis = result;
          notifyListeners();
          return;
        }
        final decision = await move(turn);
        if (botDelay != Duration.zero) await Future<void>.delayed(botDelay);
        if (_disposed) return;
        session.applyBotMove(decision);
        notifyListeners();
      }
    } catch (_) {
      if (_disposed) return;
      failed = true;
      notifyListeners();
    } finally {
      _advancing = false;
    }
  }

  void act(PlayerAction action) {
    if (!ready) return;
    session.actHero(_heroTurn!, action, heroAnalysis!);
    _heroTurn = null;
    heroAnalysis = null;
    notifyListeners();
    advance();
  }

  void next({bool rebuy = false, bool reset = false}) {
    if (reset) {
      session.resetStacks();
    } else if (rebuy) {
      session.rebuyBusted();
    }
    session.deal();
    notifyListeners();
    advance();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
