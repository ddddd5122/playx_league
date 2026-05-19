enum MatchSide {
  left,
  right,
}

class MatchOcrPlayerStats {
  const MatchOcrPlayerStats({
    this.money,
    this.kills,
    this.deaths,
    this.assists,
    this.score,
    this.ping,
  });

  final int? money;
  final int? kills;
  final int? deaths;
  final int? assists;
  final int? score;
  final int? ping;

  Map<String, dynamic> toJson() => {
        'money': money,
        'kills': kills,
        'deaths': deaths,
        'assists': assists,
        'score': score,
        'ping': ping,
      };
}

class MatchOcrPlayer {
  const MatchOcrPlayer({
    required this.side,
    required this.position,
    required this.nickname,
    required this.stats,
    this.clanTag,
    this.rawText,
    this.confidence = 0,
  });

  final MatchSide side;
  final int position;
  final String nickname;
  final String? clanTag;
  final MatchOcrPlayerStats stats;
  final String? rawText;
  final double confidence;

  Map<String, dynamic> toJson() => {
        'side': side.name,
        'position': position,
        'nickname': nickname,
        'clanTag': clanTag,
        'stats': stats.toJson(),
        'rawText': rawText,
        'confidence': confidence,
      };
}

class MatchOcrTeam {
  const MatchOcrTeam({
    required this.side,
    required this.label,
    required this.score,
    required this.players,
  });

  final MatchSide side;
  final String label;
  final int? score;
  final List<MatchOcrPlayer> players;

  Map<String, dynamic> toJson() => {
        'side': side.name,
        'label': label,
        'score': score,
        'players': players.map((player) => player.toJson()).toList(),
      };
}

class MatchOcrResult {
  const MatchOcrResult({
    required this.leftTeam,
    required this.rightTeam,
    required this.matchLabel,
    required this.mapName,
    required this.region,
    required this.winnerLabel,
    required this.rawText,
    required this.debugLines,
    required this.debugData,
    required this.confidence,
  });

  final MatchOcrTeam leftTeam;
  final MatchOcrTeam rightTeam;
  final String? matchLabel;
  final String? mapName;
  final String? region;
  final String? winnerLabel;
  final String rawText;
  final List<String> debugLines;
  final Map<String, dynamic> debugData;
  final double confidence;

  Map<String, dynamic> toJson() => {
        'matchLabel': matchLabel,
        'mapName': mapName,
        'region': region,
        'winnerLabel': winnerLabel,
        'confidence': confidence,
        'leftTeam': leftTeam.toJson(),
        'rightTeam': rightTeam.toJson(),
        'rawText': rawText,
        'debugLines': debugLines,
        'debugData': debugData,
      };
}
