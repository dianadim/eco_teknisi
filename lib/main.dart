import 'dart:async';
import 'dart:typed_data';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const supabaseUrl = 'https://vwqnrmdcmlgwnahlvuqt.supabase.co';
const supabaseKey = 'sb_publishable_2ir0HNOfCFt-zQEkfyvpsA_UYXRlrl3';

SupabaseClient get supabase => Supabase.instance.client;
final localNotifications = FlutterLocalNotificationsPlugin();

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
}

Future<void> _siapkanNotifikasiTeknisi() async {
  if (kIsWeb) return;
  const channel = AndroidNotificationChannel(
    'eco_teknisi_orders',
    'Order Pemeriksaan ECO',
    description: 'Notifikasi order baru untuk seluruh teknisi',
    importance: Importance.max,
    playSound: true,
  );
  await localNotifications.initialize(
    const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(),
    ),
  );
  await localNotifications
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >()
      ?.createNotificationChannel(channel);
  final messaging = FirebaseMessaging.instance;
  await messaging.requestPermission(alert: true, badge: true, sound: true);
  await messaging.setAutoInitEnabled(true);

  Future<void> simpanToken(String token) async {
    if (token.isEmpty) return;
    final platform = switch (defaultTargetPlatform) {
      TargetPlatform.android => 'android',
      TargetPlatform.iOS => 'ios',
      TargetPlatform.macOS => 'macos',
      TargetPlatform.windows => 'windows',
      TargetPlatform.linux => 'linux',
      TargetPlatform.fuchsia => 'other',
    };
    await supabase.from('eco_devices').upsert({
      'role': 'teknisi',
      'sa_id': null,
      'fcm_token': token,
      'platform': platform,
    }, onConflict: 'fcm_token');
  }

  final token = await messaging.getToken();
  if (token != null) await simpanToken(token);
  messaging.onTokenRefresh.listen(simpanToken);
  FirebaseMessaging.onMessage.listen((message) async {
    final notification = message.notification;
    if (notification == null) return;
    await localNotifications.show(
      message.messageId?.hashCode ??
          DateTime.now().millisecondsSinceEpoch.remainder(100000),
      notification.title ?? 'Pemeriksaan Baru ECO',
      notification.body ?? 'Ada kendaraan yang menunggu pemeriksaan.',
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'eco_teknisi_orders',
          'Order Pemeriksaan ECO',
          channelDescription: 'Notifikasi order baru untuk seluruh teknisi',
          importance: Importance.max,
          priority: Priority.high,
          playSound: true,
        ),
        iOS: DarwinNotificationDetails(presentSound: true),
      ),
    );
  });
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const _EcoTeknisiBootstrap());
}

class _EcoTeknisiBootstrap extends StatefulWidget {
  const _EcoTeknisiBootstrap();
  @override
  State<_EcoTeknisiBootstrap> createState() => _EcoTeknisiBootstrapState();
}

class _EcoTeknisiBootstrapState extends State<_EcoTeknisiBootstrap> {
  late final Future<void> _startup = _mulai();

  Future<void> _mulai() async {
    await Supabase.initialize(url: supabaseUrl, anonKey: supabaseKey);
    unawaited(_aktifkanFirebaseDenganAman());
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _startup,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return MaterialApp(
            debugShowCheckedModeBanner: false,
            home: Scaffold(
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'ECO Teknisi gagal terhubung:\n${snapshot.error}',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ),
          );
        }
        if (snapshot.connectionState != ConnectionState.done) {
          return const MaterialApp(
            debugShowCheckedModeBanner: false,
            home: Scaffold(
              backgroundColor: Colors.white,
              body: Center(child: CircularProgressIndicator()),
            ),
          );
        }
        return const EcoTeknisiApp();
      },
    );
  }
}

Future<void> _aktifkanFirebaseDenganAman() async {
  try {
    await Firebase.initializeApp();
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
    await _siapkanNotifikasiTeknisi();
  } catch (error, stackTrace) {
    debugPrint('Firebase ECO Teknisi belum siap: $error');
    debugPrintStack(stackTrace: stackTrace);
  }
}

class EcoTeknisiApp extends StatelessWidget {
  const EcoTeknisiApp({super.key});

