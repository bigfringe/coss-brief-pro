import 'dart:convert';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Records an operator's confirmation of an SMS hand-off.
/// This is NOT proof of network delivery or recipient receipt.
class EmergencySendRecord {
  final String name;
  final String phone;
  final DateTime confirmedAt;
  const EmergencySendRecord(this.name, this.phone, this.confirmedAt);
  Map<String, dynamic> toJson() => {'name': name, 'phone': phone, 'confirmedAt': confirmedAt.toIso8601String()};
  static EmergencySendRecord fromJson(Map<String, dynamic> v) => EmergencySendRecord(
    (v['name'] ?? '').toString(), (v['phone'] ?? '').toString(),
    DateTime.parse(v['confirmedAt'].toString()));
}

class EmergencySendLog {
  static String _key(String briefingId) => 'emergency_sms_log_v1_${Uri.encodeComponent(briefingId)}';
  static Future<List<EmergencySendRecord>> load(String briefingId) async {
    final p = await SharedPreferences.getInstance();
    try {
      return (jsonDecode(p.getString(_key(briefingId)) ?? '[]') as List)
          .map((v) => EmergencySendRecord.fromJson(Map<String, dynamic>.from(v as Map))).toList();
    } catch (_) { return []; }
  }
  static Future<void> append(String briefingId, EmergencySendRecord record) async {
    final p = await SharedPreferences.getInstance();
    final records = await load(briefingId);
    records.add(record);
    await p.setString(_key(briefingId), jsonEncode(records.map((e) => e.toJson()).toList()));
  }
}

class EmergencySendHistory extends StatelessWidget {
  final List<EmergencySendRecord> records;
  const EmergencySendHistory({super.key, required this.records});
  @override Widget build(BuildContext context) => Card(child:Padding(
    padding:const EdgeInsets.all(14),child:Column(
    crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Emergency text history', style: TextStyle(fontWeight: FontWeight.bold)),
      if (records.isEmpty) const Text('No messages marked as sent.'),
      for (final r in records) ListTile(
        contentPadding:EdgeInsets.zero,
        leading:const Icon(Icons.sms_outlined,color:Color(0xffedc77e)),
        title: Text(r.name),
        subtitle: Text('${r.phone}  ·  ${_stamp(r.confirmedAt)}\nMarked as sent. Delivery unverified.'),
        isThreeLine: true,
      ),
    ],
  )));
  static String _stamp(DateTime d) =>
    '${d.day.toString().padLeft(2,'0')}/${d.month.toString().padLeft(2,'0')}/${d.year} '
    '${d.hour.toString().padLeft(2,'0')}:${d.minute.toString().padLeft(2,'0')}';
}
