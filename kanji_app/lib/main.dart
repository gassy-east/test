// 幹事アプリ v1 — プロトタイプ（端末内完結）
// 1ファイルで完結。lib/main.dart に置いて実行してください。
//
// 必要な依存: shared_preferences （pubspec.yaml に追記、手順はREADME参照）

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  runApp(const KanjiApp());
}

// ===== データモデル =====

class Participant {
  String name;
  String status; // going / maybe / declined

  Participant({required this.name, this.status = 'going'});

  Map<String, dynamic> toJson() => {'name': name, 'status': status};

  factory Participant.fromJson(Map<String, dynamic> j) =>
      Participant(name: j['name'], status: j['status'] ?? 'going');
}

class Event {
  String id;
  String title;
  String type; // bbq / sports / reunion / other
  DateTime dateTime;
  String place;
  String memo;
  List<Participant> participants;

  Event({
    required this.id,
    required this.title,
    required this.type,
    required this.dateTime,
    required this.place,
    required this.memo,
    List<Participant>? participants,
  }) : participants = participants ?? [];

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'type': type,
        'dateTime': dateTime.toIso8601String(),
        'place': place,
        'memo': memo,
        'participants': participants.map((p) => p.toJson()).toList(),
      };

  factory Event.fromJson(Map<String, dynamic> j) => Event(
        id: j['id'],
        title: j['title'],
        type: j['type'] ?? 'other',
        dateTime: DateTime.parse(j['dateTime']),
        place: j['place'] ?? '',
        memo: j['memo'] ?? '',
        participants: (j['participants'] as List<dynamic>? ?? [])
            .map((e) => Participant.fromJson(e))
            .toList(),
      );
}

// 種類ごとの表示名とアイコン
const typeLabels = {
  'bbq': 'BBQ',
  'sports': 'スポーツ',
  'reunion': '同窓会',
  'other': 'その他',
};
const typeIcons = {
  'bbq': Icons.outdoor_grill,
  'sports': Icons.sports_soccer,
  'reunion': Icons.groups,
  'other': Icons.event,
};
const statusLabels = {'going': '参加', 'maybe': '未定', 'declined': '不参加'};

// ===== 保存（端末内）=====

class EventStore {
  static const _key = 'events';

  static Future<List<Event>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return [];
    final List<dynamic> list = jsonDecode(raw);
    return list.map((e) => Event.fromJson(e)).toList();
  }

  static Future<void> save(List<Event> events) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = jsonEncode(events.map((e) => e.toJson()).toList());
    await prefs.setString(_key, raw);
  }
}

// ===== アプリ本体 =====

class KanjiApp extends StatelessWidget {
  const KanjiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '幹事アプリ',
      theme: ThemeData(
        colorSchemeSeed: Colors.deepOrange,
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
  }
}

// ===== 一覧画面 =====

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Event> _events = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final events = await EventStore.load();
    events.sort((a, b) => a.dateTime.compareTo(b.dateTime));
    setState(() {
      _events = events;
      _loading = false;
    });
  }

  Future<void> _openEdit({Event? event}) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => EditScreen(event: event)),
    );
    if (saved == true) _reload();
  }

  Future<void> _openDetail(Event event) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => DetailScreen(eventId: event.id)),
    );
    _reload();
  }

  String _fmt(DateTime d) =>
      '${d.year}/${d.month}/${d.day} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('幹事マネージャー')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _events.isEmpty
              ? const Center(
                  child: Text('まだイベントがありません\n右下の＋から作成しましょう',
                      textAlign: TextAlign.center))
              : ListView.builder(
                  padding: const EdgeInsets.all(8),
                  itemCount: _events.length,
                  itemBuilder: (context, i) {
                    final e = _events[i];
                    return Card(
                      child: ListTile(
                        leading: Icon(typeIcons[e.type]),
                        title: Text(e.title),
                        subtitle: Text(
                            '${typeLabels[e.type]} ・ ${_fmt(e.dateTime)}\n${e.place}'),
                        isThreeLine: true,
                        trailing: Text('${e.participants.length}人'),
                        onTap: () => _openDetail(e),
                      ),
                    );
                  },
                ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _openEdit(),
        child: const Icon(Icons.add),
      ),
    );
  }
}

// ===== 作成/編集画面 =====

class EditScreen extends StatefulWidget {
  final Event? event; // null なら新規
  const EditScreen({super.key, this.event});

  @override
  State<EditScreen> createState() => _EditScreenState();
}

class _EditScreenState extends State<EditScreen> {
  final _titleCtrl = TextEditingController();
  final _placeCtrl = TextEditingController();
  final _memoCtrl = TextEditingController();
  String _type = 'bbq';
  DateTime _dateTime = DateTime.now();

  @override
  void initState() {
    super.initState();
    final e = widget.event;
    if (e != null) {
      _titleCtrl.text = e.title;
      _placeCtrl.text = e.place;
      _memoCtrl.text = e.memo;
      _type = e.type;
      _dateTime = e.dateTime;
    }
  }

