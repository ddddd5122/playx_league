import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:playx/services/match_ocr/match_ocr_models.dart';
import 'package:playx/services/match_ocr/match_ocr_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _backgroundColor = Color(0xFF0A0A12);
const _accentColor = Color(0xFFE94560);
const _accentDark = Color(0xFFA61E33);

class RegionOption {
  const RegionOption({
    required this.id,
    required this.name,
    required this.flag,
    required this.ping,
    required this.city,
  });

  final String id;
  final String name;
  final String flag;
  final int ping;
  final String city;
}

class MapOption {
  const MapOption({
    required this.id,
    required this.name,
    required this.bg,
    required this.accent,
  });

  final String id;
  final String name;
  final Color bg;
  final Color accent;
}

class MatchPlayer {
  const MatchPlayer({
    required this.id,
    required this.name,
    required this.avatar,
    required this.isCaptain,
    required this.isMe,
    required this.accepted,
  });

  final String id;
  final String name;
  final String avatar;
  final bool isCaptain;
  final bool isMe;
  final bool? accepted;
}

class MatchBan {
  const MatchBan({
    required this.mapId,
    required this.team,
    required this.auto,
  });

  final String mapId;
  final String team;
  final bool auto;
}

class FriendUser {
  const FriendUser({
    required this.id,
    required this.username,
    required this.elo,
    required this.avatar,
  });

  final String id;
  final String username;
  final int elo;
  final String avatar;
}

class FriendRequestVm {
  const FriendRequestVm({
    required this.requestId,
    required this.senderId,
    required this.senderUsername,
    required this.senderElo,
    required this.senderAvatar,
  });

  final String requestId;
  final String senderId;
  final String senderUsername;
  final int senderElo;
  final String senderAvatar;
}

class PartyInviteVm {
  const PartyInviteVm({
    required this.inviteId,
    required this.partyId,
    required this.inviterId,
    required this.inviterUsername,
    required this.inviterAvatar,
    required this.mode,
    required this.region,
  });

  final String inviteId;
  final String partyId;
  final String inviterId;
  final String inviterUsername;
  final String inviterAvatar;
  final String mode;
  final String region;
}

class PartyMemberVm {
  const PartyMemberVm({
    required this.userId,
    required this.username,
    required this.elo,
    required this.avatar,
    required this.ready,
    required this.isLeader,
    required this.isMe,
  });

  final String userId;
  final String username;
  final int elo;
  final String avatar;
  final bool ready;
  final bool isLeader;
  final bool isMe;
}


const _regions = <RegionOption>[
  RegionOption(id: 'br', name: 'Бразилия', flag: '🇧🇷', ping: 210, city: 'São Paulo'),
  RegionOption(id: 'use', name: 'Восток США', flag: '🇺🇸', ping: 180, city: 'New York'),
  RegionOption(id: 'usw', name: 'Запад США', flag: '🇺🇸', ping: 220, city: 'Los Angeles'),
  RegionOption(id: 'kz', name: 'Казахстан', flag: '🇰🇿', ping: 28, city: 'Almaty'),
  RegionOption(id: 'nl', name: 'Нидерланды', flag: '🇳🇱', ping: 72, city: 'Amsterdam'),
  RegionOption(id: 'pl', name: 'Польша', flag: '🇵🇱', ping: 68, city: 'Warsaw'),
  RegionOption(id: 'ru', name: 'Россия', flag: '🇷🇺', ping: 35, city: 'Moscow'),
  RegionOption(id: 'fr', name: 'Франция', flag: '🇫🇷', ping: 85, city: 'Paris'),
];

const _maps = <MapOption>[
  MapOption(id: 'breeze', name: 'Breeze', bg: Color(0xFF1A2A1A), accent: Color(0xFF4CAF50)),
  MapOption(id: 'dune', name: 'Dune', bg: Color(0xFF2A1F0A), accent: Color(0xFFFF9800)),
  MapOption(id: 'hanami', name: 'Hanami', bg: Color(0xFF2A0A1A), accent: Color(0xFFE91E8C)),
  MapOption(id: 'province', name: 'Province', bg: Color(0xFF0A1A2A), accent: Color(0xFF2196F3)),
  MapOption(id: 'rust', name: 'Rust', bg: Color(0xFF2A1410), accent: Color(0xFFFF5722)),
  MapOption(id: 'sandstone', name: 'Sandstone', bg: Color(0xFF1F1A0A), accent: Color(0xFFFFC107)),
  MapOption(id: 'zone7', name: 'Zone 7', bg: Color(0xFF0A0A2A), accent: Color(0xFF9C27B0)),
];

const _banOrder = ['ct', 't', 'ct', 't', 'ct', 't'];

enum MatchMode { v1, v2, v3, v5 }

String _modeLabel(MatchMode mode) {
  switch (mode) {
    case MatchMode.v1:
      return '1v1';
    case MatchMode.v2:
      return '2v2';
    case MatchMode.v3:
      return '3v3';
    case MatchMode.v5:
      return '5v5';
  }
}

int _teamSizeFor(MatchMode mode) {
  switch (mode) {
    case MatchMode.v1:
      return 1;
    case MatchMode.v2:
      return 2;
    case MatchMode.v3:
      return 3;
    case MatchMode.v5:
      return 5;
  }
}

int _matchSizeFor(MatchMode mode) => _teamSizeFor(mode) * 2;

const bool _swapSidesAfterHalf = true;

