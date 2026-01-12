import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../api/sim_api.dart';
import '../sse/sse_client.dart';
import '../sse/sse_event.dart';
import '../utils/uuid.dart';
import 'world/world_view.dart';

class SimScreen extends StatefulWidget {
  final SimApi api;
  final String simId;

  const SimScreen({super.key, required this.api, required this.simId});

  @override
  State<SimScreen> createState() => _SimScreenState();
}

class _SimScreenState extends State<SimScreen> {
  SseClient? _client;
  StreamSubscription<SseEvent>? _sub;

  String status = '...';
  int tick = 0;
  int simTimeMs = 0;
  int lastSeq = 0;

  int worldW = 20;
  int worldH = 20;

  int _wrap(int v, int max) {
    if (max <= 0) return 0;
    final r = v % max;
    return r < 0 ? r + max : r;
  }

  final Map<String, Map<String, dynamic>> agents = {};
  String? selectedId;

  late final TextEditingController _agentCtrl;
  late final TextEditingController _xCtrl;
  late final TextEditingController _yCtrl;
  bool auto = true;
  bool readOnly = false;

  final List<String> logs = [];

  Uri _url(String path) => Uri.parse('${widget.api.baseUrl}$path');

  @override
  void initState() {
    super.initState();
    _agentCtrl = TextEditingController(text: 'A1');
    _xCtrl = TextEditingController(text: '1');
    _yCtrl = TextEditingController(text: '2');

    _connectStream();
    _loadSnapshot();
  }

  void _log(String s) {
    setState(() {
      logs.insert(0, s);
      if (logs.length > 80) logs.removeLast();
    });
  }

  void _connectStream() {
    final streamUrl = _url('/simulations/${widget.simId}/stream');
    _client = createSseClient(streamUrl);

    _sub = _client!.stream.listen(
      _onSse,
      onError: (e) => _log('SSE ERROR: $e'),
    );
  }

  void _onSse(SseEvent e) {
    if (e.data.isEmpty) return;

    try {
      final data = jsonDecode(e.data);

      if (e.event == 'hello' && data is Map) {
        setState(() {
          status = '${data["status"] ?? status}';
          tick = (data["tick"] ?? tick) is num ? (data["tick"] as num).toInt() : tick;
          simTimeMs = (data["simTimeMs"] ?? simTimeMs) is num ? (data["simTimeMs"] as num).toInt() : simTimeMs;
          lastSeq = (data["lastSeq"] ?? lastSeq) is num ? (data["lastSeq"] as num).toInt() : lastSeq;

          final w = data["worldW"];
          final h = data["worldH"];
          if (w is num) worldW = w.toInt();
          if (h is num) worldH = h.toInt();
        });

        _log('hello: status=$status lastSeq=$lastSeq world=${worldW}x$worldH');
        return;
      }

      if (e.event == 'event' && data is Map) {
        final type = data['type']?.toString() ?? 'Unknown';
        final seqNum = data['seq'];
        final seq = (seqNum is num) ? seqNum.toInt() : int.tryParse('$seqNum') ?? lastSeq;

        final payload = (data['payload'] is Map)
            ? Map<String, dynamic>.from(data['payload'])
            : <String, dynamic>{};

        setState(() => lastSeq = seq);

        if (type == 'AgentCreated') {
          final id = payload['agentId']?.toString() ?? '??';
          agents[id] = {
            "x": payload["x"],
            "y": payload["y"],
            "auto": payload["auto"] == true,
            "alive": true,
          };
        } else if (type == 'AgentMoved') {
          final id = payload['agentId']?.toString() ?? '??';
          final a = agents[id] ?? {"alive": true, "auto": false, "x": 0, "y": 0};
          a["x"] = payload["x"];
          a["y"] = payload["y"];
          agents[id] = a;
        } else if (type == 'AgentDied') {
          final id = payload['agentId']?.toString() ?? '??';
          final a = agents[id] ?? {"auto": false, "x": 0, "y": 0};
          a["alive"] = false;
          agents[id] = a;
        }

        _log('event #$seq $type ${jsonEncode(payload)}');

        // auto-select si quedó vacío
        if (selectedId == null && agents.isNotEmpty) {
          selectedId = (agents.keys.toList()..sort()).first;
          _applySelectedToInputs(selectedId!);
        }

        setState(() {}); // repaint
      }
    } catch (err) {
      _log('PARSE ERROR: $err');
    }
  }

  Future<void> _postNoBody(String path) async {
    final r = await http.post(_url(path));
    if (r.statusCode < 200 || r.statusCode >= 300) {
      throw Exception('HTTP ${r.statusCode}: ${r.body}');
    }
  }

  Future<void> _start() async {
    try {
      await _postNoBody('/simulations/${widget.simId}/start');
      _log('start OK');
    } catch (e) {
      _log('start ERROR: $e');
    }
  }

  Future<void> _pause() async {
    try {
      await _postNoBody('/simulations/${widget.simId}/pause');
      _log('pause OK');
    } catch (e) {
      _log('pause ERROR: $e');
    }
  }

