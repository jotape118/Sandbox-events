import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/command_envelope.dart';
import '../models/event_envelope.dart';
import '../models/sim_model.dart';

class ApiException implements Exception {
  final int status;
  final String message;
  ApiException(this.status, this.message);

  @override
  String toString() => 'ApiException($status): $message';
}

class SimApi {
  final String baseUrl;
  final http.Client _client;

  SimApi({required this.baseUrl, http.Client? client})
      : _client = client ?? http.Client();

  Uri _u(String path, [Map<String, String>? q]) {
    final p = path.startsWith('/') ? path : '/$path';
    return Uri.parse('$baseUrl$p').replace(queryParameters: q);
  }

  Future<SimModel> createSim() async {
    final res = await _client.post(_u('/simulations'));
    final body = await _decode(res);
    return SimModel.fromJson(body);
  }

  Future<List<SimModel>> listSims() async {
    final res = await _client.get(_u('/simulations'));
    final body = await _decode(res);
    final list = (body as List).cast<Map>();
    return list.map((e) => SimModel.fromJson(e.cast<String, dynamic>())).toList();
  }

  Future<Map<String, dynamic>> getSim(String id) async {
    final res = await _client.get(_u('/simulations/$id'));
    return (await _decode(res)) as Map<String, dynamic>;
  }

  Future<void> start(String id) async {
    final res = await _client.post(_u('/simulations/$id/start'));
    await _decode(res);
  }

  Future<void> pause(String id) async {
    final res = await _client.post(_u('/simulations/$id/pause'));
    await _decode(res);
  }

  Future<void> stop(String id) async {
    final res = await _client.post(_u('/simulations/$id/stop'));
    await _decode(res);
  }

  Future<void> reset(String id) async {
    final res = await _client.post(_u('/simulations/$id/reset'));
    await _decode(res);
  }

  Future<void> step(String id, int ticks) async {
    final res = await _client.post(
      _u('/simulations/$id/step'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'ticks': ticks}),
    );
    await _decode(res);
  }

  Future<Map<String, dynamic>> snapshot(String id) async {
    final res = await _client.get(_u('/simulations/$id/snapshot'));
    return (await _decode(res)) as Map<String, dynamic>;
  }

  Future<List<EventEnvelope>> eventsAfter(String id, int afterSeq, {int limit = 500}) async {
    final res = await _client.get(_u('/simulations/$id/events', {
      'afterSeq': afterSeq.toString(),
      'limit': limit.toString(),
    }));
    final body = await _decode(res);
    final list = (body as List).cast<Map>();
    return list.map((e) => EventEnvelope.fromJson(e.cast<String, dynamic>())).toList();
  }

  Future<EventEnvelope> submitCommand(String id, CommandEnvelope cmd) async {
    final res = await _client.post(
      _u('/simulations/$id/commands'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(cmd.toJson()),
    );
    final body = await _decode(res);
    return EventEnvelope.fromJson(body as Map<String, dynamic>);
  }

  Future<dynamic> _decode(http.Response res) async {
    if (res.statusCode == 204) return {};
    final text = res.body;

    dynamic parsed;
    try {
      parsed = text.isEmpty ? {} : jsonDecode(text);
    } catch (_) {
      parsed = {'raw': text};
    }

    if (res.statusCode >= 200 && res.statusCode < 300) return parsed;

    final msg = (parsed is Map && parsed['message'] != null)
        ? parsed['message'].toString()
        : 'HTTP ${res.statusCode}';
    throw ApiException(res.statusCode, msg);
  }
}