String _sanitizeOcrName(String value) {
  var name = value
      .replaceAll('|', 'I')
      .replaceAll('—', '-')
      .replaceAll(RegExp(r'[•·]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  name = name.replaceAll(RegExp(r'[^A-Za-zА-Яа-я0-9_ ]+'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  name = name.replaceAll(RegExp(r'^[^A-Za-zА-Яа-я0-9]+'), '').trim();
  name = name.replaceAll(RegExp(r'[^A-Za-zА-Яа-я0-9]+$'), '').trim();
  return name;
}

String _stripClanTags(String value) {
  return value.replaceAll(RegExp(r'\[[^\]]*\]'), ' ');
}

String _normalizeNameForRosterMerge(String value) {
  var name = _stripClanTags(value).toLowerCase();
  const replacements = {
    '0': 'o',
    '1': 'l',
    '3': 'e',
    '4': 'a',
    '5': 's',
    '7': 't',
    '8': 'b',
    '9': 'g',
    'ё': 'e',
    'й': 'i',
    'ц': 'c',
    'у': 'y',
    'к': 'k',
    'е': 'e',
    'н': 'h',
    'х': 'x',
    'в': 'b',
    'а': 'a',
    'р': 'p',
    'о': 'o',
    'с': 'c',
    'м': 'm',
    'т': 't',
    'я': 'r',
    'ч': '4',
    'щ': 'w',
  };
  final buffer = StringBuffer();
  for (var i = 0; i < name.length; i++) {
    final ch = name[i];
    buffer.write(replacements[ch] ?? ch);
  }
  name = buffer.toString();
  name = name.replaceAll(RegExp(r'[^a-z0-9 ]'), ' ');
  name = name.replaceAll(RegExp(r'\s+'), ' ').trim();
  final compact = name.replaceAll(' ', '');
  return compact;
}

String _normalizeNameForMatch(String value) {
  return _normalizeNameForRosterMerge(value);
}

int _levenshteinDistance(String a, String b) {
  if (a == b) return 0;
  if (a.isEmpty) return b.length;
  if (b.isEmpty) return a.length;
  final v0 = List<int>.generate(b.length + 1, (i) => i);
  final v1 = List<int>.filled(b.length + 1, 0);
  for (var i = 0; i < a.length; i++) {
    v1[0] = i + 1;
    for (var j = 0; j < b.length; j++) {
      final cost = a[i] == b[j] ? 0 : 1;
      v1[j + 1] = [
        v1[j] + 1,
        v0[j + 1] + 1,
        v0[j] + cost,
      ].reduce((v, e) => v < e ? v : e);
    }
    for (var j = 0; j < v0.length; j++) {
      v0[j] = v1[j];
    }
  }
  return v0[b.length];
}

double _nameSimilarity(String a, String b) {
  if (a.isEmpty || b.isEmpty) return 0.0;
  if (a == b) return 1.0;
  if (a.contains(b) || b.contains(a)) return 0.92;
  final distance = _levenshteinDistance(a, b);
  final maxLen = a.length > b.length ? a.length : b.length;
  return 1.0 - (distance / maxLen);
}

Color _pingColor(int ping) {
  if (ping <= 50) return const Color(0xFF4CAF50);
  if (ping <= 100) return const Color(0xFFFFD700);
  if (ping <= 150) return const Color(0xFFFF9800);
  return const Color(0xFFE94560);
}

String _pingLabel(int ping) {
  if (ping <= 50) return 'Отлично';
  if (ping <= 100) return 'Хорошо';
  if (ping <= 150) return 'Средне';
  return 'Высокий';
}

enum MatchPhase { lobby, searching, accept, acceptFailed, veto, lobbyLink }

const Set<String> _activeMatchStatuses = {'accept', 'veto', 'lobby'};

class MatchFlowPage extends StatefulWidget {
  const MatchFlowPage({super.key, this.initialUsername, this.initialElo});

  final String? initialUsername;
  final int? initialElo;

  @override
  State<MatchFlowPage> createState() => _MatchFlowPageState();
}

class _MatchFlowPageState extends State<MatchFlowPage>
    with WidgetsBindingObserver {
  final _supabase = Supabase.instance.client;
  final _lobbyLinkController = TextEditingController();
  final _resultImagePicker = ImagePicker();

  MatchPhase _phase = MatchPhase.lobby;
  RegionOption _region = _regions.firstWhere((r) => r.id == 'kz');
  MatchMode _mode = MatchMode.v2;

  String? _queueId;
  String? _matchId;
  String? _myTeam;
  bool _isCaptain = false;

  String? _lastParsedJson;
  String? _lastImportedImagePath;

  List<MatchPlayer> _ctPlayers = [];
  List<MatchPlayer> _tPlayers = [];

  int _acceptTimer = 20;
  Timer? _acceptTimerHandle;
  DateTime? _acceptDeadlineAt;
  MatchPlayer? _acceptFailedPlayer;

  int _vetoTimer = 25;
  Timer? _vetoTimerHandle;
  List<String> _remainingMaps = _maps.map((m) => m.id).toList();
  List<MatchBan> _bans = [];
  String? _animBan;
  MapOption? _pickedMap;
  int _lastBanCount = 0;

  bool _lobbyLinkSubmitted = false;
  String? _opponentLobbyLink;

  bool _uploadingResult = false;
  String? _resultImportError;
  String? _lastResultLabel;
  String? _lastScoreLabel;
  bool? _lastResultWin;
  int? _lastEloDelta;
  int? _resultCtScore;
  int? _resultTScore;
  String? _resultJson;
  Map<String, dynamic>? _lastOcrDebug;

  RealtimeChannel? _queueChannel;
  RealtimeChannel? _matchChannel;
  RealtimeChannel? _playersChannel;
  RealtimeChannel? _eventsChannel;
  StreamSubscription<AuthState>? _authStateSub;
  Timer? _matchmakerTimer;
  Timer? _queueCountTimer;
  Timer? _autoExitTimer;
  String? _autoExitScheduledMatchId;
  int _queueCount = 0;
  String? _searchDiagMessage;
  String? _searchError;
  bool _lobbyPhaseReady = false;
  final Set<String> _manuallyExitedMatchIds = <String>{};

  String _myUsername = 'Игрок';
  int _myElo = 999;

  final TextEditingController _addFriendController = TextEditingController();
  List<FriendUser> _friends = [];
  List<FriendRequestVm> _incomingFriendRequests = [];
  List<PartyInviteVm> _incomingPartyInvites = [];
  List<PartyMemberVm> _partyMembers = [];
  String? _partyId;
  String? _partyLeaderId;
  String _partyMode = '2v2';
  String _partyRegion = 'kz';
  bool _socialLoading = false;
  RealtimeChannel? _socialChannel;
  String _partyStatus = 'open';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final presetName = widget.initialUsername?.trim();
    if (presetName != null && presetName.isNotEmpty) {
      _myUsername = presetName;
    }
    if (widget.initialElo != null) {
      _myElo = widget.initialElo!;
    }
    _loadCurrentUserLobbyInfo();
    _refreshSocialState();
    _bindSocialRealtime();
    _resumeActiveMatchIfAny();
    _authStateSub = _supabase.auth.onAuthStateChange.listen((_) {
      _loadCurrentUserLobbyInfo();
      _refreshSocialState();
      _resumeActiveMatchIfAny();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.detached) {
      unawaited(_handleAppDetached());
    }
  }

  Future<void> _handleAppDetached() async {
    if (!_hasParty || _phase != MatchPhase.searching) return;
    try {
      await _supabase.rpc('party_leave');
    } catch (_) {
      // Best-effort on hard app close.
    }
  }

  bool get _isPartyLeader {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return false;
    if (_partyId == null) return true;
    return userId == _partyLeaderId;
  }

  bool get _hasParty => _partyMembers.isNotEmpty;

  bool get _allNonLeadersReady {
    if (!_hasParty) return true;
    final nonLeaders = _partyMembers.where((m) => !m.isLeader).toList();
    if (nonLeaders.isEmpty) return true;
    return nonLeaders.every((m) => m.ready);
  }

  void _bindSocialRealtime() {
    _socialChannel?.unsubscribe();
    _socialChannel = _supabase
        .channel('social_${DateTime.now().millisecondsSinceEpoch}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'friend_requests',
          callback: (_) => _refreshSocialState(silent: true),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'friendships',
          callback: (_) => _refreshSocialState(silent: true),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'party_members',
          callback: (_) => _refreshSocialState(silent: true),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'party_invites',
          callback: (_) => _refreshSocialState(silent: true),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'parties',
          callback: (_) => _refreshSocialState(silent: true),
        )
        .subscribe();
  }

  Future<void> _refreshSocialState({bool silent = false}) async {
    final user = _supabase.auth.currentUser;
    if (user == null) return;
    if (!silent && mounted) {
      setState(() => _socialLoading = true);
    }

    try {
      final friendsRes = await _supabase.rpc('list_my_friends');
      final friendReqRes = await _supabase.rpc('list_incoming_friend_requests');
      final partyRes = await _supabase.rpc('get_my_party_state');
      final partyInvitesRes = await _supabase.rpc('list_incoming_party_invites');

      final friendsRows = (friendsRes as List<dynamic>? ?? const []);
      final friendReqRows = (friendReqRes as List<dynamic>? ?? const []);
      final partyRows = (partyRes as List<dynamic>? ?? const []);
      final partyInviteRows = (partyInvitesRes as List<dynamic>? ?? const []);

      final friends = friendsRows.map((row) {
        final data = row as Map<String, dynamic>;
        final username = ((data['username'] as String?) ?? 'Игрок').trim();
        return FriendUser(
          id: (data['friend_id'] as String? ?? '').trim(),
          username: username.isEmpty ? 'Игрок' : username,
          elo: (data['elo'] as num?)?.toInt() ?? 999,
          avatar: ((data['avatar'] as String?) ?? (username.isEmpty ? '?' : username.characters.first)).toUpperCase(),
        );
      }).where((f) => f.id.isNotEmpty).toList();

      final incomingFriendRequests = friendReqRows.map((row) {
        final data = row as Map<String, dynamic>;
        final username = ((data['sender_username'] as String?) ?? 'Игрок').trim();
        return FriendRequestVm(
          requestId: (data['request_id'] as String? ?? '').trim(),
          senderId: (data['sender_id'] as String? ?? '').trim(),
          senderUsername: username.isEmpty ? 'Игрок' : username,
          senderElo: (data['sender_elo'] as num?)?.toInt() ?? 999,
          senderAvatar: ((data['sender_avatar'] as String?) ?? (username.isEmpty ? '?' : username.characters.first)).toUpperCase(),
        );
      }).where((r) => r.requestId.isNotEmpty).toList();

      final incomingPartyInvites = partyInviteRows.map((row) {
        final data = row as Map<String, dynamic>;
        final username = ((data['inviter_username'] as String?) ?? 'Игрок').trim();
        return PartyInviteVm(
          inviteId: (data['invite_id'] as String? ?? '').trim(),
          partyId: (data['party_id'] as String? ?? '').trim(),
          inviterId: (data['inviter_id'] as String? ?? '').trim(),
          inviterUsername: username.isEmpty ? 'Игрок' : username,
          inviterAvatar: ((data['inviter_avatar'] as String?) ?? (username.isEmpty ? '?' : username.characters.first)).toUpperCase(),
          mode: ((data['party_mode'] as String?) ?? '2v2').trim(),
          region: ((data['party_region'] as String?) ?? 'kz').trim(),
        );
      }).where((r) => r.inviteId.isNotEmpty).toList();

      String? partyId;
      String? partyLeaderId;
      String partyMode = '2v2';
      String partyRegion = 'kz';
      String partyStatus = 'open';
      final members = <PartyMemberVm>[];
      final currentUserId = user.id;

      for (final row in partyRows) {
        final data = row as Map<String, dynamic>;
        partyId ??= (data['party_id'] as String? ?? '').trim();
        partyLeaderId ??= (data['leader_id'] as String? ?? '').trim();
        partyMode = ((data['party_mode'] as String?) ?? partyMode).trim();
        partyRegion = ((data['party_region'] as String?) ?? partyRegion).trim();
        partyStatus = ((data['party_status'] as String?) ?? partyStatus).trim();

        final memberUserId = (data['member_user_id'] as String? ?? '').trim();
        if (memberUserId.isEmpty) continue;
        final username = ((data['member_username'] as String?) ?? 'Игрок').trim();

        members.add(
          PartyMemberVm(
            userId: memberUserId,
            username: username.isEmpty ? 'Игрок' : username,
            elo: (data['member_elo'] as num?)?.toInt() ?? 999,
            avatar: ((data['member_avatar'] as String?) ?? (username.isEmpty ? '?' : username.characters.first)).toUpperCase(),
            ready: (data['member_ready'] as bool?) ?? true,
            isLeader: partyLeaderId == memberUserId,
            isMe: currentUserId == memberUserId,
          ),
        );
      }

      final previousPartyStatus = _partyStatus;
      final wasSearchingPhase = _phase == MatchPhase.searching;
      if (!mounted) return;
      setState(() {
        _friends = friends;
        _incomingFriendRequests = incomingFriendRequests;
        _incomingPartyInvites = incomingPartyInvites;
        _partyId = (partyId != null && partyId!.isNotEmpty) ? partyId : null;
        _partyLeaderId = (partyLeaderId != null && partyLeaderId!.isNotEmpty) ? partyLeaderId : null;
        _partyMode = partyMode;
        _partyRegion = partyRegion;
        _partyStatus = partyStatus;
        _partyMembers = members;
      });

      await _ensurePartyQueueWatcher();

      if (!mounted) return;
      if (_partyStatus == 'searching' && _phase == MatchPhase.lobby) {
        setState(() => _phase = MatchPhase.searching);
      }
      if (_partyStatus == 'open' && _phase == MatchPhase.searching && _matchId == null && _queueId == null) {
        setState(() => _phase = MatchPhase.lobby);
      }
      if (wasSearchingPhase && previousPartyStatus == 'searching' && _partyStatus == 'open') {
        _showMessage('Поиск отменён участником лобби');
      }
    } catch (_) {
      // keep previous social state on temporary backend/RPC errors
    } finally {
      if (!silent && mounted) {
        setState(() => _socialLoading = false);
      }
    }
  }

  Future<void> _sendFriendRequestByPlayerId() async {
    final playerId = _addFriendController.text.trim();
    if (playerId.isEmpty) return;
    try {
      await _supabase.rpc('send_friend_request', params: {'p_player_id': playerId});
      _addFriendController.clear();
      _showMessage('Заявка отправлена');
      await _refreshSocialState();
    } catch (e) {
      _showMessage('Ошибка заявки: $e');
    }
  }

  Future<void> _respondFriendRequest(String requestId, bool accept) async {
    try {
      await _supabase.rpc('respond_friend_request', params: {
        'p_request_id': requestId,
        'p_action': accept ? 'accepted' : 'rejected',
      });
      await _refreshSocialState();
    } catch (e) {
      _showMessage('Ошибка ответа: $e');
    }
  }

  Future<void> _inviteFriendToParty(String friendUserId) async {
    try {
      await _supabase.rpc('party_get_or_create', params: {
        'p_mode': _modeLabel(_mode),
        'p_region_id': _region.id,
      });
      await _supabase.rpc('party_update_settings', params: {
        'p_mode': _modeLabel(_mode),
        'p_region_id': _region.id,
      });
      await _supabase.rpc('party_invite_friend', params: {'p_friend_user_id': friendUserId});
      _showMessage('Инвайт отправлен');
      await _refreshSocialState();
    } catch (e) {
      _showMessage('Ошибка инвайта: $e');
    }
  }

  Future<void> _respondPartyInvite(String inviteId, bool accept) async {
    try {
      await _supabase.rpc('party_respond_invite', params: {
        'p_invite_id': inviteId,
        'p_action': accept ? 'accepted' : 'rejected',
      });
      await _refreshSocialState();
      if (accept) {
        _showMessage('Ты присоединился к пати');
      }
    } catch (e) {
      _showMessage('Ошибка ответа на инвайт: $e');
    }
  }

  Future<void> _leaveParty() async {
    try {
      await _supabase.rpc('party_leave');
      await _refreshSocialState();
      _showMessage('Ты вышел из пати');
    } catch (e) {
      _showMessage('Ошибка выхода из пати: $e');
    }
  }

  Future<void> _toggleMyReady(bool ready) async {
    try {
      await _supabase.rpc('party_set_ready', params: {'p_ready': ready});
      await _refreshSocialState(silent: true);
    } catch (e) {
      _showMessage('Ошибка ready статуса: $e');
    }
  }

  void _openFriendsSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF10101A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        final inPartyIds = _partyMembers.map((m) => m.userId).toSet();
        final inviteCandidates = _friends.where((f) => !inPartyIds.contains(f.id)).toList();
        return SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Друзья и инвайты',
                  style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _addFriendController,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    hintText: 'ШВ (Player ID) для добавления в друзья',
                    hintStyle: const TextStyle(color: Color(0x66FFFFFF)),
                    filled: true,
                    fillColor: const Color(0xFF171727),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0x1FFFFFFF)),
                    ),
                    suffixIcon: IconButton(
                      onPressed: _sendFriendRequestByPlayerId,
                      icon: const Icon(Icons.send, color: _accentColor),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Доступно для приглашения: ${inviteCandidates.length}',
                    style: const TextStyle(color: Color(0x99FFFFFF), fontSize: 12),
                  ),
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: inviteCandidates.length,
                    itemBuilder: (context, index) {
                      final f = inviteCandidates[index];
                      return ListTile(
                        dense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 2),
                        leading: _Avatar(letter: f.avatar, size: 34, color: const Color(0xFF4A90E2)),
                        title: Text(f.username, style: const TextStyle(color: Colors.white, fontSize: 14)),
                        subtitle: Text('${f.elo} ELO', style: const TextStyle(color: Color(0x66FFFFFF), fontSize: 11)),
                        trailing: TextButton(
                          onPressed: _isPartyLeader ? () => _inviteFriendToParty(f.id) : null,
                          child: const Text('Пригласить'),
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
    );
  }

  void _openIncomingSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF10101A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Входящие приглашения',
                  style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                if (_incomingFriendRequests.isEmpty && _incomingPartyInvites.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 18),
                    child: Text('Пусто', style: TextStyle(color: Color(0x66FFFFFF))),
                  ),
                if (_incomingFriendRequests.isNotEmpty)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Запросы в друзья (${_incomingFriendRequests.length})',
                      style: const TextStyle(color: Color(0x99FFFFFF), fontSize: 12),
                    ),
                  ),
                ..._incomingFriendRequests.map((r) {
                  return ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 2),
                    leading: _Avatar(letter: r.senderAvatar, size: 34, color: const Color(0xFF4A90E2)),
                    title: Text(r.senderUsername, style: const TextStyle(color: Colors.white, fontSize: 14)),
                    subtitle: Text('${r.senderElo} ELO', style: const TextStyle(color: Color(0x66FFFFFF), fontSize: 11)),
                    trailing: Wrap(
                      spacing: 4,
                      children: [
                        TextButton(onPressed: () => _respondFriendRequest(r.requestId, false), child: const Text('Отклонить')),
                        TextButton(onPressed: () => _respondFriendRequest(r.requestId, true), child: const Text('Принять')),
                      ],
                    ),
                  );
                }),
                if (_incomingPartyInvites.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Инвайты в пати (${_incomingPartyInvites.length})',
                      style: const TextStyle(color: Color(0x99FFFFFF), fontSize: 12),
                    ),
                  ),
                ],
                ..._incomingPartyInvites.map((r) {
                  return ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 2),
                    leading: _Avatar(letter: r.inviterAvatar, size: 34, color: const Color(0xFF4A90E2)),
                    title: Text(r.inviterUsername, style: const TextStyle(color: Colors.white, fontSize: 14)),
                    subtitle: Text('${r.mode} · ${r.region.toUpperCase()}', style: const TextStyle(color: Color(0x66FFFFFF), fontSize: 11)),
                    trailing: Wrap(
                      spacing: 4,
                      children: [
                        TextButton(onPressed: () => _respondPartyInvite(r.inviteId, false), child: const Text('Отклонить')),
                        TextButton(onPressed: () => _respondPartyInvite(r.inviteId, true), child: const Text('В лобби')),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _startPartySearch() async {
    if (!_isPartyLeader) {
      _showMessage('Только лидер пати может запускать поиск');
      return;
    }
    if (!_allNonLeadersReady) {
      _showMessage('Не все участники пати готовы');
      return;
    }

    setState(() {
      _phase = MatchPhase.searching;
      _queueId = null;
      _searchDiagMessage = null;
      _searchError = null;
      _matchId = null;
      _ctPlayers = [];
      _tPlayers = [];
      _pickedMap = null;
      _opponentLobbyLink = null;
      _lobbyLinkSubmitted = false;
      _lastResultLabel = null;
      _lastScoreLabel = null;
      _lastResultWin = null;
      _lastEloDelta = null;
      _resultCtScore = null;
      _resultTScore = null;
      _resultJson = null;
      _acceptFailedPlayer = null;
      _queueCount = 0;
    });

    try {
      final modeLabel = _modeLabel(_mode);
      await _supabase.rpc('party_update_settings', params: {
        'p_mode': modeLabel,
        'p_region_id': _region.id,
      });
      final queueIdsRes = await _supabase.rpc('party_start_search', params: {
        'p_region_id': _region.id,
        'p_mode': modeLabel,
      });

      final queueIds = (queueIdsRes as List<dynamic>? ?? const []).map((e) => (e as String?)?.trim() ?? '').where((e) => e.isNotEmpty).toList();
      if (queueIds.isEmpty) {
        throw StateError('party_start_search не вернул queue id');
      }

      final me = _supabase.auth.currentUser;
      if (me == null) throw StateError('Пользователь не найден');

      final myQueue = await _supabase
          .from('match_queue')
          .select('id,status,match_id')
          .eq('user_id', me.id)
          .eq('status', 'queued')
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();

      final myQueueId = (myQueue?['id'] as String?)?.trim();
      if (myQueueId == null || myQueueId.isEmpty) {
        throw StateError('Не удалось определить queue id текущего игрока');
      }

      _queueId = myQueueId;
      if (!mounted) return;
      setState(() {
        _searchDiagMessage = 'party=${_partyId ?? '-'} · queueId=$_queueId · mode=$modeLabel · region=${_region.id} · queued=${queueIds.length}';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _searchError = e.toString();
        _phase = MatchPhase.lobby;
      });
      _showMessage('Ошибка старта пати-поиска: $e');
      return;
    }

    _startQueueCountPolling();
    _attachQueueChannel(_queueId!);
  }

  void _attachQueueChannel(String queueId) {
    _queueChannel?.unsubscribe();
    _queueChannel = _supabase
        .channel('queue_$queueId')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'match_queue',
          callback: (payload) {
            final id = payload.newRecord['id'] as String?;
            if (id != _queueId) return;
            final status = payload.newRecord['status'] as String?;
            final matchId = payload.newRecord['match_id'] as String?;
            if (mounted) {
              setState(() {
                _searchDiagMessage = 'queueId=${_queueId ?? '-'} · mode=${_modeLabel(_mode)} · region=${_region.id} · status=${status ?? '-'}';
              });
            }
            if (matchId != null && matchId.isNotEmpty) {
              _tryEnterMatch(matchId);
            }
          },
        )
        .subscribe();
  }

  Future<void> _ensurePartyQueueWatcher() async {
    final user = _supabase.auth.currentUser;
    if (user == null || _partyId == null) return;

    final row = await _supabase
        .from('match_queue')
        .select('id,status,match_id,mode')
        .eq('user_id', user.id)
        .eq('party_id', _partyId!)
        .inFilter('status', ['queued', 'created', 'matched'])
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();

    final queueId = (row?['id'] as String?)?.trim();
    final matchId = (row?['match_id'] as String?)?.trim();
    final mode = (row?['mode'] as String?)?.trim();

    if (queueId != null && queueId.isNotEmpty) {
      if (_queueId != queueId && mounted) {
        setState(() {
          _queueId = queueId;
          if (mode != null && mode.isNotEmpty) {
            _mode = switch (mode) {
              '1v1' => MatchMode.v1,
              '2v2' => MatchMode.v2,
              '3v3' => MatchMode.v3,
              _ => MatchMode.v5,
            };
          }
          _phase = MatchPhase.searching;
        });
      }
      _startQueueCountPolling();
      _attachQueueChannel(queueId);
    }

    if (matchId != null && matchId.isNotEmpty) {
      await _tryEnterMatch(matchId);
    }
  }

  Future<void> _resumeActiveMatchIfAny() async {
    final user = _supabase.auth.currentUser;
    if (user == null) return;

    try {
      final playerRows = await _supabase
          .from('match_players')
          .select('match_id,created_at')
          .eq('user_id', user.id)
          .order('created_at', ascending: false)
          .limit(30);

      final rows = (playerRows as List<dynamic>?) ?? [];
      if (rows.isEmpty) return;

      final orderedMatchIds = <String>[];
      final seen = <String>{};
      for (final row in rows) {
        final data = row as Map<String, dynamic>;
        final id = (data['match_id'] as String?)?.trim();
        if (id == null || id.isEmpty || seen.contains(id)) continue;
        seen.add(id);
        orderedMatchIds.add(id);
      }
      if (orderedMatchIds.isEmpty) return;

      final matches = await _supabase
          .from('matchmaking_matches')
          .select('id,status')
          .inFilter('id', orderedMatchIds);

      final statusById = <String, String>{};
      for (final row in (matches as List<dynamic>?) ?? []) {
        final data = row as Map<String, dynamic>;
        final id = (data['id'] as String?)?.trim();
        final status = (data['status'] as String?)?.trim();
        if (id == null || id.isEmpty || status == null || status.isEmpty) continue;
        statusById[id] = status;
      }

      String? activeMatchId;
      for (final id in orderedMatchIds) {
        final status = statusById[id];
        if (status != null && _activeMatchStatuses.contains(status) && !_manuallyExitedMatchIds.contains(id)) {
          activeMatchId = id;
          break;
        }
      }

      if (activeMatchId == null || activeMatchId == _matchId) return;
      await _tryEnterMatch(activeMatchId);
    } catch (_) {
      // keep lobby fallback
    }
  }

  Future<void> _loadCurrentUserLobbyInfo() async {
    final user = _supabase.auth.currentUser;
    if (user == null) return;

    String? username = (user.userMetadata?['username'] as String?)?.trim();
    username ??= (user.userMetadata?['name'] as String?)?.trim();
    username ??= user.email?.split('@').first.trim();
    int? elo;
    String? profileId;

    try {
      Map<String, dynamic>? userRow = await _supabase
          .from('users')
          .select()
          .eq('user_id', user.id)
          .maybeSingle();

      userRow ??= await _supabase
          .from('users')
          .select()
          .eq('id', user.id)
          .maybeSingle();

      if (userRow != null) {
        username = ((userRow['username'] as String?) ?? (userRow['name'] as String?) ?? (userRow['nickname'] as String?))?.trim() ?? username;
        final userElo = (userRow['elo_rating'] as num?)?.toInt() ?? (userRow['total_rating'] as num?)?.toInt();
        if (userElo != null && userElo > 0) {
          elo = userElo;
        } else {
          await _supabase.from('users').upsert({'user_id': user.id, 'elo_rating': 800});
          elo = 800;
        }
        profileId = (userRow['profile_id'] as String?)?.trim();
      } else {
        await _supabase.from('users').upsert({'user_id': user.id, 'elo_rating': 800});
        elo = 800;
      }
    } catch (_) {
      // fallback below
    }

    try {
      Map<String, dynamic>? profile = await _supabase
          .from('profiles')
          .select('id,username,total_rating')
          .eq('id', profileId ?? user.id)
          .maybeSingle();

      profile ??= await _supabase
          .from('profiles')
          .select('id,username,total_rating')
          .eq('id', user.id)
          .maybeSingle();

      if (profile != null) {
        username = ((profile['username'] as String?)?.trim()) ?? username;
        final profileElo = (profile['total_rating'] as num?)?.toInt();
        if (profileElo != null && profileElo > 0) {
          elo = profileElo;
        }
      }
    } catch (_) {
      // keep current fallback
    }

    setState(() {
      _myUsername = (username == null || username.isEmpty) ? 'Игрок' : username;
      _myElo = (elo != null && elo > 0) ? elo : 999;
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _acceptTimerHandle?.cancel();
    _vetoTimerHandle?.cancel();
    _matchmakerTimer?.cancel();
    _queueCountTimer?.cancel();
    _autoExitTimer?.cancel();
    _authStateSub?.cancel();
    _addFriendController.dispose();
    _lobbyLinkController.dispose();
    _socialChannel?.unsubscribe();
    _queueChannel?.unsubscribe();
    _matchChannel?.unsubscribe();
    _playersChannel?.unsubscribe();
    _eventsChannel?.unsubscribe();
    super.dispose();
  }

  Future<void> _startSearch() async {
    if (_hasParty) {
      await _startPartySearch();
      return;
    }

    final user = _supabase.auth.currentUser;
    if (user == null) {
      _showMessage('Требуется вход в аккаунт');
      return;
    }
    setState(() {
      _phase = MatchPhase.searching;
      _queueId = null;
      _searchDiagMessage = null;
      _searchError = null;
      _matchId = null;
      _ctPlayers = [];
      _tPlayers = [];
      _pickedMap = null;
      _opponentLobbyLink = null;
      _lobbyLinkSubmitted = false;
      _lastResultLabel = null;
      _lastScoreLabel = null;
      _lastResultWin = null;
      _lastEloDelta = null;
      _resultCtScore = null;
      _resultTScore = null;
      _resultJson = null;
      _acceptFailedPlayer = null;
      _queueCount = 0;
    });

    try {
      final modeLabel = _modeLabel(_mode);

      await _supabase
          .from('match_queue')
          .update({'status': 'cancelled'})
          .eq('user_id', user.id)
          .eq('status', 'queued');

      final response = await _supabase.from('match_queue').insert({
        'user_id': user.id,
        'region_id': _region.id,
        'mode': modeLabel,
        'status': 'queued',
      }).select('id').maybeSingle();

      _queueId = response?['id'] as String?;
      if (_queueId == null || _queueId!.isEmpty) {
        throw StateError('insert вернул пустой queue id');
      }

      final verifyRow = await _supabase
          .from('match_queue')
          .select('id,status,mode,region_id,match_id')
          .eq('id', _queueId!)
          .maybeSingle();

      if (verifyRow == null) {
        throw StateError('очередь не найдена после insert');
      }

      final verifyStatus = verifyRow['status'] as String?;
      final verifyMode = verifyRow['mode'] as String?;
      final verifyRegion = verifyRow['region_id'] as String?;
      final verifyMatchId = verifyRow['match_id'] as String?;
      const allowedStatuses = {'queued', 'created', 'matched'};
      if (!allowedStatuses.contains(verifyStatus) || verifyMode != modeLabel || verifyRegion != _region.id) {
        throw StateError('очередь создана с некорректными полями: status=$verifyStatus, mode=$verifyMode, region=$verifyRegion');
      }

      setState(() {
        _searchDiagMessage = 'queueId=${_queueId!} · mode=$modeLabel · region=${_region.id} · status=$verifyStatus${verifyMatchId == null ? '' : ' · match=$verifyMatchId'}';
      });

      if (verifyMatchId != null && verifyMatchId.isNotEmpty) {
        final entered = await _tryEnterMatch(verifyMatchId);
        if (entered) {
          return;
        }
      }
    } catch (e) {
      if (!mounted) return;
      final message = e.toString();
      setState(() {
        _searchError = message;
        _phase = MatchPhase.lobby;
      });
      _showMessage('Ошибка очереди: $message');
      return;
    }

    _startQueueCountPolling();

    _attachQueueChannel(_queueId!);

    _matchmakerTimer?.cancel();
    final row = await _supabase
        .from('match_queue')
        .select('match_id,status')
        .eq('id', _queueId!)
        .maybeSingle();
    if (mounted && row != null) {
      setState(() {
        _searchDiagMessage = 'queueId=${_queueId ?? '-'} · mode=${_modeLabel(_mode)} · region=${_region.id} · status=${row['status'] ?? '-'}';
      });
    }
    final matchId = row?['match_id'] as String?;
    if (matchId != null && matchId.isNotEmpty) {
      final entered = await _tryEnterMatch(matchId);
      if (entered) {
        return;
      }
    }

    var attempts = 0;
    var intervalSeconds = 1;
    _matchmakerTimer = Timer.periodic(Duration(seconds: intervalSeconds), (timer) async {
      if (!mounted || _phase != MatchPhase.searching || _queueId == null) {
        timer.cancel();
        return;
      }
      attempts += 1;
      if (attempts > 12) {
        timer.cancel();
        return;
      }
      if (attempts == 5) {
        intervalSeconds = 2;
        timer.cancel();
        _matchmakerTimer = Timer.periodic(Duration(seconds: intervalSeconds), (inner) async {
          if (!mounted || _phase != MatchPhase.searching || _queueId == null) {
            inner.cancel();
            return;
          }
          attempts += 1;
          if (attempts > 12) {
            inner.cancel();
            return;
          }
          final pollRow = await _supabase
              .from('match_queue')
              .select('match_id,status')
              .eq('id', _queueId!)
              .maybeSingle();
          if (mounted && pollRow != null) {
            setState(() {
              _searchDiagMessage = 'queueId=${_queueId ?? '-'} · mode=${_modeLabel(_mode)} · region=${_region.id} · status=${pollRow['status'] ?? '-'}';
            });
          }
          final polledMatchId = pollRow?['match_id'] as String?;
          if (polledMatchId != null && polledMatchId.isNotEmpty) {
            final entered = await _tryEnterMatch(polledMatchId);
            if (entered) {
              inner.cancel();
            }
          }
        });
        return;
      }
      final pollRow = await _supabase
          .from('match_queue')
          .select('match_id,status')
          .eq('id', _queueId!)
          .maybeSingle();
      if (mounted && pollRow != null) {
        setState(() {
          _searchDiagMessage = 'queueId=${_queueId ?? '-'} · mode=${_modeLabel(_mode)} · region=${_region.id} · status=${pollRow['status'] ?? '-'}';
        });
      }
      final polledMatchId = pollRow?['match_id'] as String?;
      if (polledMatchId != null && polledMatchId.isNotEmpty) {
        final entered = await _tryEnterMatch(polledMatchId);
        if (entered) {
          timer.cancel();
        }
      }
    });
  }

  Future<void> _cancelSearch() async {
    if (_hasParty) {
      try {
        await _supabase.rpc('party_cancel_search');
      } catch (_) {
        // fallback to local queue cancellation below
      }
    }

    final id = _queueId;
    if (id != null) {
      await _supabase.from('match_queue').update({'status': 'cancelled'}).eq('id', id);
    }
    _matchmakerTimer?.cancel();
    _queueCountTimer?.cancel();
    _queueChannel?.unsubscribe();
    setState(() {
      _phase = MatchPhase.lobby;
      _searchDiagMessage = null;
    });
  }

  void _resetLocalMatchState({MatchPhase phase = MatchPhase.lobby}) {
    _acceptTimerHandle?.cancel();
    _vetoTimerHandle?.cancel();
    _matchmakerTimer?.cancel();
    _queueCountTimer?.cancel();
    _autoExitTimer?.cancel();

    _queueChannel?.unsubscribe();
    _matchChannel?.unsubscribe();
    _playersChannel?.unsubscribe();
    _eventsChannel?.unsubscribe();
    _queueChannel = null;
    _matchChannel = null;
    _playersChannel = null;
    _eventsChannel = null;

    _lobbyLinkController.clear();
    _autoExitScheduledMatchId = null;

    setState(() {
      _phase = phase;
      _queueId = null;
      _matchId = null;
      _myTeam = null;
      _isCaptain = false;
      _searchDiagMessage = null;
      _searchError = null;
      _lobbyPhaseReady = false;
      _ctPlayers = [];
      _tPlayers = [];
      _acceptFailedPlayer = null;
      _remainingMaps = _maps.map((m) => m.id).toList();
      _bans = [];
      _animBan = null;
      _pickedMap = null;
      _lastBanCount = 0;
      _lobbyLinkSubmitted = false;
      _opponentLobbyLink = null;
      _uploadingResult = false;
      _resultImportError = null;
      _lastResultLabel = null;
      _lastScoreLabel = null;
      _lastResultWin = null;
      _lastEloDelta = null;
      _resultCtScore = null;
      _resultTScore = null;
      _resultJson = null;
      _lastParsedJson = null;
      _lastOcrDebug = null;
      _lastImportedImagePath = null;
      _acceptTimer = 20;
      _acceptDeadlineAt = null;
      _vetoTimer = 25;
    });
  }

  void _leaveMatchFromLobbyLink() {
    final activeMatchId = _matchId?.trim();
    if (activeMatchId != null && activeMatchId.isNotEmpty) {
      _manuallyExitedMatchIds.add(activeMatchId);
    }
    _resetLocalMatchState();
  }

  Future<bool> _tryEnterMatch(String? rawMatchId) async {
    final matchId = rawMatchId?.trim();
    if (matchId == null || matchId.isEmpty) return false;

    if (_manuallyExitedMatchIds.contains(matchId)) {
      if (mounted && _phase == MatchPhase.searching) {
        setState(() {
          _searchDiagMessage = 'Пропущен ранее покинутый матч: $matchId';
        });
      }
      return false;
    }

    try {
      final meta = await _supabase
          .from('matchmaking_matches')
          .select('status,result_ct_score,result_t_score')
          .eq('id', matchId)
          .maybeSingle();

      final status = (meta?['status'] as String?)?.trim();
      final hasResult = meta?['result_ct_score'] != null && meta?['result_t_score'] != null;
      final isActiveStatus = status != null && _activeMatchStatuses.contains(status);
      if (!isActiveStatus || hasResult) {
        _manuallyExitedMatchIds.add(matchId);
        if (mounted && _phase == MatchPhase.searching) {
          setState(() {
            _searchDiagMessage =
                'Пропущен неактивный матч: $matchId · status=${status ?? 'unknown'}';
          });
        }
        return false;
      }
    } catch (_) {
      if (mounted && _phase == MatchPhase.searching) {
        setState(() {
          _searchDiagMessage = 'Не удалось проверить статус матча: $matchId';
        });
      }
      return false;
    }

    await _loadMatch(matchId);
    return true;
  }

  void _scheduleAutoExitAfterResultIfNeeded() {
    if (_resultCtScore == null || _resultTScore == null) return;
    final matchId = _matchId?.trim();
    if (matchId == null || matchId.isEmpty) return;

    if (_autoExitScheduledMatchId == matchId && (_autoExitTimer?.isActive ?? false)) {
      return;
    }

    _autoExitTimer?.cancel();
    _autoExitScheduledMatchId = matchId;
    _autoExitTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      if (_matchId?.trim() != matchId) return;
      _manuallyExitedMatchIds.add(matchId);
      _resetLocalMatchState();
      _showMessage('Матч зарегистрирован · возврат в лобби');
    });
  }

  Future<void> _loadMatch(String matchId) async {
    _matchmakerTimer?.cancel();
    _queueCountTimer?.cancel();
    _matchId = matchId;
    _queueChannel?.unsubscribe();


    await _fetchMatchPlayers();
    await _fetchMatchMeta();

    _playersChannel?.unsubscribe();
    _playersChannel = _supabase
        .channel('match_players_$matchId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'match_players',
          callback: (payload) {
            if (payload.newRecord['match_id'] != matchId && payload.oldRecord['match_id'] != matchId) {
              return;
            }
            _fetchMatchPlayers();
          },
        )
        .subscribe();

    _matchChannel?.unsubscribe();
    _matchChannel = _supabase
        .channel('match_$matchId')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'matchmaking_matches',
          callback: (payload) {
            if (payload.newRecord['id'] != matchId) return;
            final status = payload.newRecord['status'] as String?;
            final phaseStartedAtRaw = payload.newRecord['phase_started_at'];
            final lobbyLink = payload.newRecord['lobby_link'] as String?;
            final mapId = payload.newRecord['map_id'] as String?;
            final resultCt = payload.newRecord['result_ct_score'] as int?;
            final resultT = payload.newRecord['result_t_score'] as int?;
            final resultJson = payload.newRecord['result_json'] as String?;
            _syncAcceptDeadline(status: status, phaseStartedAtRaw: phaseStartedAtRaw);
            if (mapId != null) {
              _pickedMap = _maps.firstWhere((m) => m.id == mapId, orElse: () => _maps.first);
            }
            if (lobbyLink != null && lobbyLink.isNotEmpty) {
              setState(() => _opponentLobbyLink = lobbyLink);
            }
            _applyMatchResultFromMeta(ctScore: resultCt, tScore: resultT, json: resultJson);
            if (status == 'veto' && _phase != MatchPhase.veto) {
              _startVetoPhase();
            }
            if (status == 'lobby' && _phase != MatchPhase.lobbyLink) {
              _startLobbyPhase();
            }
            if (status == 'cancelled' && _phase != MatchPhase.lobby) {
              _showMessage('Матч отменён');
              setState(() => _phase = MatchPhase.lobby);
            }
          },
        )
        .subscribe();

    _eventsChannel?.unsubscribe();
    _eventsChannel = _supabase
        .channel('match_events_$matchId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'match_events',
          callback: (payload) {
            if (payload.newRecord['match_id'] != matchId) return;
            final type = payload.newRecord['type'] as String?;
            if (type == 'ban') {
              _fetchBans();
            }
          },
        )
        .subscribe();

    if (_phase != MatchPhase.veto && _phase != MatchPhase.lobbyLink) {
      setState(() => _phase = MatchPhase.accept);
      _startAcceptTimer();
    }
  }

  Future<void> _fetchMatchPlayers() async {
    if (_matchId == null) return;
    final user = _supabase.auth.currentUser;
    final response = await _supabase
        .from('match_players')
        .select('user_id,username,team,is_captain,accepted')
        .eq('match_id', _matchId!)
        .order('created_at');

    final rows = (response as List<dynamic>?) ?? [];
    final ct = <MatchPlayer>[];
    final t = <MatchPlayer>[];
    for (final row in rows) {
      final data = row as Map<String, dynamic>;
      final name = (data['username'] as String?) ?? 'Player';
      final team = (data['team'] as String?) ?? 'ct';
      final isCaptain = (data['is_captain'] as bool?) ?? false;
      final accepted = data['accepted'] as bool?;
      final isMe = user != null && data['user_id'] == user.id;
      final avatar = name.isNotEmpty ? name.characters.first.toUpperCase() : 'P';
      final player = MatchPlayer(
        id: data['user_id'] as String? ?? '',
        name: name,
        avatar: avatar,
        isCaptain: isCaptain,
        isMe: isMe,
        accepted: accepted,
      );
      if (team == 't') {
        t.add(player);
      } else {
        ct.add(player);
      }
      if (isMe) {
        _myTeam = team;
        _isCaptain = isCaptain;
      }
    }
    setState(() {
      _ctPlayers = ct;
      _tPlayers = t;
    });
    _applyMatchResultFromMeta();

    if (_phase == MatchPhase.searching) {
      final expectedPlayers = _matchSizeFor(_mode);
      final readyToAccept = ct.length + t.length >= expectedPlayers && expectedPlayers > 0;
      if (readyToAccept) {
        setState(() => _phase = MatchPhase.accept);
        _startAcceptTimer();
      }
      return;
    }

    if (_phase == MatchPhase.accept) {
      final acceptedCount = [...ct, ...t].where((p) => p.accepted == true).length;
      final expectedPlayers = _matchSizeFor(_mode);
      final ready = acceptedCount >= expectedPlayers && expectedPlayers > 0;
      if (ready && _matchId != null) {
        await _supabase.rpc('match_set_status', params: {
          'p_match_id': _matchId,
          'p_new_status': 'veto',
          'p_expected_status': 'accept',
        });
        if (_phase != MatchPhase.veto) {
          _startVetoPhase();
        }
      }
    }
  }

  Future<void> _fetchMatchMeta() async {
    if (_matchId == null) return;
    final response = await _supabase
        .from('matchmaking_matches')
        .select('status,phase_started_at,map_id,lobby_link,result_ct_score,result_t_score,result_json')
        .eq('id', _matchId!)
        .maybeSingle();
    if (response == null) return;
    final lobbyLink = response['lobby_link'] as String?;
    final mapId = response['map_id'] as String?;
    final status = response['status'] as String?;
    final phaseStartedAtRaw = response['phase_started_at'];
    final resultCt = response['result_ct_score'] as int?;
    final resultT = response['result_t_score'] as int?;
    final resultJson = response['result_json'] as String?;
    _syncAcceptDeadline(status: status, phaseStartedAtRaw: phaseStartedAtRaw);
    if (mapId != null) {
      _pickedMap = _maps.firstWhere((m) => m.id == mapId, orElse: () => _maps.first);
    }
    if (lobbyLink != null && lobbyLink.isNotEmpty) {
      _opponentLobbyLink = lobbyLink;
    }
    _applyMatchResultFromMeta(ctScore: resultCt, tScore: resultT, json: resultJson);
    if (status == 'veto' && _phase != MatchPhase.veto) {
      _startVetoPhase();
      return;
    }
    if (status == 'lobby' && _phase != MatchPhase.lobbyLink) {
      _startLobbyPhase();
      return;
    }
    if (status == 'accept' && _phase != MatchPhase.accept) {
      setState(() => _phase = MatchPhase.accept);
      _startAcceptTimer();
    }
  }

  void _applyMatchResultFromMeta({int? ctScore, int? tScore, String? json}) {
    if (!mounted) return;
    _resultCtScore = ctScore ?? _resultCtScore;
    _resultTScore = tScore ?? _resultTScore;
    _resultJson = json ?? _resultJson;
    if (_resultCtScore == null || _resultTScore == null) return;
    final scoreLabel = 'CT $_resultCtScore : $_resultTScore T';
    String? resultLabel;
    bool? resultWin;
    if (_myTeam != null && _resultCtScore != _resultTScore) {
      final ctWon = _resultCtScore! > _resultTScore!;
      final myWon = _myTeam == 'ct' ? ctWon : !ctWon;
      resultLabel = myWon ? 'win' : 'lose';
      resultWin = myWon;
    } else if (_myTeam != null && _resultCtScore == _resultTScore) {
      resultLabel = 'draw';
      resultWin = null;
    }
    setState(() {
      _lastResultLabel = resultLabel;
      _lastScoreLabel = scoreLabel;
      _lastResultWin = resultWin;
      _lastParsedJson = _resultJson ?? _lastParsedJson;
    });
    unawaited(_loadMyEloChange());
    _scheduleAutoExitAfterResultIfNeeded();
  }

  Future<void> _loadMyEloChange() async {
    final matchId = _matchId?.trim();
    final user = _supabase.auth.currentUser;
    if (matchId == null || matchId.isEmpty || user == null) return;
    try {
      final row = await _supabase
          .from('rating_changes')
          .select('delta')
          .eq('match_id', matchId)
          .eq('profile_id', user.id)
          .maybeSingle();
      if (!mounted || row == null) return;
      setState(() {
        _lastEloDelta = (row['delta'] as num?)?.toInt();
      });
    } catch (_) {
      // Elo change may be unavailable on older schema.
    }
  }

  void _startAcceptTimer() {
    _acceptTimerHandle?.cancel();
    _acceptTimer = _remainingAcceptSeconds();
    if (_acceptTimer <= 0) {
      _acceptTimer = 0;
      unawaited(_handleAcceptTimeout());
      return;
    }
    _acceptTimerHandle = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      final remaining = _remainingAcceptSeconds();
      if (remaining <= 0) {
        timer.cancel();
        setState(() => _acceptTimer = 0);
        _handleAcceptTimeout();
        return;
      }
      setState(() => _acceptTimer = remaining);
    });
  }

  Future<void> _handleAcceptTimeout() async {
    if (_matchId == null || _phase != MatchPhase.accept) return;
    final cancelled = await _supabase.rpc('match_set_status', params: {
      'p_match_id': _matchId,
      'p_new_status': 'cancelled',
      'p_expected_status': 'accept',
    });
    if (cancelled != true) {
      await _fetchMatchMeta();
      return;
    }
    await _supabase
        .from('match_queue')
        .update({'status': 'cancelled'}).eq('match_id', _matchId!);
    if (!mounted) return;
    final declined = [..._ctPlayers, ..._tPlayers].firstWhere(
      (p) => p.accepted != true,
      orElse: () => const MatchPlayer(id: '', name: 'Игрок', avatar: '?', isCaptain: false, isMe: false, accepted: null),
    );
    setState(() {
      _acceptFailedPlayer = declined;
      _phase = MatchPhase.acceptFailed;
    });
  }

  void _syncAcceptDeadline({required String? status, required dynamic phaseStartedAtRaw}) {
    if (status != 'accept') {
      _acceptDeadlineAt = null;
      _acceptTimerHandle?.cancel();
      return;
    }

    final startedAt = _parseDateTime(phaseStartedAtRaw);
    final base = startedAt ?? DateTime.now().toUtc();
    _acceptDeadlineAt = base.add(const Duration(seconds: 20));
  }

  int _remainingAcceptSeconds() {
    final deadline = _acceptDeadlineAt;
    if (deadline == null) return _acceptTimer;
    final diff = deadline.difference(DateTime.now().toUtc()).inSeconds;
    return diff < 0 ? 0 : diff;
  }

  DateTime? _parseDateTime(dynamic raw) {
    if (raw == null) return null;
    if (raw is DateTime) return raw.toUtc();
    if (raw is String) return DateTime.tryParse(raw)?.toUtc();
    return null;
  }

  void _startQueueCountPolling() {
    _queueCountTimer?.cancel();
    _queueCountTimer = Timer.periodic(const Duration(seconds: 4), (_) async {
      if (!mounted || _phase != MatchPhase.searching) return;
      await _fetchQueueCount();
    });
    _fetchQueueCount();
  }

  Future<void> _fetchQueueCount() async {
    final modeLabel = _modeLabel(_mode);
    int? count;
    try {
      final rpcResult = await _supabase.rpc('get_queue_count', params: {
        'p_region_id': _region.id,
        'p_mode': modeLabel,
      });
      if (rpcResult is num) {
        count = rpcResult.toInt();
      } else if (rpcResult is String) {
        count = int.tryParse(rpcResult);
      } else if (rpcResult is Map<String, dynamic>) {
        final raw = rpcResult['count'];
        if (raw is num) count = raw.toInt();
        if (raw is String) count = int.tryParse(raw);
      }
    } catch (_) {
      // fallback below
    }

    if (count == null) {
      final response = await _supabase
          .from('match_queue')
          .select('id')
          .eq('region_id', _region.id)
          .eq('mode', modeLabel)
          .eq('status', 'queued');
      count = (response as List<dynamic>).length;
    }

    if (!mounted) return;
    setState(() => _queueCount = count ?? 0);
  }

  Future<void> _returnToQueueFromFail() async {
    setState(() => _phase = MatchPhase.lobby);
    await _startSearch();
  }

  Future<void> _confirmAccept() async {
    final user = _supabase.auth.currentUser;
    if (user == null || _matchId == null) return;
    await _supabase
        .from('match_players')
        .update({'accepted': true})
        .eq('match_id', _matchId!)
        .eq('user_id', user.id);
    await _fetchMatchPlayers();
  }

  void _startVetoPhase() {
    _vetoTimerHandle?.cancel();
    _vetoTimer = 25;
    _remainingMaps = _maps.map((m) => m.id).toList();
    _bans = [];
    _animBan = null;
    _lastBanCount = 0;
    setState(() => _phase = MatchPhase.veto);
    _fetchBans();
    _startVetoTimer();
  }

  void _startLobbyPhase() {
    setState(() => _phase = MatchPhase.lobbyLink);
    _fetchMatchMeta();
  }

  void _startVetoTimer() {
    _vetoTimerHandle?.cancel();
    _vetoTimer = 25;
    _vetoTimerHandle = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_vetoTimer <= 1) {
        timer.cancel();
        _autoBanIfMyTurn();
        return;
      }
      setState(() => _vetoTimer -= 1);
    });
  }

  Future<void> _fetchBans() async {
    if (_matchId == null) return;
    final response = await _supabase
        .from('match_events')
        .select('map_id,team,auto')
        .eq('match_id', _matchId!)
        .eq('type', 'ban')
        .order('created_at');
    final rows = (response as List<dynamic>?) ?? [];
    final bans = <MatchBan>[];
    for (final row in rows) {
      final data = row as Map<String, dynamic>;
      bans.add(
        MatchBan(
          mapId: data['map_id'] as String? ?? '',
          team: data['team'] as String? ?? 'ct',
          auto: (data['auto'] as bool?) ?? false,
        ),
      );
    }
    final remaining = _maps.map((m) => m.id).where((id) => !bans.any((b) => b.mapId == id)).toList();
    if (bans.length != _lastBanCount) {
      _lastBanCount = bans.length;
      _startVetoTimer();
    }
    setState(() {
      _bans = bans;
      _remainingMaps = remaining;
    });
    if (remaining.length == 1 && _matchId != null && !_lobbyPhaseReady) {
      _lobbyPhaseReady = true;
      final mapId = remaining.first;
      await _supabase.rpc('match_try_set_map_and_lobby', params: {
        'p_match_id': _matchId,
        'p_map_id': mapId,
      });
      _pickedMap = _maps.firstWhere((m) => m.id == mapId, orElse: () => _maps.first);
      _startLobbyPhase();
    }
  }

  String? get _currentTeam => _bans.length < _banOrder.length ? _banOrder[_bans.length] : null;

  bool get _isMyTurn => _isCaptain && _currentTeam == _myTeam && _bans.length < _banOrder.length;

  Future<void> _autoBanIfMyTurn() async {
    if (!_isMyTurn || _remainingMaps.length <= 1) return;
    final pick = _remainingMaps[Random().nextInt(_remainingMaps.length)];
    await _banMap(pick, auto: true);
  }

  Future<void> _banMap(String mapId, {bool auto = false}) async {
    if (!_isMyTurn || _matchId == null) return;
    if (!_remainingMaps.contains(mapId)) return;
    if (_bans.any((b) => b.mapId == mapId)) return;
    setState(() => _animBan = mapId);
    await _supabase.from('match_events').insert({
      'match_id': _matchId,
      'type': 'ban',
      'team': _myTeam,
      'map_id': mapId,
      'auto': auto,
    });
    Future.delayed(const Duration(milliseconds: 600), () {
      if (!mounted) return;
      setState(() => _animBan = null);
    });
    _startVetoTimer();
  }

  Future<void> _submitLobbyLink() async {
    if (_matchId == null) return;
    final link = _lobbyLinkController.text.trim();
    if (link.isEmpty) return;
    await _supabase.rpc('match_set_lobby_link', params: {
      'p_match_id': _matchId,
      'p_link': link,
    });
    setState(() => _lobbyLinkSubmitted = true);
  }

  Future<void> _pickAndImportResultScreenshot() async {
    if (_matchId == null) return;
    final file = await _resultImagePicker.pickImage(source: ImageSource.gallery);
    if (file == null) return;

    setState(() {
      _uploadingResult = true;
      _resultImportError = null;
    });

    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    final service = MatchOcrService(recognizer: recognizer);
    try {
      final ocr = await service.parseScreenshot(file.path);
      final merged = _buildMergedPayload(ocr);
      final sideDecisionMargin = (merged['sideDecisionMargin'] as num?)?.toDouble() ?? 0;
      if (sideDecisionMargin < 0.35) {
        throw StateError(
          'Неуверенное сопоставление сторон (margin=${sideDecisionMargin.toStringAsFixed(2)}). '
          'Загрузите более четкий скриншот.',
        );
      }

      final ctScore = merged['ctScore'] as int?;
      final tScore = merged['tScore'] as int?;
      if (!_isScoreValidForImport(ctScore, tScore)) {
        throw StateError('Счет не распознан надежно. Загрузите более четкий скриншот.');
      }

      final payload = merged['payload'] as Map<String, dynamic>;
      if (!_hasReliableRosterCoverage(payload)) {
        throw StateError('Недостаточно надежное распознавание игроков. Загрузите более четкий скриншот.');
      }

      await _supabase.rpc('match_import_result', params: {
        'p_match_id': _matchId,
        'p_ct_score': ctScore,
        'p_t_score': tScore,
        'p_payload': payload,
      });
      if (!mounted) return;
      setState(() {
        _lastImportedImagePath = file.path;
        _lastOcrDebug = payload['_merge_debug'] as Map<String, dynamic>?;
        _lastParsedJson = const JsonEncoder.withIndent('  ').convert(payload);
      });
      await _fetchMatchMeta();
      if (mounted) {
        _showMessage('Результат матча импортирован');
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _resultImportError = 'Ошибка импорта результата: $error';
      });
    } finally {
      await service.dispose();
      if (mounted) {
        setState(() => _uploadingResult = false);
      }
    }
  }

  Map<String, dynamic> _buildMergedPayload(MatchOcrResult ocr) {
    final optionA = _teamSimilarityScore(_ctPlayers, ocr.leftTeam.players) +
        _teamSimilarityScore(_tPlayers, ocr.rightTeam.players);
    final optionB = _teamSimilarityScore(_ctPlayers, ocr.rightTeam.players) +
        _teamSimilarityScore(_tPlayers, ocr.leftTeam.players);

    final swapped = optionB > optionA;
    final sideDecisionMargin = (optionA - optionB).abs();
    final ctOcr = swapped ? ocr.rightTeam.players : ocr.leftTeam.players;
    final tOcr = swapped ? ocr.leftTeam.players : ocr.rightTeam.players;
    final ctScore = swapped ? ocr.rightTeam.score : ocr.leftTeam.score;
    final tScore = swapped ? ocr.leftTeam.score : ocr.rightTeam.score;

    const fallbackAssists = 0;

    final ctDebug = <Map<String, dynamic>>[];
    final tDebug = <Map<String, dynamic>>[];
    final ctTeam = _mergeTeamRosterWithOcr(
      roster: _ctPlayers,
      ocrPlayers: ctOcr,
      fallbackAssists: fallbackAssists,
      debugOutput: ctDebug,
    );
    final tTeam = _mergeTeamRosterWithOcr(
      roster: _tPlayers,
      ocrPlayers: tOcr,
      fallbackAssists: fallbackAssists,
      debugOutput: tDebug,
    );

    return {
      'ctScore': ctScore,
      'tScore': tScore,
      'sideDecisionMargin': sideDecisionMargin,
      'payload': {
        'ct_team': ctTeam,
        't_team': tTeam,
        '_merge_debug': {
          'sideSwapApplied': swapped,
          'sideDecisionMargin': sideDecisionMargin,
          'optionA': optionA,
          'optionB': optionB,
          'ctMatches': ctDebug,
          'tMatches': tDebug,
          'ocrRaw': ocr.toJson(),
        },
      },
    };
  }

  bool _isScoreValidForImport(int? ctScore, int? tScore) {
    if (ctScore == null || tScore == null) return false;
    if (ctScore < 0 || tScore < 0) return false;
    if (ctScore == 0 && tScore == 0) return false;
    if (ctScore > 25 || tScore > 25) return false;
    return true;
  }

  bool _hasReliableRosterCoverage(Map<String, dynamic> payload) {
    bool teamIsReliable(String key) {
      final rows = (payload[key] as List<dynamic>? ?? const []);
      if (rows.isEmpty) return false;
      var matched = 0;
      for (final row in rows) {
        final data = row as Map<String, dynamic>;
        final k = (data['k'] as num?)?.toInt() ?? 0;
        final d = (data['d'] as num?)?.toInt() ?? 0;
        final a = (data['a'] as num?)?.toInt() ?? 0;
        if (k > 0 || d > 0 || a > 0) {
          matched += 1;
        }
      }
      final ratio = matched / rows.length;
      return ratio >= 0.6;
    }

    return teamIsReliable('ct_team') && teamIsReliable('t_team');
  }

  double _teamSimilarityScore(List<MatchPlayer> roster, List<MatchOcrPlayer> ocrPlayers) {
    if (roster.isEmpty || ocrPlayers.isEmpty) return 0;
    final used = <int>{};
    var score = 0.0;
    for (final rosterPlayer in roster) {
      final rosterNorm = _normalizeNameForMatch(rosterPlayer.name);
      var best = 0.0;
      var bestIdx = -1;
      for (var i = 0; i < ocrPlayers.length; i++) {
        if (used.contains(i)) continue;
        final candidateNorm = _normalizeNameForMatch(ocrPlayers[i].nickname);
        final sim = _nameSimilarity(rosterNorm, candidateNorm);
        if (sim > best) {
          best = sim;
          bestIdx = i;
        }
      }
      if (bestIdx >= 0) {
        used.add(bestIdx);
        score += best;
      }
    }
    return score;
  }

  List<Map<String, dynamic>> _mergeTeamRosterWithOcr({
    required List<MatchPlayer> roster,
    required List<MatchOcrPlayer> ocrPlayers,
    required int fallbackAssists,
    required List<Map<String, dynamic>> debugOutput,
  }) {
    final used = <int>{};
    final merged = <Map<String, dynamic>>[];
    final minSimilarity = roster.length <= 1 ? 0.82 : 0.46;

    for (final rosterPlayer in roster) {
      final rosterNorm = _normalizeNameForMatch(rosterPlayer.name);
      var bestIdx = -1;
      var bestSim = 0.0;
      for (var i = 0; i < ocrPlayers.length; i++) {
        if (used.contains(i)) continue;
        final candidateNorm = _normalizeNameForMatch(ocrPlayers[i].nickname);
        final sim = _nameSimilarity(rosterNorm, candidateNorm);
        if (sim > bestSim) {
          bestSim = sim;
          bestIdx = i;
        }
      }

      if (bestIdx >= 0 && bestSim >= minSimilarity) {
        used.add(bestIdx);
        final p = ocrPlayers[bestIdx];
        merged.add({
          'nick': rosterPlayer.name,
          'k': p.stats.kills ?? 0,
          'a': p.stats.assists ?? 0,
          'd': p.stats.deaths ?? 0,
        });
        debugOutput.add({
          'profileName': rosterPlayer.name,
          'ocrName': p.nickname,
          'similarity': bestSim,
          'strategy': 'fuzzy_matched',
        });
      } else {
        merged.add({
          'nick': rosterPlayer.name,
          'k': 0,
          'a': fallbackAssists,
          'd': 0,
        });
        debugOutput.add({
          'profileName': rosterPlayer.name,
          'ocrName': null,
          'similarity': bestSim,
          'strategy': 'fallback_missing_player',
        });
      }
    }

    return merged;
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  void _openJsonDebugModal(String? data) {
    if (data == null || data.isEmpty) return;
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: const Color(0xFF161621),
        insetPadding: const EdgeInsets.all(16),
        child: Container(
          padding: const EdgeInsets.all(16),
          constraints: const BoxConstraints(maxWidth: 900, maxHeight: 700),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'JSON debug v2-debug-columns',
                      style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox.shrink(),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Закрыть'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF101018),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0x1AFFFFFF)),
                  ),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      data,
                      style: const TextStyle(color: Color(0xE6FFFFFF), fontSize: 12, height: 1.4),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _backgroundColor,
      body: SafeArea(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            layoutBuilder: (currentChild, previousChildren) {
              return Stack(
                alignment: Alignment.topLeft,
                children: [
                  ...previousChildren,
                  if (currentChild != null) currentChild,
                ],
              );
            },
            child: _phase == MatchPhase.lobby
                ? _LobbyScreen(
                    region: _region,
                    onPickRegion: _openRegionPicker,
                    mode: _mode,
                    onPickMode: (mode) => setState(() => _mode = mode),
                    onSearch: _startSearch,
                    myUsername: _myUsername,
                    myElo: _myElo,
                    partyMembers: _partyMembers,
                    partyMode: _partyMode,
                    socialLoading: _socialLoading,
                    isPartyLeader: _isPartyLeader,
                    hasParty: _hasParty,
                    allNonLeadersReady: _allNonLeadersReady,
                    incomingCount: _incomingFriendRequests.length + _incomingPartyInvites.length,
                    onInvite: _openFriendsSheet,
                    onOpenIncoming: _openIncomingSheet,
                    onLeaveParty: _leaveParty,
                    onToggleReady: _toggleMyReady,
                  )
                : _phase == MatchPhase.searching
                    ? _SearchingScreen(
                        onCancel: _cancelSearch,
                        mode: _mode,
                        regionName: _region.name,
                        queueCount: _queueCount,
                        totalPlayers: _matchSizeFor(_mode),
                        queueId: _queueId,
                        debugLine: _searchDiagMessage,
                        errorLine: _searchError,
                      )
                    : _phase == MatchPhase.accept
                        ? _AcceptScreen(
                          ctPlayers: _ctPlayers,
                          tPlayers: _tPlayers,
                          timer: _acceptTimer,
                          totalPlayers: _matchSizeFor(_mode),
                          teamSize: _teamSizeFor(_mode),
                          onAccept: _confirmAccept,
                        )
                      : _phase == MatchPhase.acceptFailed
                        ? _AcceptFailedScreen(
                          declinedPlayer: _acceptFailedPlayer,
                          onReturn: _returnToQueueFromFail,
                        )
                      : _phase == MatchPhase.veto
                          ? _VetoScreen(
                              isMyTurn: _isMyTurn,
                              currentTeam: _currentTeam,
                              bans: _bans,
                              remaining: _remainingMaps,
                              animBan: _animBan,
                              timer: _vetoTimer,
                              onBan: _banMap,
                              ctCaptain: _ctPlayers.firstWhere((p) => p.isCaptain, orElse: () => const MatchPlayer(id: '', name: 'CT', avatar: 'C', isCaptain: true, isMe: false, accepted: null)),
                              tCaptain: _tPlayers.firstWhere((p) => p.isCaptain, orElse: () => const MatchPlayer(id: '', name: 'T', avatar: 'T', isCaptain: true, isMe: false, accepted: null)),
                            )
                          : _LobbyLinkScreen(
                              map: _pickedMap ?? _maps.first,
                              ctPlayers: _ctPlayers,
                              tPlayers: _tPlayers,
                              isCtCaptain: _isCaptain && _myTeam == 'ct',
                              canImport: _isCaptain,
                              uploadingResult: _uploadingResult,
                              importError: _resultImportError,
                              submitted: _lobbyLinkSubmitted,
                              opponentLink: _opponentLobbyLink,
                              resultLabel: _lastResultLabel,
                              scoreLabel: _lastScoreLabel,
                              resultWin: _lastResultWin,
                              eloDelta: _lastEloDelta,
                              controller: _lobbyLinkController,
                              onSubmit: _submitLobbyLink,
                              onImportResult: _pickAndImportResultScreenshot,
                              onLeaveMatch: _leaveMatchFromLobbyLink,
                            ),
        ),
      ),
    );
  }

  void _openRegionPicker() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0xBF000000),
      builder: (context) {
        return _RegionPicker(
          regions: _regions,
          selected: _region,
          onSelect: (region) {
            setState(() => _region = region);
            Navigator.of(context).pop();
          },
        );
      },
    );
  }
}