  Future<void> _stop() async {
    try {
      await _postNoBody('/simulations/${widget.simId}/stop');
      _log('stop OK (STOPPED es final en tu runtime)');
    } catch (e) {
      _log('stop ERROR: $e');
    }
  }

  Future<void> _reset() async {
    try {
      await _postNoBody('/simulations/${widget.simId}/reset');
      agents.clear();
      selectedId = null;
      _log('reset OK');
      setState(() {});
    } catch (e) {
      _log('reset ERROR: $e');
    }
  }

  Future<void> _step(int ticks) async {
    try {
      final r = await http.post(
        _url('/simulations/${widget.simId}/step'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({"ticks": ticks}),
      );
      if (r.statusCode < 200 || r.statusCode >= 300) {
        throw Exception('HTTP ${r.statusCode}: ${r.body}');
      }
      _log('step($ticks) OK');
    } catch (e) {
      _log('step ERROR: $e');
    }
  }

  Future<void> _loadSnapshot() async {
    try {
      final r = await http.get(_url('/simulations/${widget.simId}/snapshot'));
      if (r.statusCode < 200 || r.statusCode >= 300) {
        throw Exception('HTTP ${r.statusCode}: ${r.body}');
      }

      final snap = jsonDecode(r.body) as Map<String, dynamic>;
      final world = (snap['world'] is Map) ? Map<String, dynamic>.from(snap['world']) : {};
      final a = (world['agents'] is Map) ? Map<String, dynamic>.from(world['agents']) : {};

      // soporte “w/h” en world o “worldW/worldH” arriba
      final w1 = snap['worldW'];
      final h1 = snap['worldH'];
      final w2 = world['w'];
      final h2 = world['h'];

      setState(() {
        if (w1 is num) worldW = w1.toInt();
        if (h1 is num) worldH = h1.toInt();
        if (w2 is num) worldW = w2.toInt();
        if (h2 is num) worldH = h2.toInt();

        status = snap['status']?.toString() ?? status;
        tick = (snap['tick'] as num?)?.toInt() ?? tick;
        simTimeMs = (snap['simTimeMs'] as num?)?.toInt() ?? simTimeMs;
        lastSeq = (snap['lastSeq'] as num?)?.toInt() ?? lastSeq;

        agents.clear();
        for (final entry in a.entries) {
          agents[entry.key] = Map<String, dynamic>.from(entry.value as Map);
        }

        if (selectedId == null && agents.isNotEmpty) {
          selectedId = (agents.keys.toList()..sort()).first;
          _applySelectedToInputs(selectedId!);
        }
      });

      _log('snapshot OK world=${worldW}x$worldH');
    } catch (e) {
      _log('snapshot ERROR: $e');
    }
  }

  void _applySelectedToInputs(String id) {
    final a = agents[id];
    if (a == null) return;

    _agentCtrl.text = id;
    _xCtrl.text = '${(a["x"] as num?)?.toInt() ?? 0}';
    _yCtrl.text = '${(a["y"] as num?)?.toInt() ?? 0}';
    auto = a["auto"] == true;
  }

  Future<void> _sendCommand(String type, Map<String, dynamic> payload) async {
    if (readOnly) return;

    try {
      final body = {
        "commandId": uuidV4(),
        "correlationId": uuidV4(),
        "type": type,
        "schemaVersion": 1,
        "payload": payload,
      };

      final r = await http.post(
        _url('/simulations/${widget.simId}/commands'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );

      if (r.statusCode < 200 || r.statusCode >= 300) {
        throw Exception('HTTP ${r.statusCode}: ${r.body}');
      }

      _log('CMD $type OK');
    } catch (e) {
      _log('CMD ERROR: $e');
    }
  }

  int _x() => int.tryParse(_xCtrl.text.trim()) ?? 0;
  int _y() => int.tryParse(_yCtrl.text.trim()) ?? 0;
  String _agentId() => _agentCtrl.text.trim();

  @override
  void dispose() {
    _sub?.cancel();
    _client?.close();
    _agentCtrl.dispose();
    _xCtrl.dispose();
    _yCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final agentsList = agents.entries.toList()..sort((a, b) => a.key.compareTo(b.key));

    final commandPanel = Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Command', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    decoration: const InputDecoration(labelText: 'agentId'),
                    controller: _agentCtrl,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 90,
                  child: TextField(
                    decoration: const InputDecoration(labelText: 'x'),
                    keyboardType: TextInputType.number,
                    controller: _xCtrl,
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 90,
                  child: TextField(
                    decoration: const InputDecoration(labelText: 'y'),
                    keyboardType: TextInputType.number,
                    controller: _yCtrl,
                  ),
                ),
                const SizedBox(width: 8),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('auto'),
                    Switch(value: auto, onChanged: readOnly ? null : (v) => setState(() => auto = v)),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ElevatedButton(
                  onPressed: readOnly
                      ? null
                      : () => _sendCommand('CreateAgent', {
                            "agentId": _agentId(),
                            "x": _wrap(_x(), worldW),
                            "y": _wrap(_y(), worldH),
                            "auto": auto,
                          }),
                  child: const Text('CreateAgent'),
                ),
                ElevatedButton(
                  onPressed: readOnly
                      ? null
                      : () => _sendCommand('MoveAgent', {
                            "agentId": _agentId(),
                            "x": _wrap(_x(), worldW),
                            "y": _wrap(_y(), worldH),
                          }),
                  child: const Text('MoveAgent'),
                ),
                ElevatedButton(
                  onPressed: readOnly ? null : () => _sendCommand('KillAgent', {"agentId": _agentId()}),
                  child: const Text('KillAgent'),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    final logsPanel = Card(
      child: ListView(
        children: logs
            .map((l) => Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(l),
                ))
            .toList(),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text('Sim ${widget.simId.substring(0, 8)}'),
        actions: [
          Center(child: Text('status=$status seq=$lastSeq world=${worldW}x$worldH  ')),
          IconButton(
            tooltip: 'Copy simId',
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: widget.simId));
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Sim ID copiado ✅')),
              );
            },
            icon: const Icon(Icons.copy),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: LayoutBuilder(
          builder: (context, c) {
            final isWide = c.maxWidth >= 980;

            final topControls = Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ElevatedButton(onPressed: _start, child: const Text('Start')),
                ElevatedButton(onPressed: _pause, child: const Text('Pause')),
                ElevatedButton(onPressed: _stop, child: const Text('Stop')),
                ElevatedButton(onPressed: _reset, child: const Text('Reset')),
                ElevatedButton(onPressed: () => _step(5), child: const Text('Step 5')),
                ElevatedButton(onPressed: _loadSnapshot, child: const Text('Snapshot')),
                const SizedBox(width: 12),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Read-only'),
                    Switch(value: readOnly, onChanged: (v) => setState(() => readOnly = v)),
                  ],
                )
              ],
            );

            if (!isWide) {
              // ✅ MÓVIL: Scroll para evitar overflow + mapa siempre completo (fit)
              final w = math.max(1, worldW);
              final h = math.max(1, worldH);
              final boardH = (c.maxWidth * (h / w)).clamp(220.0, 520.0);

              return CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(child: topControls),
                  const SliverToBoxAdapter(child: SizedBox(height: 10)),
                  SliverToBoxAdapter(child: commandPanel),
                  const SliverToBoxAdapter(child: SizedBox(height: 10)),
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: boardH,
                      child: WorldView(
                        agents: agents,
                        worldW: worldW,
                        worldH: worldH,
                        selectedId: selectedId,
                        onSelect: (id) {
                          setState(() {
                            selectedId = id;
                            _applySelectedToInputs(id);
                          });
                        },
                      ),
                    ),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 10)),
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 240,
                      child: Card(
                        child: ListView(
                          children: agentsList.map((e) {
                            final a = e.value;
                            final alive = a["alive"] == true;
                            final isSel = selectedId == e.key;

                            return ListTile(
                              selected: isSel,
                              leading: Icon(alive ? Icons.circle : Icons.close, size: 14),
                              title: Text(e.key),
                              subtitle: Text('x=${a["x"]} y=${a["y"]} auto=${a["auto"]} alive=${a["alive"]}'),
                              onTap: () {
                                setState(() {
                                  selectedId = e.key;
                                  _applySelectedToInputs(e.key);
                                });
                              },
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 10)),
                  SliverToBoxAdapter(
                    child: SizedBox(height: 260, child: logsPanel),
                  ),
                ],
              );
            }

            // ✅ DESKTOP/WIDE
            final worldPanel = Column(
              children: [
                Expanded(
                  flex: 3,
                  child: WorldView(
                    agents: agents,
                    worldW: worldW,
                    worldH: worldH,
                    selectedId: selectedId,
                    onSelect: (id) {
                      setState(() {
                        selectedId = id;
                        _applySelectedToInputs(id);
                      });
                    },
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  flex: 2,
                  child: Card(
                    child: ListView(
                      children: agentsList.map((e) {
                        final a = e.value;
                        final alive = a["alive"] == true;
                        final isSel = selectedId == e.key;

                        return ListTile(
                          selected: isSel,
                          leading: Icon(alive ? Icons.circle : Icons.close, size: 14),
                          title: Text(e.key),
                          subtitle: Text('x=${a["x"]} y=${a["y"]} auto=${a["auto"]} alive=${a["alive"]}'),
                          onTap: () {
                            setState(() {
                              selectedId = e.key;
                              _applySelectedToInputs(e.key);
                            });
                          },
                        );
                      }).toList(),
                    ),
                  ),
                ),
              ],
            );

            return Column(
              children: [
                topControls,
                const SizedBox(height: 10),
                Expanded(
                  child: Row(
                    children: [
                      Expanded(flex: 3, child: worldPanel),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: Column(
                          children: [
                            commandPanel,
                            const SizedBox(height: 10),
                            Expanded(child: logsPanel),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
