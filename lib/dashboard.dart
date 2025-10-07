// lib/dashboard.dart
import 'dart:convert';                         // <-- para jsonDecode
import 'package:flutter/material.dart';
import 'services/bluetooth.dart';

class Dashboard extends StatefulWidget {
  const Dashboard({super.key});
  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  final bt = BluetoothService();

  List devicesBonded = [];
  List discoveryResults = [];
  String status = 'BT no iniciado';
  String lastLine = '';
  String? connectedAddress;

  int? hum1;   // humedad 1 parseada
  int? hum2;   // humedad 2 parseada

  @override
  void initState() {
    super.initState();
    _initBt();
  }

  Future<void> _initBt() async {
    setState(() => status = 'Preparando Bluetooth…');
    try {
      await bt.init();
      await bt.loadBonded();

      bt.bonded.listen((list) {
        setState(() => devicesBonded = list);
      });
      bt.discovery.listen((list) {
        setState(() => discoveryResults = list);
      });
      bt.lines.listen(_onLine);               // <-- usa el handler que parsea

      setState(() => status = 'Listo');
    } catch (e) {
      setState(() => status = 'Error: $e');
    }
  }

  // Parseo de líneas entrantes
  void _onLine(String line) {
    setState(() => lastLine = line);

    // 1) Si llega JSON del Arduino: {"s1":65,"s2":71,...}
    if (line.startsWith('{')) {
      try {
        final map = jsonDecode(line) as Map<String, dynamic>;
        hum1 = (map['s1'] as num?)?.toInt();
        hum2 = (map['s2'] as num?)?.toInt();
        setState(() {});
        return;
      } catch (_) {
        // si no parsea, seguimos con otros formatos
      }
    }

    // 2) (Opcional) Si algún día mandas "S1=65;S2=71"
    final mEq = RegExp(r'S1=(\d+);S2=(\d+)').firstMatch(line);
    if (mEq != null) {
      hum1 = int.parse(mEq.group(1)!);
      hum2 = int.parse(mEq.group(2)!);
      setState(() {});
      return;
    }

    // 3) (Opcional) Si mandas "S1: 65% HUMEDO ... S2: 71% ..."
    final mTxt = RegExp(r'S1:\s*(\d+)%').firstMatch(line);
    if (mTxt != null) {
      final m2 = RegExp(r'S2:\s*(\d+)%').firstMatch(line);
      hum1 = int.parse(mTxt.group(1)!);
      if (m2 != null) hum2 = int.parse(m2.group(1)!);
      setState(() {});
    }
  }

  Future<void> _startScan() async {
    setState(() => status = 'Escaneando…');
    await bt.startDiscovery();
  }

  Future<void> _stopScan() async {
    await bt.stopDiscovery();
    setState(() => status = 'Listo');
  }

  Future<void> _connect(String address) async {
    setState(() {
      status = 'Conectando a $address…';
      connectedAddress = null;
    });
    try {
      await bt.connectToAddress(address);
      setState(() {
        status = 'Conectado ✅ ($address)';
        connectedAddress = address;
      });
    } catch (e) {
      setState(() => status = 'Error al conectar: $e');
    }
  }

  Future<void> _disconnect() async {
    await bt.disconnect();
    setState(() {
      status = 'Desconectado';
      connectedAddress = null;
      // hum1 = hum2 = null; // si quieres limpiar los valores al desconectar
    });
  }

  @override
  void dispose() {
    bt.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bonded = devicesBonded.cast<dynamic>();
    final nearby = discoveryResults.cast<dynamic>();

    return Scaffold(
      appBar: AppBar(title: const Text('Dashboard Bluetooth')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(children: [
              Expanded(child: Text('Estado: $status')),
              const SizedBox(width: 8),
              Icon(
                bt.isConnected ? Icons.bluetooth_connected : Icons.bluetooth_disabled,
                color: bt.isConnected ? Colors.blue : Colors.grey,
              ),
            ]),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: _startScan,
                    child: const Text('Escanear cercanos'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: _stopScan,
                    child: const Text('Detener escaneo'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: bt.isConnected ? _disconnect : null,
                    child: const Text('Desconectar'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Última línea recibida (cruda)
            const Align(alignment: Alignment.centerLeft, child: Text('Última línea:')),
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 6, bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                border: Border.all(color: Colors.grey.shade300),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(lastLine.isEmpty ? '(sin datos)' : lastLine),
            ),

            // Chips con valores parseados
            if (hum1 != null || hum2 != null) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  Chip(label: Text('Humedad 1: ${hum1 ?? '-'}%')),
                  Chip(label: Text('Humedad 2: ${hum2 ?? '-'}%')),
                ],
              ),
              const SizedBox(height: 12),
            ],

            Expanded(
              child: ListView(
                children: [
                  const Text('Emparejados', style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  if (bonded.isEmpty)
                    const Text('— No hay dispositivos emparejados (empareja HC-06 en Ajustes del teléfono: PIN 1234/0000) —'),
                  ...bonded.map<Widget>((d) {
                    final name = d.name ?? '(sin nombre)';
                    final addr = d.address;
                    final isThis = connectedAddress == addr;
                    return Card(
                      child: ListTile(
                        title: Text(name),
                        subtitle: Text(addr),
                        trailing: ElevatedButton(
                          onPressed: () => _connect(addr),
                          child: Text(isThis ? 'Conectado' : 'Conectar'),
                        ),
                      ),
                    );
                  }),

                  const SizedBox(height: 16),
                  const Text('Cercanos (descubrimiento)', style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  ...nearby.map<Widget>((r) {
                    final name = r.device.name ?? '(sin nombre)';
                    final addr = r.device.address;
                    return Card(
                      child: ListTile(
                        title: Text(name),
                        subtitle: Text(addr),
                        trailing: OutlinedButton(
                          onPressed: () => _connect(addr),
                          child: const Text('Conectar'),
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