class _RosterRowCandidate {
  const _RosterRowCandidate({
    required this.rosterIndex,
    required this.rowIndex,
    required this.matchScore,
    required this.nameSimilarity,
  });

  final int rosterIndex;
  final int rowIndex;
  final double matchScore;
  final double nameSimilarity;
}

class _AssignmentState {
  const _AssignmentState({
    required this.totalScore,
    required this.matches,
  });

  final double totalScore;
  final Map<int, int> matches;
}

class _LobbyScreen extends StatelessWidget {
  const _LobbyScreen({
    required this.region,
    required this.onPickRegion,
    required this.mode,
    required this.onPickMode,
    required this.onSearch,
    required this.myUsername,
    required this.myElo,
    required this.partyMembers,
    required this.partyMode,
    required this.socialLoading,
    required this.isPartyLeader,
    required this.hasParty,
    required this.allNonLeadersReady,
    required this.incomingCount,
    required this.onInvite,
    required this.onOpenIncoming,
    required this.onLeaveParty,
    required this.onToggleReady,
  });

  final RegionOption region;
  final VoidCallback onPickRegion;
  final MatchMode mode;
  final ValueChanged<MatchMode> onPickMode;
  final VoidCallback onSearch;
  final String myUsername;
  final int myElo;
  final List<PartyMemberVm> partyMembers;
  final String partyMode;
  final bool socialLoading;
  final bool isPartyLeader;
  final bool hasParty;
  final bool allNonLeadersReady;
  final int incomingCount;
  final VoidCallback onInvite;
  final VoidCallback onOpenIncoming;
  final VoidCallback onLeaveParty;
  final ValueChanged<bool> onToggleReady;

