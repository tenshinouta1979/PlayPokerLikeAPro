import 'package:poker_engine/poker_engine.dart';

enum AccountKind { offline, anonymous, linked }

final class TrainingAccount {
  const TrainingAccount(this.kind, {this.email});
  final AccountKind kind;
  final String? email;
}

abstract interface class AccountService {
  Future<TrainingAccount> account();
  Future<void> requestEmailCode(String email);
  Future<TrainingAccount> verifyEmailCode(String email, String code);
}

typedef DailySpec = ({EquityStage stage, int seed});
typedef DailyStats = ({double correctRate, double? averageCorrectMs});
typedef DailyAttempt = ({double guess, bool correct, int elapsedMs});
typedef LeaderboardEntry = ({int rank, int points, int dailySolved});

abstract interface class LeaderboardService {
  Future<List<LeaderboardEntry>> leaderboard();
}

abstract interface class DailyCloud {
  Future<DailySpec?> puzzle(String day);
  Future<DailyStats?> stats(String day);
  Future<DailyAttempt?> attempt(String day);
  Future<DailyAttempt> submitAttempt(String day, DailyAttempt attempt);
}

abstract interface class ProgressCloud {
  Future<Map<String, int>> stages();
  Future<void> saveStages(Map<String, int> scores);
}
