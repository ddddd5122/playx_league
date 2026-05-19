# Friends + Party MVP — Test Plan

## 1) SQL / RPC smoke

1. Apply [`docs/social_friends_party_mvp.sql`](docs/social_friends_party_mvp.sql).
2. Verify objects exist:
   - `friend_requests`, `friendships`, `parties`, `party_members`, `party_invites`.
   - functions `send_friend_request`, `respond_friend_request`, `list_my_friends`, `party_start_search`, etc.
3. Validate RLS by calling RPC as two different users.

## 2) Friends flow

1. User A sends friend request to B via `send_friend_request` using B's ШВ/Player ID.
2. User B sees row via `list_incoming_friend_requests`.
3. User B accepts via `respond_friend_request(..., 'accepted')`.
4. Both A and B see each other via `list_my_friends`.
5. Re-send same request pair should not create duplicate pending rows.

## 3) Party invite flow

1. A (leader) creates/gets party via `party_get_or_create`.
2. A invites B via `party_invite_friend`.
3. B sees invite via `list_incoming_party_invites`.
4. B accepts via `party_respond_invite(..., 'accepted')`.
5. `get_my_party_state` for A and B shows same party and both members.

## 4) Ready / leave / leader handoff

1. B toggles ready false/true via `party_set_ready`.
2. `get_my_party_state` reflects ready status.
3. Leader A leaves via `party_leave`.
4. New leader becomes earliest joined remaining member.
5. Last member leaves -> party status becomes `closed`.

## 5) Joint matchmaking start

1. Party leader sets mode/region and starts via `party_start_search`.
2. Ensure exactly N rows inserted in `match_queue` for party size N.
3. Ensure each queue row has same `party_id`, same mode/region.
4. Non-leader cancel attempt should fail for `party_cancel_search`.
5. Leader cancel should set all party queue rows to `cancelled`.

## 6) Flutter UI sanity in [`playx/lib/match_flow.dart`](playx/lib/match_flow.dart)

1. Lobby shows current party roster with captain and ready states.
2. "Входящие" sheet shows both friend requests and party invites.
3. "Пригласить" opens friends sheet and allows add-friend + party invite.
4. Only leader can start joint search; non-leader sees waiting state.
5. Non-leader cannot cancel group search.

## 7) Edge checks

1. Duplicate friend request pair (pending) blocked.
2. Duplicate party invite to same invitee in same party (pending) blocked/upserted.
3. Invitee in another party can accept invite and is transferred to new party.
4. Party leader can start `party_start_search` with non-full party size.
5. Solo search starts in any mode (`1v1`, `2v2`, `3v3`, `5v5`) and waits for matching.

## 8) Realtime regression checks (2 clients)

1. A opens lobby, B accepts invite to A party.
2. A sees B appear in roster without tab switch/reopen.
3. A starts search; B screen switches to searching automatically.
4. Verify both A and B have `match_queue` rows with same `party_id`, mode, region.
5. Cancel by leader returns both clients to lobby state.