  @override
  Widget build(BuildContext context) {
    final teamSize = _teamSizeFor(mode);
    final members = partyMembers.isEmpty
        ? [
            PartyMemberVm(
              userId: '__me__',
              username: myUsername,
              elo: myElo,
              avatar: myUsername.isEmpty ? 'P' : myUsername.characters.first.toUpperCase(),
              ready: true,
              isLeader: true,
              isMe: true,
            ),
          ]
        : partyMembers;
    final me = members.where((m) => m.isMe).toList();
    final myReady = me.isEmpty ? true : me.first.ready;
    final meIsLeader = me.isEmpty ? isPartyLeader : me.first.isLeader;
    final canSearch = members.isNotEmpty;

    return SizedBox.expand(
      child: ListView(
        physics: const ClampingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 50, 20, 100),
        children: [
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('ЛОББИ', style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900)),
              SizedBox(height: 2),
              Text('Настройки матча', style: TextStyle(color: Color(0x59FFFFFF), fontSize: 12)),
            ],
          ),
          const SizedBox(height: 18),
          _SectionLabel(text: 'Регион сервера'),
          const SizedBox(height: 8),
          _RegionCard(region: region, onTap: onPickRegion),
          const SizedBox(height: 18),
          _SectionLabel(text: 'Режим'),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _ModeChip(
                  label: '5v5',
                  active: mode == MatchMode.v5,
                  onTap: () => onPickMode(MatchMode.v5),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ModeChip(
                  label: '3v3',
                  active: mode == MatchMode.v3,
                  onTap: () => onPickMode(MatchMode.v3),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ModeChip(
                  label: '2v2',
                  active: mode == MatchMode.v2,
                  onTap: () => onPickMode(MatchMode.v2),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ModeChip(
                  label: '1v1',
                  active: mode == MatchMode.v1,
                  onTap: () => onPickMode(MatchMode.v1),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          _SectionLabel(text: 'Команда (${members.length}/$teamSize)', action: 'Пригласить', onAction: onInvite),
          const SizedBox(height: 8),
          ...members.map((m) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _LobbyPlayerCard(
                  username: m.username,
                  elo: m.elo,
                  avatar: m.avatar,
                  captain: m.isLeader,
                  ready: m.ready,
                ),
              )),
          const SizedBox(height: 8),
          ...List.generate(max(0, teamSize - members.length), (_) => const _EmptySlotCard()),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: onOpenIncoming,
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0x1FFFFFFF)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: Text(
                    incomingCount > 0 ? 'Входящие ($incomingCount)' : 'Входящие',
                    style: const TextStyle(color: Color(0xCCFFFFFF)),
                  ),
                ),
              ),
              if (!meIsLeader) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: socialLoading ? null : () => onToggleReady(!myReady),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(
                        color: myReady
                            ? const Color(0x554CAF50)
                            : const Color(0x33FFFFFF),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      myReady ? 'Готов ✓' : 'Не готов',
                      style: TextStyle(
                        color: myReady
                            ? const Color(0xFF4CAF50)
                            : const Color(0xCCFFFFFF),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (members.length > 1) ...[
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: onLeaveParty,
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Color(0x33E94560)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Выйти из пати', style: TextStyle(color: _accentColor)),
            ),
          ],
          const SizedBox(height: 18),
          _PrimaryAction(
            label: (!hasParty || isPartyLeader)
                ? 'Найти матч'
                : (myReady ? 'НЕ ГОТОВ' : 'ГОТОВ'),
            onPressed: (!hasParty || isPartyLeader)
                ? ((canSearch && allNonLeadersReady) ? onSearch : () {})
                : (socialLoading ? () {} : () => onToggleReady(!myReady)),
            leadingIcon: (!hasParty || isPartyLeader) ? Icons.bolt : Icons.check,
          ),
        ],
      ),
    );
  }
}

