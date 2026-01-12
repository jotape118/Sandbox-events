import 'package:flutter/material.dart';

import 'api/sim_api.dart';
import 'config/app_config.dart';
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
  String _status = 'Ready';
  String _base = '';

  @override
  void initState() {
    super.initState();
    _base = widget.api.baseUrl;
  }

  Future<void> _create() async {
    setState(() => _status = 'Creating...');
    try {
      final sim = await widget.api.createSim();
      setState(() => _status = 'Created: ${sim.id}');
      if (!mounted) return;
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => SimScreen(api: widget.api, simId: sim.id),
      ));
    } catch (e) {
      setState(() => _status = 'Error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sandbox Events')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('API: $_base'),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: _create,
              child: const Text('Create Simulation'),
            ),
            const SizedBox(height: 12),
            Text(_status),
          ],
        ),
      ),
    );
  }
}
