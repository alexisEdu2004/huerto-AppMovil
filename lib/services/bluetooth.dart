// lib/services/bluetooth.dart
import 'dart:async';
import 'dart:convert';
//import 'dart:typed_data'; // <-- para Uint8List
import 'package:flutter/foundation.dart';
import 'package:flutter_bluetooth_serial_plus/flutter_bluetooth_serial_plus.dart'; // <-- paquete PLUS
import 'package:permission_handler/permission_handler.dart';

class BluetoothService {
  final _fb = FlutterBluetoothSerial.instance;

  BluetoothConnection? _conn;
  StreamSubscription<BluetoothDiscoveryResult>? _discoverySub;
  StreamSubscription? _inputSub; // <-- para cancelar luego

  // Streams públicos
  final _linesCtrl = StreamController<String>.broadcast();
  final _bondedCtrl = StreamController<List<BluetoothDevice>>.broadcast();
  final _discoveryCtrl = StreamController<List<BluetoothDiscoveryResult>>.broadcast();

  Stream<String> get lines => _linesCtrl.stream;                 // líneas recibidas "\n"
  Stream<List<BluetoothDevice>> get bonded => _bondedCtrl.stream; // emparejados
  Stream<List<BluetoothDiscoveryResult>> get discovery => _discoveryCtrl.stream; // cercanos

  bool get isConnected => _conn?.isConnected == true;

  /// Pide permisos (Android 12+) y enciende Bluetooth si está apagado
  Future<void> init() async {
    if (!kIsWeb) {
      final statuses = await [
        Permission.bluetooth,
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
        Permission.locationWhenInUse, // algunos vendors lo piden para el scan
      ].request();
      if (statuses.values.any((s) => !s.isGranted)) {
        throw Exception('Permisos Bluetooth/Ubicación denegados');
      }

      final enabled = await _fb.isEnabled ?? false;
      if (!enabled) {
        await _fb.requestEnable();
      }
    }
  }

  /// Carga la lista de dispositivos emparejados (bonded)
  Future<void> loadBonded() async {
    final devices = await _fb.getBondedDevices();
    devices.sort((a, b) => (a.name ?? '').compareTo(b.name ?? ''));
    _bondedCtrl.add(devices);
  }

  /// Inicia descubrimiento de dispositivos cercanos
  Future<void> startDiscovery() async {
    await stopDiscovery();
    if ((await _fb.isEnabled) != true) await _fb.requestEnable();

    final results = <String, BluetoothDiscoveryResult>{}; // dedup por address
    _discoverySub = _fb.startDiscovery().listen((res) {
      results[res.device.address] = res;
      _discoveryCtrl.add(results.values.toList()
        ..sort((a, b) => (a.device.name ?? '').compareTo(b.device.name ?? '')));
    }, onError: (e) {
      _discoveryCtrl.addError(e);
    });
  }

  Future<void> stopDiscovery() async {
    await _discoverySub?.cancel();
    _discoverySub = null;
  }

  /// Conecta a una dirección (ej: "00:21:13:…")
  Future<void> connectToAddress(String address) async {
    await stopDiscovery();
    if (isConnected) {
      await disconnect();
    }

    _conn = await BluetoothConnection.toAddress(address);

    String buffer = '';
    _inputSub = _conn!.input!.listen((Uint8List data) {
      buffer += utf8.decode(data);
      int idx;
      while ((idx = buffer.indexOf('\n')) != -1) {
        final line = buffer.substring(0, idx).trim();
        buffer = buffer.substring(idx + 1);
        _linesCtrl.add(line);
      }
    }, onError: (e) {
      _linesCtrl.add('<<ERROR:$e>>');
    }, onDone: () {
      _linesCtrl.add('<<DISCONNECTED>>');
    });
  }

  Future<void> send(String text) async {
    if (!isConnected) return;
    _conn!.output.add(utf8.encode(text));
    await _conn!.output.allSent;
  }

  Future<void> disconnect() async {
    try { await _inputSub?.cancel(); } catch (_) {}
    _inputSub = null;
    try { await _conn?.close(); } catch (_) {}
    _conn = null;
  }

  Future<void> dispose() async {
    await stopDiscovery();
    await disconnect();
    await _linesCtrl.close();
    await _bondedCtrl.close();
    await _discoveryCtrl.close();
  }
}