class _SearchingScreen extends StatefulWidget {
  const _SearchingScreen({
    required this.onCancel,
    required this.mode,
    required this.regionName,
    required this.queueCount,
    required this.totalPlayers,
    this.queueId,
    this.debugLine,
    this.errorLine,
  });

  final VoidCallback onCancel;
  final MatchMode mode;
  final String regionName;
  final int queueCount;
  final int totalPlayers;
  final String? queueId;
  final String? debugLine;
  final String? errorLine;

  @override
  State<_SearchingScreen> createState() => _SearchingScreenState();
}

class _SearchingScreenState extends State<_SearchingScreen> with TickerProviderStateMixin {
  late final AnimationController _ringController;
  late final AnimationController _sweepController;
  late final AnimationController _progressController;
  Timer? _secTimer;
  Timer? _dotsTimer;

  int _sec = 0;
  int _dots = 0;

  @override
  void initState() {
    super.initState();
    _ringController = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..repeat();
    _sweepController = AnimationController(vsync: this, duration: const Duration(milliseconds: 2000))..repeat();
    _progressController = AnimationController(vsync: this, duration: const Duration(seconds: 10))..repeat(reverse: true);
    _secTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _sec = (_sec + 1) % 100);
    });
    _dotsTimer = Timer.periodic(const Duration(milliseconds: 400), (_) {
      if (!mounted) return;
      setState(() => _dots = (_dots + 1) % 4);
    });
  }

  @override
  void dispose() {
    _ringController.dispose();
    _sweepController.dispose();
    _progressController.dispose();
    _secTimer?.cancel();
    _dotsTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final totalPlayers = widget.totalPlayers == 0 ? 1 : widget.totalPlayers;
    final displayed = min(widget.queueCount, totalPlayers);
    return Stack(
      children: [
        Positioned.fill(
          child: CustomPaint(
            painter: _GridPainter(color: const Color(0x06E94560)),
          ),
        ),
        Column(
          children: [
            Expanded(
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 240,
                      height: 240,
                      child: AnimatedBuilder(
                        animation: _ringController,
                        builder: (context, child) {
                          return Stack(
                            alignment: Alignment.center,
                            children: [
                              for (var i = 0; i < 3; i++)
                                _PulseRing(
                                  progress: (_ringController.value + i * 0.18) % 1.0,
                                  size: 220 + i * 80,
                                  color: Color.fromRGBO(233, 69, 96, 0.08 - i * 0.02),
                                ),
                              SizedBox(
                                width: 130,
                                height: 130,
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    AnimatedBuilder(
                                      animation: _progressController,
                                      builder: (context, _) {
                                        final pct = Curves.easeInOut.transform(_progressController.value);
                                        final reverse = _progressController.status == AnimationStatus.reverse;
                                        return CustomPaint(
                                          size: const Size(130, 130),
                                          painter: _SearchRingPainter(progress: pct, reverse: reverse),
                                        );
                                      },
                                    ),
                                    AnimatedBuilder(
                                      animation: _sweepController,
                                      builder: (context, _) {
                                        return Transform.rotate(
                                          angle: 2 * pi * _sweepController.value,
                                          child: Align(
                                            alignment: Alignment.topCenter,
                                            child: Container(
                                              width: 2,
                                              height: 65,
                                              decoration: const BoxDecoration(
                                                gradient: LinearGradient(
                                                  begin: Alignment.bottomCenter,
                                                  end: Alignment.topCenter,
                                                  colors: [_accentColor, Color(0x00E94560)],
                                                ),
                                              ),
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                    Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(_sec.toString().padLeft(2, '0'), style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900)),
                                        const SizedBox(height: 2),
                                        const Text('сек', style: TextStyle(color: Color(0x4DFFFFFF), fontSize: 9, letterSpacing: 2)),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text('Поиск матча${'.' * _dots}', style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 6),
                    Text('${_modeLabel(widget.mode)} · Рейтинговый · ${widget.regionName}', style: const TextStyle(color: Color(0x59FFFFFF), fontSize: 13)),
                    const SizedBox(height: 24),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                      decoration: BoxDecoration(
                        color: const Color(0x0AFFFFFF),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0x14FFFFFF)),
                      ),
                      child: Column(
                        children: [
                          const Text('ИГРОКОВ НАЙДЕНО', style: TextStyle(color: Color(0x59FFFFFF), fontSize: 10, letterSpacing: 2, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: List.generate(totalPlayers, (i) {
                              final active = i < displayed;
                              return Container(
                                width: 22,
                                height: 22,
                                margin: EdgeInsets.only(right: i == totalPlayers - 1 ? 0 : 6),
                                decoration: BoxDecoration(
                                  color: active ? const Color(0x33E94560) : const Color(0x0AFFFFFF),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: active ? const Color(0x80E94560) : const Color(0x14FFFFFF)),
                                ),
                                child: active
                                    ? const Icon(Icons.person, size: 12, color: _accentColor)
                                    : const SizedBox.shrink(),
                              );
                            }),
                          ),
                          const SizedBox(height: 8),
                          Text('$displayed / $totalPlayers', style: const TextStyle(color: Color(0x80FFFFFF), fontSize: 13, fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    if ((widget.debugLine ?? '').isNotEmpty)
                      Text(
                        widget.debugLine!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Color(0x8CFFFFFF), fontSize: 10),
                      ),
                    if ((widget.queueId ?? '').isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          'queueId: ${widget.queueId}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Color(0x59FFFFFF), fontSize: 10),
                        ),
                      ),
                    if ((widget.errorLine ?? '').isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          widget.errorLine!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Color(0xFFE94560), fontSize: 10),
                        ),
                      ),
                    const SizedBox(height: 24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: const [
                        _SearchStat(value: '~28мс', label: 'Казахстан'),
                        SizedBox(width: 20),
                        _SearchStat(value: '±50 ELO', label: 'Диапазон'),
                        SizedBox(width: 20),
                        _SearchStat(value: '1,240', label: 'Онлайн'),
                      ],
                    ),
                    const SizedBox(height: 24),
                    OutlinedButton(
                      onPressed: widget.onCancel,
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Color(0x1FFFFFFF)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
                      ),
                      child: const Text('Отмена', style: TextStyle(color: Color(0x73FFFFFF), fontSize: 14)),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _PulseRing extends StatelessWidget {
  const _PulseRing({required this.progress, required this.size, required this.color});

  final double progress;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scale = 0.85 + 0.25 * progress;
    final opacity = 0.6 * (1 - progress);
    return Opacity(
      opacity: opacity,
      child: Transform.scale(
        scale: scale,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: color, width: 1),
          ),
        ),
      ),
    );
  }
}

class _SearchRingPainter extends CustomPainter {
  const _SearchRingPainter({required this.progress, required this.reverse});

  final double progress;
  final bool reverse;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 7;
    final baseAngle = -pi / 2;
    final base = Paint()
      ..color = const Color(0x0DFFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final ring = Paint()
      ..color = _accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, radius, base);
    final sweep = 2 * pi * progress;
    final startAngle = reverse ? baseAngle - sweep : baseAngle;
    canvas.drawArc(Rect.fromCircle(center: center, radius: radius), startAngle, sweep, false, ring);
    final mid1 = Paint()
      ..color = const Color(0x1AE94560)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final mid2 = Paint()
      ..color = const Color(0x0FE94560)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawCircle(center, radius - 14, mid1);
    canvas.drawCircle(center, radius - 30, mid2);
  }

  @override
  bool shouldRepaint(covariant _SearchRingPainter oldDelegate) => oldDelegate.progress != progress;
}

class _SearchStat extends StatelessWidget {
  const _SearchStat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(value, style: const TextStyle(color: _accentColor, fontSize: 14, fontWeight: FontWeight.w900)),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(color: Color(0x59FFFFFF), fontSize: 10)),
      ],
    );
  }
}

class _AcceptScreen extends StatelessWidget {
  const _AcceptScreen({
    required this.ctPlayers,
    required this.tPlayers,
    required this.timer,
    required this.totalPlayers,
    required this.teamSize,
    required this.onAccept,
  });

  final List<MatchPlayer> ctPlayers;
  final List<MatchPlayer> tPlayers;
  final int timer;
  final int totalPlayers;
  final int teamSize;
  final VoidCallback onAccept;

  @override
  Widget build(BuildContext context) {
    final acceptedCount = [...ctPlayers, ...tPlayers].where((p) => p.accepted == true).length;
    final me = [...ctPlayers, ...tPlayers].where((p) => p.isMe).toList();
    final iAccepted = me.isNotEmpty && me.first.accepted == true;
    return Stack(
      children: [
        Positioned.fill(
          child: CustomPaint(
            painter: _GridPainter(color: const Color(0x08E94560)),
          ),
        ),
        Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _TimerRing(timer: timer, total: 20),
            const SizedBox(height: 16),
            const Text('Матч найден!', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
            const SizedBox(height: 6),
            Text('$acceptedCount / $totalPlayers подтвердили', style: const TextStyle(color: Color(0x66FFFFFF), fontSize: 13)),
            const SizedBox(height: 24),
            _PlayerGrid(label: '— CT —', color: const Color(0xFF64A0FF), players: ctPlayers, totalSlots: teamSize),
            const SizedBox(height: 12),
            _PlayerGrid(label: '— T —', color: const Color(0xFFFFA032), players: tPlayers, totalSlots: teamSize),
            const SizedBox(height: 24),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: iAccepted
                  ? Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0x144CAF50),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0x404CAF50)),
                      ),
                      child: const Text('✓ Ты принял · Ждём остальных...', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF4CAF50), fontSize: 14, fontWeight: FontWeight.w700)),
                    )
                  : _PrimaryAction(label: '✓ Принять матч', color: const Color(0xFF4CAF50), onPressed: onAccept),
            ),
          ],
        ),
      ],
    );
  }
}