  static const blue = Color(0xFF0D3F7F);
  static const red = Color(0xFFE31E2F);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'ECO Teknisi',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: blue),
        scaffoldBackgroundColor: const Color(0xFFF5F7FB),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          foregroundColor: blue,
          elevation: 0,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Color(0xFFD9DEE7)),
          ),
        ),
      ),
      home: const OrderListPage(),
    );
  }
}

class OrderListPage extends StatefulWidget {
  const OrderListPage({super.key});

  @override
  State<OrderListPage> createState() => _OrderListPageState();
}

class _OrderListPageState extends State<OrderListPage> {
  late final Stream<List<Map<String, dynamic>>> _orders;
  String _filter = 'SEMUA';
  bool _hapusMode = false;
  final Set<String> _selected = {};
  String _teknisi = '';

  @override
  void initState() {
    super.initState();
    _orders = supabase
        .from('eco_orders')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false);
    _loadTeknisi();
  }

  Future<void> _loadTeknisi() async {
    final prefs = await SharedPreferences.getInstance();
    final nama = (prefs.getString('eco_teknisi_device') ?? '').trim();
    if (!mounted) return;
    setState(() => _teknisi = nama);
    if (nama.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _editTeknisi(wajib: true);
      });
    }
  }

  Future<void> _editTeknisi({bool wajib = false}) async {
    final c = TextEditingController(text: _teknisi);
    final nama = await showDialog<String>(
      context: context,
      barrierDismissible: !wajib,
      builder: (dc) => AlertDialog(
        title: const Text('Identitas Teknisi'),
        content: TextField(
          controller: c,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Nama Teknisi',
            prefixIcon: Icon(Icons.badge_outlined),
          ),
          onSubmitted: (v) {
            if (v.trim().isNotEmpty) Navigator.pop(dc, v.trim());
          },
        ),
        actions: [
          if (!wajib)
            TextButton(
              onPressed: () => Navigator.pop(dc),
              child: const Text('BATAL'),
            ),
          FilledButton(
            onPressed: () {
              if (c.text.trim().isNotEmpty) Navigator.pop(dc, c.text.trim());
            },
            child: const Text('SIMPAN'),
          ),
        ],
      ),
    );
    c.dispose();
    if (nama == null || nama.trim().isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('eco_teknisi_device', nama.trim());
    if (mounted) setState(() => _teknisi = nama.trim());
  }

  String _kategoriSa(Map<String, dynamic> o) {
    // Filter kartu ECO berdasarkan NAMA SA, bukan sa_id/device.
    // sa_id (sa1/sa2/sa3) tetap dipakai untuk identitas perangkat/notifikasi.
    final namaSa = (o['nama_sa'] ?? '').toString().trim().toUpperCase();

    if (namaSa.contains('DIAN')) return 'DIAN';
    if (namaSa.contains('DENDI')) return 'DENDI';
    if (namaSa.contains('ASEP')) return 'ASEP';
    return '';
  }

  List<Map<String, dynamic>> _visible(List<Map<String, dynamic>> all) =>
      _filter == 'SEMUA'
      ? all
      : all.where((o) => _kategoriSa(o) == _filter).toList();

  Future<void> _hapus() async {
    if (_selected.isEmpty) return;
    final ok =
        await showDialog<bool>(
          context: context,
          builder: (dc) => AlertDialog(
            title: const Text('Hapus History?'),
            content: Text(
              '${_selected.length} kartu yang dipilih akan dihapus beserta data temuannya.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dc, false),
                child: const Text('BATAL'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dc, true),
                child: const Text('HAPUS'),
              ),
            ],
          ),
        ) ??
        false;
    if (!ok) return;

    try {
      for (final id in _selected.toList()) {
        final rows = await supabase
            .from('eco_findings')
            .select('foto_url')
            .eq('order_id', id);
        final paths = <String>[];
        for (final r in (rows as List)) {
          final x = r['foto_url']?.toString().trim() ?? '';
          if (x.isNotEmpty) paths.add(x);
        }
        if (paths.isNotEmpty) {
          try {
            await supabase.storage.from('eco-findings').remove(paths);
          } catch (_) {}
        }
        await supabase.from('eco_findings').delete().eq('order_id', id);
        await supabase.from('eco_orders').delete().eq('id', id);
      }
      if (!mounted) return;
      setState(() {
        _selected.clear();
        _hapusMode = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('History berhasil dihapus.')),
      );
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Gagal menghapus: $e')));
    }
  }

  Widget _chip(String x) => ChoiceChip(
    label: Text(x),
    selected: _filter == x,
    onSelected: (_) => setState(() {
      _filter = x;
      _selected.clear();
    }),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const _Header(),
            const _BlueInfoBar(),
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(14, 16, 14, 8),
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: const Color(0xFFF0F2F8),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Daftar Kendaraan',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              'Estimasi dari SA yang menunggu pemeriksaan teknisi.',
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Identitas Teknisi',
                        onPressed: () => _editTeknisi(),
                        icon: const Icon(Icons.badge_outlined),
                      ),
                      IconButton(
                        tooltip: 'Clear History',
                        onPressed: () => setState(() {
                          _hapusMode = !_hapusMode;
                          if (!_hapusMode) _selected.clear();
                        }),
                        icon: Icon(
                          _hapusMode
                              ? Icons.close
                              : Icons.delete_sweep_outlined,
                        ),
                      ),
                    ],
                  ),
                  if (_teknisi.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 7),
                      child: Text(
                        'Teknisi: $_teknisi',
                        style: const TextStyle(
                          color: EcoTeknisiApp.blue,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _chip('SEMUA'),
                        const SizedBox(width: 6),
                        _chip('DIAN'),
                        const SizedBox(width: 6),
                        _chip('DENDI'),
                        const SizedBox(width: 6),
                        _chip('ASEP'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: StreamBuilder<List<Map<String, dynamic>>>(
                stream: _orders,
                builder: (context, snapshot) {
                  if (snapshot.hasError)
                    return _EmptyState(
                      icon: Icons.error_outline,
                      text: 'Gagal memuat data.\n${snapshot.error}',
                    );
                  if (!snapshot.hasData)
                    return const Center(child: CircularProgressIndicator());
                  final data = _visible(snapshot.data!);
                  if (data.isEmpty)
                    return const _EmptyState(
                      icon: Icons.directions_car_outlined,
                      text: 'Belum ada estimasi pada kategori ini.',
                    );
                  return Column(
                    children: [
                      if (_hapusMode)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () => setState(() {
                                    final ids = data
                                        .map((e) => e['id'].toString())
                                        .toSet();
                                    ids.every(_selected.contains)
                                        ? _selected.removeAll(ids)
                                        : _selected.addAll(ids);
                                  }),
                                  child: const Text('SEMUA'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: _selected.isEmpty ? null : _hapus,
                                  icon: const Icon(Icons.delete_outline),
                                  label: const Text('HAPUS'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      Expanded(
                        child: ListView.builder(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                          itemCount: data.length,
                          itemBuilder: (_, i) {
                            final o = data[i];
                            final id = o['id'].toString();
                            return _OrderCard(
                              order: o,
                              selectionMode: _hapusMode,
                              selected: _selected.contains(id),
                              onSelected: (v) => setState(() {
                                v ? _selected.add(id) : _selected.remove(id);
                              }),
                              onTap: () {
                                if (_hapusMode) {
                                  setState(() {
                                    _selected.contains(id)
                                        ? _selected.remove(id)
                                        : _selected.add(id);
                                  });
                                  return;
                                }
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => OrderDetailPage(
                                      order: o,
                                      technicianName: _teknisi,
                                    ),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                      ),
                    ],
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

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    const navy = Color(0xFF073676);
    const red = Color(0xFFE60012);
    return Container(
      width: double.infinity,
      color: navy,
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final mobile = constraints.maxWidth < 700;
          return Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(
              mobile ? 10 : 20,
              mobile ? 8 : 14,
              mobile ? 10 : 20,
              mobile ? 8 : 14,
            ),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(
                  width: mobile ? 78 : 150,
                  height: mobile ? 76 : 118,
                  child: Image.asset(
                    'assets/logo_daihatsu.png',
                    fit: BoxFit.contain,
                  ),
                ),
                Container(
                  width: 1.3,
                  height: mobile ? 64 : 102,
                  margin: EdgeInsets.symmetric(horizontal: mobile ? 9 : 18),
                  color: navy,
                ),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'ECO TEKNISI',
                                maxLines: 1,
                                style: TextStyle(
                                  fontSize: mobile ? 25 : 46,
                                  height: .95,
                                  fontWeight: FontWeight.w900,
                                  color: navy,
                                  letterSpacing: .2,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Container(
                                width: mobile ? 190 : 350,
                                height: 3,
                                decoration: BoxDecoration(
                                  color: red,
                                  borderRadius: BorderRadius.circular(99),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        alignment: Alignment.center,
                        padding: EdgeInsets.symmetric(
                          horizontal: mobile ? 8 : 18,
                          vertical: mobile ? 6 : 9,
                        ),
                        decoration: BoxDecoration(
                          color: navy,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'DAIHATSU PURWAKARTA',
                          maxLines: 1,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: mobile ? 11 : 18,
                            fontWeight: FontWeight.w800,
                            letterSpacing: mobile ? 1.1 : 1.6,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _BlueInfoBar extends StatelessWidget {
  const _BlueInfoBar();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: EcoTeknisiApp.blue,
      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 12),
      child: const Wrap(
        alignment: WrapAlignment.spaceEvenly,
        spacing: 18,
        runSpacing: 5,
        children: [
          _Info(icon: Icons.build_outlined, text: 'Pemeriksaan Teknisi'),
          _Info(icon: Icons.sync, text: 'Terhubung ECO'),
          _Info(icon: Icons.verified_outlined, text: 'Service Berkualitas'),
        ],
      ),
    );
  }
}

class _Info extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Info({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: Colors.white),
        const SizedBox(width: 5),
        Text(
          text,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _OrderCard extends StatelessWidget {
  final Map<String, dynamic> order;
  final VoidCallback onTap;
  final bool selectionMode;
  final bool selected;
  final ValueChanged<bool> onSelected;

  const _OrderCard({
    required this.order,
    required this.onTap,
    this.selectionMode = false,
    this.selected = false,
    required this.onSelected,
  });

  String v(String key) {
    final value = order[key]?.toString().trim() ?? '';
    return value.isEmpty ? '-' : value;
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFDDE2EA)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (selectionMode) ...[
                Checkbox(
                  value: selected,
                  onChanged: (v) => onSelected(v ?? false),
                ),
                const SizedBox(width: 4),
              ],
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: const Color(0xFFE9F3FF),
                  borderRadius: BorderRadius.circular(23),
                ),
                child: const Icon(
                  Icons.directions_car,
                  color: Color(0xFF0876D1),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      v('nama_customer'),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text('Nomor Polisi : ${v('no_polisi')}'),
                    Text('Tipe Kendaraan : ${v('tipe_kendaraan')}'),
                    Text('Nomor Rangka : ${v('no_rangka')}'),
                    Text('Nama SA : ${v('nama_sa')}'),
                    const SizedBox(height: 8),
                    Text(
                      v('status').replaceAll('_', ' '),
                      style: const TextStyle(
                        color: Color(0xFFE46C0A),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              if (!selectionMode)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Icon(Icons.chevron_right),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class OrderDetailPage extends StatefulWidget {
  final Map<String, dynamic> order;
  final String technicianName;

  const OrderDetailPage({
    super.key,
    required this.order,
    required this.technicianName,
  });

  @override
  State<OrderDetailPage> createState() => _OrderDetailPageState();
}

class _OrderDetailPageState extends State<OrderDetailPage> {
  late final Stream<List<Map<String, dynamic>>> _findings;

  @override
  void initState() {
    super.initState();
    _findings = supabase
        .from('eco_findings')
        .stream(primaryKey: ['id'])
        .eq('order_id', widget.order['id'])
        .order('created_at');
  }

  String v(String key) {
    final value = widget.order[key]?.toString().trim() ?? '';
    return value.isEmpty ? '-' : value;
  }

  Future<void> _openAddFinding() async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => AddFindingSheet(
        orderId: widget.order['id'].toString(),
        technicianName: widget.technicianName,
      ),
    );

    if (result == true && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Temuan berhasil dikirim.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Pemeriksaan Kendaraan',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: FloatingActionButton.extended(
          onPressed: _openAddFinding,
          icon: const Icon(Icons.add_a_photo_outlined),
          label: const Text('Tambah Temuan'),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: EcoTeknisiApp.blue,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  v('nama_customer'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 21,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 10),
                _DetailLine('Nomor Polisi', v('no_polisi')),
                _DetailLine('Tipe Kendaraan', v('tipe_kendaraan')),
                _DetailLine('Nomor Rangka', v('no_rangka')),
                _DetailLine('Nama SA', v('nama_sa')),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Temuan Teknisi',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 10),
          StreamBuilder<List<Map<String, dynamic>>>(
            stream: _findings,
            builder: (_, snapshot) {
              if (snapshot.hasError) {
                return Text('Gagal memuat temuan: ${snapshot.error}');
              }
              if (!snapshot.hasData) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(30),
                    child: CircularProgressIndicator(),
                  ),
                );
              }
              final findings = snapshot.data!;
              if (findings.isEmpty) {
                return Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFDDE2EA)),
                  ),
                  child: const Column(
                    children: [
                      Icon(
                        Icons.fact_check_outlined,
                        size: 42,
                        color: EcoTeknisiApp.blue,
                      ),
                      SizedBox(height: 10),
                      Text(
                        'Belum ada temuan.',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Tekan “Tambah Temuan” untuk mulai pemeriksaan.',
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                );
              }
              return Column(
                children: findings
                    .map((e) => _FindingCard(finding: e))
                    .toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _DetailLine extends StatelessWidget {
  final String label;
  final String value;

  const _DetailLine(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Text(
        '$label : $value',
        style: const TextStyle(color: Colors.white),
      ),
    );
  }
}

class _FindingCard extends StatelessWidget {
  final Map<String, dynamic> finding;

  const _FindingCard({required this.finding});

  @override
  Widget build(BuildContext context) {
    String v(String key) {
      final value = finding[key]?.toString().trim() ?? '';
      return value.isEmpty ? '-' : value;
    }

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFDDE2EA)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            _FindingPhoto(storagePath: v('foto_url')),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    v('nama_part'),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text('Kondisi : ${v('kondisi')}'),
                  Text('Quantity : ${v('quantity')}'),
                  if (v('pengirim_teknisi') != '-')
                    Text('Teknisi : ${v('pengirim_teknisi')}'),
                  const SizedBox(height: 5),
                  Text(
                    v('status').replaceAll('_', ' '),
                    style: const TextStyle(
                      color: Color(0xFFE46C0A),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FindingPhoto extends StatefulWidget {
  final String storagePath;
  const _FindingPhoto({required this.storagePath});

  @override
  State<_FindingPhoto> createState() => _FindingPhotoState();
}

class _FindingPhotoState extends State<_FindingPhoto> {
  late final Future<Uint8List?> _bytes = _load();

  Future<Uint8List?> _load() async {
    final path = widget.storagePath.trim();
    if (path.isEmpty || path == '-') return null;
    try {
      return await supabase.storage.from('eco-findings').download(path);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List?>(
      future: _bytes,
      builder: (_, snapshot) {
        Widget child;
        if (snapshot.connectionState == ConnectionState.waiting) {
          child = const Padding(
            padding: EdgeInsets.all(22),
            child: CircularProgressIndicator(strokeWidth: 2),
          );
        } else if (snapshot.data != null) {
          child = Image.memory(
            snapshot.data!,
            width: 88,
            height: 88,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const Icon(
              Icons.broken_image_outlined,
              size: 34,
              color: EcoTeknisiApp.blue,
            ),
          );
        } else {
          child = const Icon(
            Icons.image_outlined,
            size: 34,
            color: EcoTeknisiApp.blue,
          );
        }

        return ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: 88,
            height: 88,
            color: const Color(0xFFF0F2F5),
            alignment: Alignment.center,
            child: child,
          ),
        );
      },
    );
  }
}

class AddFindingSheet extends StatefulWidget {
  final String orderId;
  final String technicianName;

  const AddFindingSheet({
    super.key,
    required this.orderId,
    required this.technicianName,
  });

  @override
  State<AddFindingSheet> createState() => _AddFindingSheetState();
}

class _AddFindingSheetState extends State<AddFindingSheet> {
  final _part = TextEditingController();
  final _condition = TextEditingController();
  final _qty = TextEditingController(text: '1');
  final _picker = ImagePicker();

  XFile? _photo;
  bool _saving = false;

  @override
  void dispose() {
    _part.dispose();
    _condition.dispose();
    _qty.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto(ImageSource source) async {
    final photo = await _picker.pickImage(
      source: source,
      imageQuality: 75,
      maxWidth: 1600,
    );
    if (photo != null && mounted) {
      setState(() => _photo = photo);
    }
  }

  Future<Uint8List> _compressPhoto() async {
    final original = await _photo!.readAsBytes();
    final decoded = img.decodeImage(original);
    if (decoded == null) return original;

    final resized = decoded.width > 1600
        ? img.copyResize(decoded, width: 1600)
        : decoded;

    return Uint8List.fromList(img.encodeJpg(resized, quality: 75));
  }

  Future<void> _submit() async {
    if (_photo == null ||
        _part.text.trim().isEmpty ||
        _condition.text.trim().isEmpty ||
        _qty.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Lengkapi foto, nama part, kondisi, dan quantity.'),
        ),
      );
      return;
    }

    final qty = num.tryParse(_qty.text.trim().replaceAll(',', '.'));
    if (qty == null || qty <= 0) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Quantity tidak valid.')));
      return;
    }

    setState(() => _saving = true);

    try {
      final bytes = await _compressPhoto();

      if (bytes.length > 2 * 1024 * 1024) {
        throw Exception(
          'Ukuran foto masih lebih dari 2 MB. Gunakan foto yang lebih kecil.',
        );
      }

      final stamp = DateTime.now().millisecondsSinceEpoch;
      final storagePath = '${widget.orderId}/temuan_$stamp.jpg';

      await supabase.storage
          .from('eco-findings')
          .uploadBinary(
            storagePath,
            bytes,
            fileOptions: const FileOptions(
              contentType: 'image/jpeg',
              upsert: false,
            ),
          );

      await supabase.from('eco_findings').insert({
        'order_id': widget.orderId,
        'foto_url': storagePath,
        'nama_part': _part.text.trim(),
        'kondisi': _condition.text.trim(),
        'quantity': qty,
        'pengirim_teknisi': widget.technicianName.trim(),
        'status': 'menunggu_harga',
      });

      await supabase
          .from('eco_orders')
          .update({'status': 'temuan_teknisi'})
          .eq('id', widget.orderId);

      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal mengirim temuan: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        18,
        16,
        18,
        MediaQuery.of(context).viewInsets.bottom + 18,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.black26,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const Text(
              'Tambah Temuan',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              height: 150,
              decoration: BoxDecoration(
                color: const Color(0xFFF0F2F5),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFD8DEE9)),
              ),
              child: _photo == null
                  ? const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.add_a_photo_outlined,
                          size: 40,
                          color: EcoTeknisiApp.blue,
                        ),
                        SizedBox(height: 8),
                        Text('Tambahkan foto kondisi komponen'),
                      ],
                    )
                  : FutureBuilder<Uint8List>(
                      future: _photo!.readAsBytes(),
                      builder: (_, snapshot) {
                        if (!snapshot.hasData) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }
                        return ClipRRect(
                          borderRadius: BorderRadius.circular(13),
                          child: Image.memory(
                            snapshot.data!,
                            fit: BoxFit.cover,
                          ),
                        );
                      },
                    ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _saving
                        ? null
                        : () => _pickPhoto(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: const Text('Kamera'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _saving
                        ? null
                        : () => _pickPhoto(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Galeri'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _part,
              enabled: !_saving,
              decoration: const InputDecoration(
                labelText: 'Nama Part',
                prefixIcon: Icon(Icons.settings_outlined),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _condition,
              enabled: !_saving,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Kondisi / Keterangan',
                prefixIcon: Icon(Icons.fact_check_outlined),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _qty,
              enabled: !_saving,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Quantity',
                prefixIcon: Icon(Icons.numbers),
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton.icon(
                onPressed: _saving ? null : _submit,
                icon: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.cloud_upload_outlined),
                label: Text(_saving ? 'Mengirim...' : 'Kirim Temuan'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String text;

  const _EmptyState({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 52, color: EcoTeknisiApp.blue),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}
