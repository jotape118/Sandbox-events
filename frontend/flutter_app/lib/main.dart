import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api/sim_api.dart';
import 'config/app_config.dart';
import 'models/sim_model.dart';
import 'ui/sim_screen.dart';

void main() {
  runApp(const SandboxEventsApp());
}

class SandboxEventsApp extends StatelessWidget {
  const SandboxEventsApp({super.key});

  @override
  Widget build(BuildContext context) {
    final api = SimApi(baseUrl: AppConfig.apiBaseUrl);

    return MaterialApp(
      title: 'Sandbox Events',
      theme: ThemeData(useMaterial3: true),
      home: HomeScreen(api: api),
    );
  }
}

class HomeScreen extends StatefulWidget {
  final SimApi api;
  const HomeScreen({super.key, required this.api});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _joinCtrl = TextEditingController();

  Timer? _poll;
  bool _loading = false;
  String _status = 'Ready';
  List<SimModel> _sims = const [];

  @override
  void initState() {
    super.initState();
    _refresh();
    _poll = Timer.periodic(const Duration(seconds: 2), (_) => _refresh());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _joinCtrl.dispose();
    super.dispose();
  }

  Future<void> _open(String simId) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => SimScreen(api: widget.api, simId: simId),
    ));
    await _refresh();
  }

  Future<void> _refresh() async {
    if (_loading) return;

    setState(() {
      _loading = true;
      _status = 'Loading...';
    });

    try {
      final sims = await widget.api.listSims();
      sims.sort((a, b) => a.id.compareTo(b.id));
      if (!mounted) return;
      setState(() {
        _sims = sims;
        _status = 'Loaded ${sims.length} sims';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = 'List error: $e');
    } finally {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _create() async {
    setState(() => _status = 'Creating...');
    try {
      final sim = await widget.api.createSim();
      if (!mounted) return;
      setState(() => _status = 'Created: ${sim.id}');
      await _open(sim.id);
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = 'Create error: $e');
    }
  }

  void _join() {
    final id = _joinCtrl.text.trim();
    if (id.isEmpty) return;
    _open(id);
  }

  @override
  Widget build(BuildContext context) {
    final base = widget.api.baseUrl;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Sandbox Events'),
        actions: [
          IconButton(
            onPressed: _loading ? null : _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('API: $base'),
            const SizedBox(height: 10),

            Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ElevatedButton(
                  onPressed: _create,
                  child: const Text('Create Simulation'),
                ),
                SizedBox(
                  width: 420,
                  child: TextField(
                    controller: _joinCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Join by simulationId',
                      hintText: 'UUID…',
                    ),
                    onSubmitted: (_) => _join(),
                  ),
                ),
                ElevatedButton(onPressed: _join, child: const Text('Join')),
              ],
            ),

            const SizedBox(height: 10),
            Text(_status),
            const SizedBox(height: 10),

            Expanded(
              child: Card(
                child: _loading && _sims.isEmpty
                    ? const Center(child: CircularProgressIndicator())
                    : ListView.separated(
                        itemCount: _sims.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, i) {
                          final s = _sims[i];
                          final shortId = s.id.length >= 8 ? s.id.substring(0, 8) : s.id;

                          return ListTile(
                            title: Text('$shortId • ${s.status}'),
                            subtitle: Text('tick=${s.tick}  lastSeq=${s.lastSeq}  simTimeMs=${s.simTimeMs}'),
                            trailing: IconButton(
                              icon: const Icon(Icons.copy),
                              onPressed: () async {
                                await Clipboard.setData(ClipboardData(text: s.id));
                                if (!mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Sim ID copiado ✅')),
                                );
                              },
                            ),
                            onTap: () async => await _open(s.id),
                          );
                        },
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