class _AcceptFailedScreen extends StatelessWidget {
  const _AcceptFailedScreen({required this.declinedPlayer, required this.onReturn});

  final MatchPlayer? declinedPlayer;
  final VoidCallback onReturn;

  @override
  Widget build(BuildContext context) {
    final player = declinedPlayer ?? const MatchPlayer(id: '', name: 'Игрок', avatar: '?', isCaptain: false, isMe: false, accepted: null);
    return Stack(
      children: [
        Positioned.fill(
          child: CustomPaint(
            painter: _GridPainter(color: const Color(0x06E94560)),
          ),
        ),
        Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: const Color(0x19E94560),
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0x4DE94560), width: 2),
                  ),
                  child: const Icon(Icons.close, color: _accentColor, size: 36),
                ),
                const SizedBox(height: 20),
                const Text('Матч отменён', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
                const SizedBox(height: 6),
                const Text('Не все игроки подтвердили участие', style: TextStyle(color: Color(0x73FFFFFF), fontSize: 14)),
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0x12E94560),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0x33E94560)),
                  ),
                  child: Row(
                    children: [
                      Opacity(
                        opacity: 0.45,
                        child: _Avatar(letter: player.avatar, size: 40, color: _accentColor, captain: player.isCaptain),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(player.name, style: const TextStyle(color: Color(0x80FFFFFF), fontSize: 14, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 2),
                            const Text('Не ответил за 20 сек', style: TextStyle(color: Color(0xB3E94560), fontSize: 12)),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0x19E94560),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0x33E94560)),
                        ),
                        child: const Text('-5 мин бан', style: TextStyle(color: _accentColor, fontSize: 11, fontWeight: FontWeight.w700)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF111111),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0x1AFFFFFF)),
                  ),
                  child: Column(
                    children: const [
                      _AcceptInfoRow(label: 'Игрок наказан', value: 'Бан поиска на 5 минут'),
                      _AcceptInfoRow(label: 'Остальные игроки', value: 'Возвращены в очередь'),
                      _AcceptInfoRow(label: 'Твой ELO', value: 'Не изменился'),
                      _AcceptInfoRow(label: 'Следующий матч', value: 'Найдём быстрее (~30 сек)'),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                _PrimaryAction(label: 'Вернуться в очередь', onPressed: onReturn),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _AcceptInfoRow extends StatelessWidget {
  const _AcceptInfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Color(0x59FFFFFF), fontSize: 12)),
          Text(value, style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _VetoScreen extends StatelessWidget {
  const _VetoScreen({
    required this.isMyTurn,
    required this.currentTeam,
    required this.bans,
    required this.remaining,
    required this.animBan,
    required this.timer,
    required this.onBan,
    required this.ctCaptain,
    required this.tCaptain,
  });

  final bool isMyTurn;
  final String? currentTeam;
  final List<MatchBan> bans;
  final List<String> remaining;
  final String? animBan;
  final int timer;
  final void Function(String) onBan;
  final MatchPlayer ctCaptain;
  final MatchPlayer tCaptain;

  @override
  Widget build(BuildContext context) {
    final timerPct = timer / 25;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 48, 20, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Вето карт', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
              const SizedBox(height: 2),
              Text('${bans.length} / 6 банов · 1 карта останется', style: const TextStyle(color: Color(0x59FFFFFF), fontSize: 12)),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Expanded(
                child: _CaptainCard(player: ctCaptain, active: currentTeam == 'ct', color: const Color(0xFF64A0FF), label: 'CT · Капитан'),
              ),
              const SizedBox(width: 12),
              Column(
                children: [
                  _SmallTimerRing(timer: timer, progress: timerPct),
                  const SizedBox(height: 4),
                  Text(
                    currentTeam == 'ct' ? 'CT банит' : 'T банит',
                    style: const TextStyle(color: Color(0x40FFFFFF), fontSize: 8, letterSpacing: 0.5),
                  ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _CaptainCard(player: tCaptain, active: currentTeam == 't', color: const Color(0xFFFFA032), label: 'T · Капитан', reverse: true),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: _BanProgress(bans: bans, activeIndex: bans.length),
        ),
        const SizedBox(height: 10),
        if (bans.length < _banOrder.length)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 14),
              decoration: BoxDecoration(
                color: isMyTurn ? const Color(0x14E94560) : const Color(0x0DFFFFFF),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: isMyTurn ? const Color(0x40E94560) : const Color(0x1AFFFFFF)),
              ),
              child: Text(
                isMyTurn ? '⚡ Твой ход — выбери карту для бана' : 'Ожидание бана ${currentTeam == 'ct' ? 'CT' : 'T'} капитана...',
                textAlign: TextAlign.center,
                style: TextStyle(color: isMyTurn ? _accentColor : const Color(0x66FFFFFF), fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        if (bans.length < _banOrder.length) const SizedBox(height: 10),
        Expanded(
          child: GridView.count(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            crossAxisCount: 2,
            mainAxisSpacing: 9,
            crossAxisSpacing: 9,
            childAspectRatio: 1.55,
            children: _maps.map((map) {
              final banned = bans.firstWhere((b) => b.mapId == map.id, orElse: () => const MatchBan(mapId: '', team: '', auto: false));
              final isBanned = banned.mapId.isNotEmpty;
              final isLast = remaining.length == 1 && remaining.first == map.id && bans.length == 6;
              final isBanning = animBan == map.id;
              final canBan = isMyTurn && remaining.contains(map.id) && !isBanned;
              return InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: canBan ? () => onBan(map.id) : null,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  decoration: BoxDecoration(
                    color: isLast
                        ? const Color(0x144CAF50)
                        : isBanned
                            ? const Color(0x0DFFFFFF)
                            : map.bg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isLast
                          ? const Color(0xFF4CAF50)
                          : isBanned
                              ? const Color(0x1AFFFFFF)
                              : canBan
                                  ? map.accent.withOpacity(0.27)
                                  : const Color(0x1AFFFFFF),
                      width: isLast ? 2 : 1,
                    ),
                  ),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [map.accent.withOpacity(0.14), Colors.transparent],
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(13),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(width: 24, height: 3, decoration: BoxDecoration(color: isBanned ? const Color(0x26FFFFFF) : map.accent, borderRadius: BorderRadius.circular(2))),
                            const SizedBox(height: 8),
                            Text(map.name, style: TextStyle(color: isBanned ? const Color(0x40FFFFFF) : isLast ? const Color(0xFF4CAF50) : Colors.white, fontSize: 14, fontWeight: FontWeight.w800)),
                            if (isLast)
                              const Text('ИГРАЕМ ✓', style: TextStyle(color: Color(0xFF4CAF50), fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 1)),
                            if (canBan)
                              Text('нажать → забанить', style: TextStyle(color: map.accent, fontSize: 9, fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                      if (isBanned)
                        AnimatedOpacity(
                          duration: const Duration(milliseconds: 200),
                          opacity: isBanning ? 0.7 : 1,
                          child: AnimatedScale(
                            duration: const Duration(milliseconds: 200),
                            scale: isBanning ? 1.06 : 1,
                            child: Container(
                              decoration: BoxDecoration(
                                color: const Color(0x8C000000),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.close, color: banned.team == 'ct' ? const Color(0xFF64A0FF) : const Color(0xFFFFA032), size: 26),
                                    const SizedBox(height: 4),
                                    Text('${banned.team.toUpperCase()} БАН${banned.auto ? ' ·авто' : ''}',
                                        style: TextStyle(color: banned.team == 'ct' ? const Color(0xB364A0FF) : const Color(0xB3FFA032), fontSize: 8, fontWeight: FontWeight.w700, letterSpacing: 1)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }
}

class _LobbyLinkScreen extends StatelessWidget {
  const _LobbyLinkScreen({
    required this.map,
    required this.ctPlayers,
    required this.tPlayers,
    required this.isCtCaptain,
    required this.canImport,
    required this.uploadingResult,
    required this.importError,
    required this.submitted,
    required this.opponentLink,
    required this.resultLabel,
    required this.scoreLabel,
    required this.resultWin,
    required this.eloDelta,
    required this.controller,
    required this.onSubmit,
    required this.onImportResult,
    required this.onLeaveMatch,
  });

  final MapOption map;
  final List<MatchPlayer> ctPlayers;
  final List<MatchPlayer> tPlayers;
  final bool isCtCaptain;
  final bool canImport;
  final bool uploadingResult;
  final String? importError;
  final bool submitted;
  final String? opponentLink;
  final String? resultLabel;
  final String? scoreLabel;
  final bool? resultWin;
  final int? eloDelta;
  final TextEditingController controller;
  final VoidCallback onSubmit;
  final VoidCallback onImportResult;
  final VoidCallback onLeaveMatch;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(20, 48, 20, 16),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [map.bg, _backgroundColor], begin: Alignment.topLeft, end: Alignment.bottomRight),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(width: 4, height: 20, decoration: BoxDecoration(color: map.accent, borderRadius: BorderRadius.circular(2))),
                  const SizedBox(width: 10),
                  const Text('Карта выбрана', style: TextStyle(color: Color(0x59FFFFFF), fontSize: 10, letterSpacing: 2)),
                ],
              ),
              const SizedBox(height: 6),
              Text(map.name, style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w900)),
              const SizedBox(height: 6),
              Row(
                children: [
                  _Pill(label: 'Вето завершено', color: const Color(0xFF4CAF50)),
                  const SizedBox(width: 8),
                  _Pill(label: map.name, color: map.accent),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            children: [
              Row(
                children: [
                  Expanded(child: _TeamCard(label: 'CT Side', color: const Color(0xFF64A0FF), players: ctPlayers)),
                  const SizedBox(width: 10),
                  Expanded(child: _TeamCard(label: 'T Side', color: const Color(0xFFFFA032), players: tPlayers)),
                ],
              ),
              if (resultLabel != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: const Color(0x0FFFFFFF),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0x1AFFFFFF)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: (resultWin == null
                                  ? const Color(0xFF9E9E9E)
                                  : resultWin == true
                                      ? const Color(0xFF4CAF50)
                                      : _accentColor)
                              .withOpacity(0.16),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: resultWin == null
                                ? const Color(0x809E9E9E)
                                : resultWin == true
                                    ? const Color(0x804CAF50)
                                    : const Color(0x80E94560),
                          ),
                        ),
                        child: Text(
                          resultLabel!.toUpperCase(),
                          style: TextStyle(
                            color: resultWin == null
                                ? const Color(0xFF9E9E9E)
                                : resultWin == true
                                    ? const Color(0xFF4CAF50)
                                    : _accentColor,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          scoreLabel ?? '',
                          style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ),
                      if (eloDelta != null)
                        Text(
                          '${eloDelta! >= 0 ? '+' : ''}$eloDelta ELO',
                          style: TextStyle(
                            color: eloDelta! >= 0 ? const Color(0xFF4CAF50) : _accentColor,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 20),
              if (isCtCaptain)
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: controller,
                  builder: (context, value, child) {
                    return _CaptainLobbyLinkCard(
                      controller: controller,
                      submitted: submitted,
                      onSubmit: onSubmit,
                      canSubmit: value.text.trim().isNotEmpty,
                    );
                  },
                )
              else
                _PlayerLobbyLinkCard(opponentLink: opponentLink, captain: ctPlayers.firstWhere((p) => p.isCaptain, orElse: () => const MatchPlayer(id: '', name: 'Captain', avatar: 'C', isCaptain: true, isMe: false, accepted: null))),
              if (canImport) ...[
                const SizedBox(height: 16),
                _ResultImportCard(
                  loading: uploadingResult,
                  error: importError,
                  onImport: onImportResult,
                ),
              ],
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: onLeaveMatch,
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Color(0x33E94560)),
                  foregroundColor: const Color(0xFFE94560),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                icon: const Icon(Icons.logout, size: 16),
                label: const Text(
                  'Выйти из матча',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SecondaryAction extends StatelessWidget {
  const _SecondaryAction({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        side: const BorderSide(color: Color(0x334CAF50)),
        foregroundColor: const Color(0xFF4CAF50),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
    );
  }
}

class _RegionCard extends StatelessWidget {
  const _RegionCard({required this.region, required this.onTap});

  final RegionOption region;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: const Color(0xFF111111),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0x1AFFFFFF)),
        ),
        child: Row(
          children: [
            Text(region.flag, style: const TextStyle(fontSize: 28)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(region.name, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.chevron_right, color: Color(0x59FFFFFF), size: 18),
          ],
        ),
      ),
    );
  }
}

class _RegionPicker extends StatelessWidget {
  const _RegionPicker({
    required this.regions,
    required this.selected,
    required this.onSelect,
  });

  final List<RegionOption> regions;
  final RegionOption selected;
  final ValueChanged<RegionOption> onSelect;

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.of(context).size.height * 0.75;
    return SafeArea(
      top: false,
      child: Container(
        constraints: BoxConstraints(maxHeight: maxHeight, minHeight: 320),
        decoration: const BoxDecoration(
          color: Color(0xFF0E0E1A),
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 12),
            Container(width: 40, height: 4, decoration: BoxDecoration(color: const Color(0x26FFFFFF), borderRadius: BorderRadius.circular(2))),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      Text('Выбор региона', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
                      SizedBox(height: 2),
                      Text('Отсортировано по алфавиту', style: TextStyle(color: Color(0x59FFFFFF), fontSize: 12)),
                    ],
                  ),
                  InkWell(
                    onTap: () => Navigator.of(context).pop(),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(color: const Color(0x0FFFFFFF), borderRadius: BorderRadius.circular(10)),
                      child: const Icon(Icons.close, color: Color(0x80FFFFFF), size: 16),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(0, 8, 0, 32),
                itemCount: regions.length,
                itemBuilder: (context, index) {
                  final region = regions[index];
                  final selected = region.id == this.selected.id;
                  return InkWell(
                    onTap: () => onSelect(region),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                      decoration: BoxDecoration(
                        color: selected ? const Color(0x14E94560) : Colors.transparent,
                        border: Border(
                          bottom: BorderSide(color: index < regions.length - 1 ? const Color(0x0DFFFFFF) : Colors.transparent),
                        ),
                      ),
                      child: Row(
                        children: [
                          SizedBox(width: 32, child: Text(region.flag, textAlign: TextAlign.center, style: const TextStyle(fontSize: 26))),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(region.name, style: TextStyle(color: selected ? Colors.white : const Color(0xBFFFFFFF), fontSize: 15, fontWeight: selected ? FontWeight.w800 : FontWeight.w500)),
                              ],
                            ),
                          ),
                          if (selected)
                            Container(
                              width: 22,
                              height: 22,
                              margin: const EdgeInsets.only(left: 10),
                              decoration: const BoxDecoration(color: _accentColor, shape: BoxShape.circle),
                              child: const Icon(Icons.check, color: Colors.white, size: 14),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.text, this.action, this.onAction});

  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          text.toUpperCase(),
          style: const TextStyle(
            color: Color(0x61FFFFFF),
            fontSize: 10,
            letterSpacing: 2,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (action != null)
          GestureDetector(
            onTap: onAction,
            child: Text(
              action!.toUpperCase(),
              style: TextStyle(
                color: onAction == null ? const Color(0x4DFFFFFF) : _accentColor,
                fontSize: 10,
                letterSpacing: 1,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
      ],
    );
  }
}

class _ModeChip extends StatelessWidget {
  const _ModeChip({required this.label, required this.active, this.onTap, this.disabled = false});

  final String label;
  final bool active;
  final VoidCallback? onTap;
  final bool disabled;

  @override
  Widget build(BuildContext context) {
    final isEnabled = !disabled && onTap != null;
    return InkWell(
      onTap: isEnabled ? onTap : null,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: active ? const LinearGradient(colors: [_accentColor, _accentDark]) : null,
          color: active ? null : const Color(0xFF111111),
          border: active ? null : Border.all(color: const Color(0x14FFFFFF)),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              color: active
                  ? Colors.white
                  : disabled
                      ? const Color(0x40FFFFFF)
                      : const Color(0x66FFFFFF),
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _LobbyPlayerCard extends StatelessWidget {
  const _LobbyPlayerCard({
    required this.username,
    required this.elo,
    this.avatar,
    this.captain = false,
    this.ready = true,
  });

  final String username;
  final int elo;
  final String? avatar;
  final bool captain;
  final bool ready;

  @override
  Widget build(BuildContext context) {
    final avatarLetter = (avatar ?? '').trim().isNotEmpty
        ? avatar!.trim().characters.first.toUpperCase()
        : username.trim().isEmpty
            ? 'P'
            : username.trim().characters.first.toUpperCase();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF111111),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x33E94560)),
      ),
      child: Row(
        children: [
          _Avatar(letter: avatarLetter, size: 38, color: _accentColor, captain: captain),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  username,
                  style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text('$elo ELO', style: const TextStyle(color: Color(0x4DFFFFFF), fontSize: 11)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (captain)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0x14E94560),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0x55E94560)),
                  ),
                  child: const Text(
                    'КАПИТАН',
                    style: TextStyle(
                      color: _accentColor,
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
              const SizedBox(height: 6),
              Text(
                ready ? 'READY' : 'WAIT',
                style: TextStyle(
                  color: ready ? const Color(0xFF4CAF50) : const Color(0xFFFFA032),
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EmptySlotCard extends StatelessWidget {
  const _EmptySlotCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(
        color: const Color(0x05000000),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x12FFFFFF), width: 1),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(color: const Color(0x14E94560), borderRadius: BorderRadius.circular(8)),
            child: const Icon(Icons.add, color: _accentColor, size: 14),
          ),
          const SizedBox(width: 8),
          const Text('Пустой слот', style: TextStyle(color: Color(0x59FFFFFF), fontSize: 12)),
        ],
      ),
    );
  }
}

class _PrimaryAction extends StatelessWidget {
  const _PrimaryAction({required this.label, required this.onPressed, this.color, this.leadingIcon});

  final String label;
  final VoidCallback onPressed;
  final Color? color;
  final IconData? leadingIcon;

  @override
  Widget build(BuildContext context) {
    final baseColor = color ?? _accentColor;
    final gradient = baseColor == const Color(0xFF4CAF50)
        ? const LinearGradient(colors: [Color(0xFF4CAF50), Color(0xFF2E7D32)])
        : const LinearGradient(colors: [_accentColor, _accentDark]);
    final shadowColor = baseColor == const Color(0xFF4CAF50) ? const Color(0x664CAF50) : const Color(0x66E94560);
    final displayLabel = label == 'Найти матч' ? label.toUpperCase() : label;
    final letterSpacing = label == 'Найти матч' ? 1.6 : (baseColor == const Color(0xFF4CAF50) ? 0.5 : 0.0);
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(16),
      child: Ink(
        padding: const EdgeInsets.symmetric(vertical: 18),
        decoration: BoxDecoration(
          gradient: gradient,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [BoxShadow(color: shadowColor, blurRadius: 32, offset: const Offset(0, 8))],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (leadingIcon != null) Icon(leadingIcon, size: 20, color: Colors.white),
            if (leadingIcon != null) const SizedBox(width: 10),
            Text(
              displayLabel,
              textScaler: TextScaler.noScaling,
              strutStyle: const StrutStyle(forceStrutHeight: true, height: 1.0, leading: 0),
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w900,
                letterSpacing: letterSpacing,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GhostButton extends StatelessWidget {
  const _GhostButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        side: const BorderSide(color: Color(0x33FFFFFF)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      child: Text(label, style: const TextStyle(color: Color(0xCCFFFFFF))),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.letter, required this.size, required this.color, this.captain = false});

  final String letter;
  final double size;
  final Color color;
  final bool captain;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(size * 0.27),
            gradient: LinearGradient(colors: [color.withOpacity(0.8), color.withOpacity(0.4)]),
            border: Border.all(color: color.withOpacity(0.27), width: 2),
          ),
          child: Center(
            child: Text(letter, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: size * 0.38)),
          ),
        ),
        if (captain)
          Positioned(
            top: -4,
            right: -4,
            child: Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(color: const Color(0xFFFFD700), shape: BoxShape.circle, border: Border.all(color: _backgroundColor, width: 1.5)),
              child: const Center(child: Text('C', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700))),
            ),
          ),
      ],
    );
  }
}

class _TimerRing extends StatelessWidget {
  const _TimerRing({required this.timer, required this.total});

  final int timer;
  final int total;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 100,
      height: 100,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: const Size(100, 100),
            painter: _RingPainter(progress: timer / total),
          ),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('$timer', style: TextStyle(color: timer <= 5 ? _accentColor : Colors.white, fontSize: 28, fontWeight: FontWeight.w900)),
              const Text('сек', style: TextStyle(color: Color(0x4DFFFFFF), fontSize: 9, letterSpacing: 1)),
            ],
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 6;
    final basePaint = Paint()
      ..color = const Color(0x14FFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5;
    final ringPaint = Paint()
      ..color = _accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, radius, basePaint);
    final sweep = 2 * pi * progress;
    canvas.drawArc(Rect.fromCircle(center: center, radius: radius), -pi / 2, sweep, false, ringPaint);
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) => oldDelegate.progress != progress;
}

class _SmallTimerRing extends StatelessWidget {
  const _SmallTimerRing({required this.timer, required this.progress});

  final int timer;
  final double progress;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 44,
      height: 44,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(size: const Size(44, 44), painter: _SmallRingPainter(progress: progress, danger: timer <= 5)),
          Text('$timer', style: TextStyle(color: timer <= 5 ? _accentColor : const Color(0xFFFFD700), fontSize: 13, fontWeight: FontWeight.w900)),
        ],
      ),
    );
  }
}