  Future<void> _pickDateTime() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _dateTime,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (date == null) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_dateTime),
    );
    setState(() {
      _dateTime = DateTime(date.year, date.month, date.day,
          time?.hour ?? _dateTime.hour, time?.minute ?? _dateTime.minute);
    });
  }

  Future<void> _save() async {
    if (_titleCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('タイトルを入力してください')));
      return;
    }
    final events = await EventStore.load();
    if (widget.event == null) {
      events.add(Event(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        title: _titleCtrl.text.trim(),
        type: _type,
        dateTime: _dateTime,
        place: _placeCtrl.text.trim(),
        memo: _memoCtrl.text.trim(),
      ));
    } else {
      final e = events.firstWhere((x) => x.id == widget.event!.id);
      e.title = _titleCtrl.text.trim();
      e.type = _type;
      e.dateTime = _dateTime;
      e.place = _placeCtrl.text.trim();
      e.memo = _memoCtrl.text.trim();
    }
    await EventStore.save(events);
    if (mounted) Navigator.pop(context, true);
  }

  String _fmt(DateTime d) =>
      '${d.year}/${d.month}/${d.day} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final isNew = widget.event == null;
    return Scaffold(
      appBar: AppBar(title: Text(isNew ? 'イベント作成' : 'イベント編集')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _titleCtrl,
            decoration: const InputDecoration(labelText: 'タイトル'),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            value: _type,
            decoration: const InputDecoration(labelText: '種類'),
            items: typeLabels.entries
                .map((e) =>
                    DropdownMenuItem(value: e.key, child: Text(e.value)))
                .toList(),
            onChanged: (v) => setState(() => _type = v ?? 'other'),
          ),
          const SizedBox(height: 16),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('日時'),
            subtitle: Text(_fmt(_dateTime)),
            trailing: const Icon(Icons.calendar_today),
            onTap: _pickDateTime,
          ),
          TextField(
            controller: _placeCtrl,
            decoration: const InputDecoration(labelText: '場所'),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _memoCtrl,
            decoration: const InputDecoration(labelText: 'メモ'),
            maxLines: 3,
          ),
          const SizedBox(height: 24),
          FilledButton(onPressed: _save, child: const Text('保存')),
        ],
      ),
    );
  }
}

// ===== 詳細画面 =====

class DetailScreen extends StatefulWidget {
  final String eventId;
  const DetailScreen({super.key, required this.eventId});

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  Event? _event;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final events = await EventStore.load();
    setState(() {
      _event = events.where((e) => e.id == widget.eventId).isEmpty
          ? null
          : events.firstWhere((e) => e.id == widget.eventId);
    });
  }

  Future<void> _persist(List<Event> all) async {
    await EventStore.save(all);
    _reload();
  }

  Future<List<Event>> _all() => EventStore.load();

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('削除しますか？'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('キャンセル')),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('削除')),
        ],
      ),
    );
    if (ok != true) return;
    final events = await _all();
    events.removeWhere((e) => e.id == widget.eventId);
    await EventStore.save(events);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _addParticipant() async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('参加者を追加'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(labelText: '名前'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('キャンセル')),
          TextButton(
              onPressed: () => Navigator.pop(context, ctrl.text.trim()),
              child: const Text('追加')),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    final events = await _all();
    events
        .firstWhere((e) => e.id == widget.eventId)
        .participants
        .add(Participant(name: name));
    await _persist(events);
  }

  Future<void> _cycleStatus(int index) async {
    final order = ['going', 'maybe', 'declined'];
    final events = await _all();
    final p = events.firstWhere((e) => e.id == widget.eventId).participants[index];
    p.status = order[(order.indexOf(p.status) + 1) % order.length];
    await _persist(events);
  }

  Future<void> _removeParticipant(int index) async {
    final events = await _all();
    events.firstWhere((e) => e.id == widget.eventId).participants.removeAt(index);
    await _persist(events);
  }

  String _fmt(DateTime d) =>
      '${d.year}/${d.month}/${d.day} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final e = _event;
    if (e == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(e.title),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit),
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => EditScreen(event: e)),
              );
              _reload();
            },
          ),
          IconButton(icon: const Icon(Icons.delete), onPressed: _delete),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ListTile(
            leading: Icon(typeIcons[e.type]),
            title: Text(typeLabels[e.type] ?? ''),
          ),
          ListTile(
            leading: const Icon(Icons.schedule),
            title: Text(_fmt(e.dateTime)),
          ),
          ListTile(
            leading: const Icon(Icons.place),
            title: Text(e.place.isEmpty ? '（場所未設定）' : e.place),
          ),
          ListTile(
            leading: const Icon(Icons.notes),
            title: Text(e.memo.isEmpty ? '（メモなし）' : e.memo),
          ),
          const Divider(),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('参加者 (${e.participants.length})',
                  style: Theme.of(context).textTheme.titleMedium),
              TextButton.icon(
                onPressed: _addParticipant,
                icon: const Icon(Icons.person_add),
                label: const Text('追加'),
              ),
            ],
          ),
          ...e.participants.asMap().entries.map((entry) {
            final i = entry.key;
            final p = entry.value;
            return ListTile(
              title: Text(p.name),
              leading: const Icon(Icons.person),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ActionChip(
                    label: Text(statusLabels[p.status] ?? ''),
                    onPressed: () => _cycleStatus(i),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => _removeParticipant(i),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}