class _SmallRingPainter extends CustomPainter {
  _SmallRingPainter({required this.progress, required this.danger});

  final double progress;
  final bool danger;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 4;
    final basePaint = Paint()
      ..color = const Color(0x14FFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    final ringPaint = Paint()
      ..color = danger ? _accentColor : const Color(0xFFFFD700)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, radius, basePaint);
    canvas.drawArc(Rect.fromCircle(center: center, radius: radius), -pi / 2, 2 * pi * progress, false, ringPaint);
  }

  @override
  bool shouldRepaint(covariant _SmallRingPainter oldDelegate) => oldDelegate.progress != progress || oldDelegate.danger != danger;
}

class _PlayerGrid extends StatelessWidget {
  const _PlayerGrid({required this.label, required this.color, required this.players, required this.totalSlots});

  final String label;
  final Color color;
  final List<MatchPlayer> players;
  final int totalSlots;

  @override
  Widget build(BuildContext context) {
    final items = List.generate(totalSlots, (index) => index < players.length ? players[index] : null);
    return Column(
      children: [
        Text(label, style: const TextStyle(color: Color(0x4DFFFFFF), fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 2)),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(items.length, (index) {
            final p = items[index];
            final accepted = p?.accepted;
            final bg = accepted == true
                ? const Color(0x264CAF50)
                : accepted == false
                    ? const Color(0x26E94560)
                    : const Color(0x0DFFFFFF);
            final border = accepted == true
                ? const Color(0x804CAF50)
                : accepted == false
                    ? const Color(0x80E94560)
                    : const Color(0x1AFFFFFF);
            final shortName = p == null
                ? ''
                : p.name.length > 7
                    ? p.name.substring(0, 7)
                    : p.name;
            return Padding(
              padding: EdgeInsets.only(right: index == items.length - 1 ? 0 : 8),
              child: Column(
                children: [
                  Stack(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: bg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: border, width: 2),
                        ),
                        child: Center(
                          child: Text(p?.avatar ?? '', style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
                        ),
                      ),
                      if (p?.isCaptain == true)
                        Positioned(
                          top: -5,
                          right: -5,
                          child: Container(
                            width: 14,
                            height: 14,
                            decoration: BoxDecoration(color: const Color(0xFFFFD700), shape: BoxShape.circle, border: Border.all(color: _backgroundColor, width: 1.5)),
                            child: const Center(child: Text('C', style: TextStyle(fontSize: 8, fontWeight: FontWeight.w900))),
                          ),
                        ),
                      if (accepted == true)
                        Positioned.fill(
                          child: Container(
                            decoration: BoxDecoration(color: const Color(0x334CAF50), borderRadius: BorderRadius.circular(10)),
                            child: const Center(
                              child: Icon(Icons.check, color: Color(0xFF4CAF50), size: 16),
                            ),
                          ),
                        ),
                      if (accepted == false)
                        Positioned.fill(
                          child: Container(
                            decoration: BoxDecoration(color: const Color(0x33E94560), borderRadius: BorderRadius.circular(10)),
                            child: const Center(
                              child: Icon(Icons.close, color: _accentColor, size: 16),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    width: 46,
                    child: Text(shortName, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(color: Color(0x4DFFFFFF), fontSize: 8)),
                  ),
                ],
              ),
            );
          }),
        ),
      ],
    );
  }
}

class _CaptainCard extends StatelessWidget {
  const _CaptainCard({
    required this.player,
    required this.active,
    required this.color,
    required this.label,
    this.reverse = false,
  });

  final MatchPlayer player;
  final bool active;
  final Color color;
  final String label;
  final bool reverse;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: active ? color.withOpacity(0.12) : const Color(0x0DFFFFFF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: active ? color.withOpacity(0.4) : const Color(0x1AFFFFFF)),
      ),
      child: Row(
        mainAxisAlignment: reverse ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: [
          if (!reverse) _Avatar(letter: player.avatar, size: 36, color: color, captain: true),
          if (!reverse) const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: reverse ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                Text(player.name, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700), overflow: TextOverflow.ellipsis),
                Text(label, style: TextStyle(color: color.withOpacity(0.6), fontSize: 9)),
              ],
            ),
          ),
          if (active && !reverse) const SizedBox(width: 8),
          if (active && !reverse) const _PulseDot(),
          if (reverse) const SizedBox(width: 10),
          if (reverse) _Avatar(letter: player.avatar, size: 36, color: color, captain: true),
          if (active && reverse) const SizedBox(width: 8),
          if (active && reverse) const _PulseDot(),
        ],
      ),
    );
  }
}

class _BanProgress extends StatelessWidget {
  const _BanProgress({required this.bans, required this.activeIndex});

  final List<MatchBan> bans;
  final int activeIndex;

  @override
  Widget build(BuildContext context) {
    final slotBans = List<MatchBan?>.filled(_banOrder.length, null);
    for (var i = 0; i < bans.length && i < _banOrder.length; i++) {
      slotBans[i] = bans[i];
    }
    return Row(
      children: List.generate(_banOrder.length, (index) {
        final team = _banOrder[index];
        final done = index < bans.length;
        final active = index == activeIndex && activeIndex < _banOrder.length;
        final ban = slotBans[index];
        final mapName = ban != null
            ? _maps.firstWhere((m) => m.id == ban.mapId, orElse: () => _maps.first).name
            : null;
        return Expanded(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 3),
            child: Column(
              children: [
                Container(
                  height: 26,
                  decoration: BoxDecoration(
                    color: active
                        ? const Color(0x26E94560)
                        : done
                            ? team == 'ct'
                                ? const Color(0x1F64A0FF)
                                : const Color(0x1FFFA032)
                            : const Color(0x0DFFFFFF),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: active
                          ? const Color(0x66E94560)
                          : done
                              ? team == 'ct'
                                  ? const Color(0x4064A0FF)
                                  : const Color(0x40FFA032)
                              : const Color(0x1AFFFFFF),
                    ),
                  ),
                  child: Center(
                    child: done
                        ? Text(mapName!.substring(0, min(5, mapName.length)), style: TextStyle(color: team == 'ct' ? const Color(0xB364A0FF) : const Color(0xB3FFA032), fontSize: 8, fontWeight: FontWeight.w700, letterSpacing: 0.3))
                        : active
                            ? const _PulseBar()
                            : Container(width: 14, height: 3, decoration: BoxDecoration(color: const Color(0x26FFFFFF), borderRadius: BorderRadius.circular(2))),
                  ),
                ),
                const SizedBox(height: 4),
                Text(team.toUpperCase(), style: TextStyle(color: team == 'ct' ? const Color(0x8064A0FF) : const Color(0x80FFA032), fontSize: 8, letterSpacing: 0.3)),
              ],
            ),
          ),
        );
      }),
    );
  }
}

class _TeamCard extends StatelessWidget {
  const _TeamCard({required this.label, required this.color, required this.players});

  final String label;
  final Color color;
  final List<MatchPlayer> players;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: color.withOpacity(0.08), borderRadius: BorderRadius.circular(14), border: Border.all(color: color.withOpacity(0.15))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label.toUpperCase(), style: TextStyle(color: color.withOpacity(0.8), fontSize: 9, fontWeight: FontWeight.w700, letterSpacing: 2)),
          const SizedBox(height: 10),
          ...players.map((p) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(color: color.withOpacity(0.15), borderRadius: BorderRadius.circular(6)),
                      child: Center(child: Text(p.avatar, style: TextStyle(color: color.withOpacity(0.8), fontSize: 9, fontWeight: FontWeight.w800))),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text(p.name, style: TextStyle(color: p.isMe ? Colors.white : const Color(0x8FFFFFFF), fontSize: 10, fontWeight: p.isMe ? FontWeight.w700 : FontWeight.w400), overflow: TextOverflow.ellipsis)),
                    if (p.isCaptain) const Text('CAP', style: TextStyle(color: Color(0xFFFFD700), fontSize: 8, fontWeight: FontWeight.w700)),
                  ],
                ),
              )),
        ],
      ),
    );
  }
}

class _PulseDot extends StatefulWidget {
  const _PulseDot();

  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000))..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final scale = 1 - (_controller.value * 0.3);
        final opacity = 1 - (_controller.value * 0.5);
        return Opacity(
          opacity: opacity,
          child: Transform.scale(
            scale: scale,
            child: child,
          ),
        );
      },
      child: Container(width: 8, height: 8, decoration: const BoxDecoration(color: _accentColor, shape: BoxShape.circle)),
    );
  }
}

class _PulseBar extends StatefulWidget {
  const _PulseBar();

  @override
  State<_PulseBar> createState() => _PulseBarState();
}

class _PulseBarState extends State<_PulseBar> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 800))..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final width = 10 + (_controller.value * 8);
        final opacity = 0.4 + (_controller.value * 0.6);
        return Opacity(
          opacity: opacity,
          child: Container(width: width, height: 3, decoration: BoxDecoration(color: _accentColor, borderRadius: BorderRadius.circular(2))),
        );
      },
    );
  }
}


class _CaptainLobbyLinkCard extends StatelessWidget {
  const _CaptainLobbyLinkCard({required this.controller, required this.submitted, required this.onSubmit, required this.canSubmit});

  final TextEditingController controller;
  final bool submitted;
  final VoidCallback onSubmit;
  final bool canSubmit;

  @override
  Widget build(BuildContext context) {
    if (submitted) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: const Color(0x144CAF50), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0x404CAF50))),
        child: Column(
          children: const [
            Text('✅', style: TextStyle(fontSize: 28)),
            SizedBox(height: 8),
            Text('Ссылка отправлена!', style: TextStyle(color: Color(0xFF4CAF50), fontSize: 15, fontWeight: FontWeight.w800)),
            SizedBox(height: 4),
            Text('Все игроки получили уведомление', style: TextStyle(color: Color(0x66FFFFFF), fontSize: 12)),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: const Color(0x12E94560), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0x2EE94560))),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              Text('Ты капитан CT — создай лобби', style: TextStyle(color: _accentColor, fontSize: 13, fontWeight: FontWeight.w800)),
              SizedBox(height: 6),
              Text('Создай лобби в Standoff 2, скопируй ссылку-приглашение и вставь сюда. Все 10 игроков получат её.',
                  style: TextStyle(color: Color(0x66FFFFFF), fontSize: 12, height: 1.5)),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const Text('Ссылка или код лобби', style: TextStyle(color: Color(0x59FFFFFF), fontSize: 10, letterSpacing: 1.5)),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          style: const TextStyle(color: Colors.white, fontSize: 14, fontFamily: 'monospace'),
          decoration: InputDecoration(
            hintText: 'standoff2://lobby/xxxxxxxx',
            hintStyle: const TextStyle(color: Color(0x66FFFFFF)),
            filled: true,
            fillColor: const Color(0xFF111111),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0x26FFFFFF))),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0x26FFFFFF))),
          ),
        ),
        const SizedBox(height: 12),
        Opacity(
          opacity: canSubmit ? 1 : 0.55,
          child: IgnorePointer(
            ignoring: !canSubmit,
            child: _PrimaryAction(label: 'Отправить ссылку всем игрокам', onPressed: onSubmit),
          ),
        ),
      ],
    );
  }
}

class _ResultImportCard extends StatelessWidget {
  const _ResultImportCard({
    required this.loading,
    required this.error,
    required this.onImport,
  });

  final bool loading;
  final String? error;
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0x1200BCD4),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x3300BCD4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Импорт результата матча',
            style: TextStyle(
              color: Color(0xFF7FDBFF),
              fontSize: 13,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Загрузи скрин статистики. Система сопоставит OCR с игроками матча и отправит merge JSON в БД.',
            style: TextStyle(color: Color(0x99FFFFFF), fontSize: 12, height: 1.45),
          ),
          const SizedBox(height: 12),
          Opacity(
            opacity: loading ? 0.6 : 1,
            child: IgnorePointer(
              ignoring: loading,
              child: _PrimaryAction(
                label: loading ? 'Импортируем...' : 'Загрузить скрин и импортировать',
                onPressed: onImport,
                color: const Color(0xFF4CAF50),
                leadingIcon: Icons.upload_file,
              ),
            ),
          ),
          if (error != null) ...[
            const SizedBox(height: 10),
            Text(
              error!,
              style: const TextStyle(
                color: Color(0xFFE94560),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PlayerLobbyLinkCard extends StatelessWidget {
  const _PlayerLobbyLinkCard({required this.opponentLink, required this.captain});

  final String? opponentLink;
  final MatchPlayer captain;

  @override
  Widget build(BuildContext context) {
    if (opponentLink == null || opponentLink!.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(color: const Color(0x0AFFFFFF), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0x1AFFFFFF))),
        child: Column(
          children: [
            SizedBox(
              width: 52,
              height: 52,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  const _SpinRing(size: 52, reverse: false),
                  const _SpinRing(size: 36, reverse: true),
                  Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(color: const Color(0x14FFD700), borderRadius: BorderRadius.circular(10)),
                    child: const Center(child: _PulseDot()),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            const Text('Ждём ссылку от капитана', style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            const Text('CT Капитан создаёт лобби...', style: TextStyle(color: Color(0x59FFFFFF), fontSize: 13)),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: const Color(0x14FFD700), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0x33FFD700))),
              child: Row(
                children: [
                  _Avatar(letter: captain.avatar, size: 28, color: const Color(0xFF64A0FF), captain: true),
                  const SizedBox(width: 10),
                  const Expanded(child: Text('xXProGamerXx готовит лобби...', style: TextStyle(color: Color(0x99FFD700), fontSize: 12))),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: const Color(0x144CAF50), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0x4D4CAF50))),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('🔗 Ссылка получена!', style: TextStyle(color: Color(0xFF4CAF50), fontSize: 14, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: const Color(0xFF0A0A18), borderRadius: BorderRadius.circular(10)),
                child: Text(opponentLink!, style: const TextStyle(color: _accentColor, fontSize: 13, fontFamily: 'monospace')),
              ),
              const SizedBox(height: 12),
              _PrimaryAction(label: '🎮 Открыть лобби в Standoff 2', onPressed: () {}, color: const Color(0xFF4CAF50)),
            ],
          ),
        ),
        const SizedBox(height: 8),
        const Text('Код: S2ARENA_9X4K', style: TextStyle(color: Color(0x59FFFFFF), fontSize: 12)),
      ],
    );
  }
}

class _SpinRing extends StatefulWidget {
  const _SpinRing({required this.size, required this.reverse});

  final double size;
  final bool reverse;

  @override
  State<_SpinRing> createState() => _SpinRingState();
}

class _SpinRingState extends State<_SpinRing> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: Duration(milliseconds: widget.reverse ? 2000 : 2600))..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final angle = widget.reverse ? -_controller.value * 2 * pi : _controller.value * 2 * pi;
        return Transform.rotate(
          angle: angle,
          child: child,
        );
      },
      child: Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0x1AFFD700), width: 2),
        ),
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  const _GridPainter({required this.color, this.gridSize = 24});

  final Color color;
  final double gridSize;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (double x = 0; x <= size.width; x += gridSize) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y <= size.height; y += gridSize) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _GridPainter oldDelegate) => oldDelegate.color != color || oldDelegate.gridSize != gridSize;
}
