import 'dart:convert';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Locally stored briefing recipients. Selecting a person is not evidence
/// of briefing delivery, receipt or understanding.
class BriefingRecipientsPage extends StatefulWidget {
  const BriefingRecipientsPage({super.key});
  @override
  State<BriefingRecipientsPage> createState() => _BriefingRecipientsPageState();
}

class _BriefingRecipientsPageState extends State<BriefingRecipientsPage> {
  static const key = 'briefing_saved_recipients_v1';
  final List<Map<String, String>> people = [];
  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final raw = jsonDecode(prefs.getString(key) ?? '[]') as List;
      if (mounted) { setState(() {
        people.clear();
        for (final item in raw) {
          final row = Map<String, dynamic>.from(item as Map);
          people.add({
            'name': (row['name'] ?? '').toString(),
            'phone': (row['phone'] ?? '').toString(),
            'type': (row['type'] ?? 'Briefing recipient').toString(),
          });
        }
      }); }
    } catch (_) { /* Ignore corrupt local preferences. */ }
  }
  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, jsonEncode(people));
  }
  Future<void> _edit([int? index]) async {
    final current = index == null ? null : people[index];
    final name = TextEditingController(text: current?['name'] ?? '');
    final phone = TextEditingController(text: current?['phone'] ?? '');
    var type = current?['type'] ?? 'Briefing recipient';
    final result = await showDialog<Map<String,String>>(context: context, builder: (ctx) =>
      StatefulBuilder(builder: (ctx, update) => AlertDialog(
        title: Text(index == null ? 'Add saved number' : 'Edit saved number'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Name')),
          TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Mobile number')),
          DropdownButtonFormField<String>(
            initialValue: type,
            items: const ['Briefing recipient', 'Emergency contact']
              .map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
            onChanged: (v) { if (v != null) update(() => type = v); },
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () {
            final n = name.text.trim(), p = phone.text.trim();
            if (n.isEmpty || !RegExp(r'^\+?[0-9 ()-]{7,20}$').hasMatch(p)) {
              ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Enter a name and valid phone number')));
              return;
            }
            Navigator.pop(ctx, {'name': n, 'phone': p, 'type': type});
          }, child: const Text('Save')),
        ],
      )));
    name.dispose(); phone.dispose();
    if (result == null || !mounted) return;
    setState(() { if (index == null) { people.add(result); } else { people[index] = result; } });
    await _persist();
  }
  Future<void> _delete(int index) async {
    final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Delete saved number?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
      ],
    ));
    if (confirmed != true || !mounted) return;
    setState(() => people.removeAt(index));
    await _persist();
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Saved recipients & emergency numbers')),
    floatingActionButton: FloatingActionButton.extended(onPressed: () => _edit(), icon: const Icon(Icons.person_add), label: const Text('Add number')),
    body: ListView(children: [
      const Padding(padding: EdgeInsets.all(16), child: Text(
        'Keep emergency contacts separate from briefing recipients. A saved number does not mean a briefing was sent, received or understood.')),
      for (final type in const ['Emergency contact', 'Briefing recipient']) ...[
        Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
          child: Text(type == 'Emergency contact' ? 'EMERGENCY NUMBERS' : 'BRIEFING RECIPIENTS',
            style: const TextStyle(color: Color(0xffe9c77c), fontWeight: FontWeight.bold))),
        for (var i = 0; i < people.length; i++)
          if (people[i]['type'] == type)
            ListTile(
              title: Text(people[i]['name'] ?? ''),
              subtitle: Text(people[i]['phone'] ?? ''),
              trailing: Wrap(children: [
                IconButton(tooltip: 'Edit', icon: const Icon(Icons.edit), onPressed: () => _edit(i)),
                IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline), onPressed: () => _delete(i)),
              ]),
            ),
      ],
      const SizedBox(height: 90),
    ]),
  );
}
).hasMatch(p)) {
              ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Enter a name and valid phone number')));
              return;
            }
            Navigator.pop(ctx, {'name': n, 'phone': p, 'type': type});
          }, child: const Text('Save')),
        ],
      )));
    name.dispose(); phone.dispose();
    if (result == null || !mounted) return;
    setState(() { if (index == null) { people.add(result); } else { people[index] = result; } });
    await _persist();
  }
  Future<void> _delete(int index) async {
    final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Delete saved number?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
      ],
    ));
    if (confirmed != true || !mounted) return;
    setState(() => people.removeAt(index));
    await _persist();
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Saved recipients & emergency numbers')),
    floatingActionButton: FloatingActionButton.extended(onPressed: () => _edit(), icon: const Icon(Icons.person_add), label: const Text('Add number')),
    body: ListView(children: [
      const Padding(padding: EdgeInsets.all(16), child: Text(
        'Keep emergency contacts separate from briefing recipients. A saved number does not mean a briefing was sent, received or understood.')),
      for (final type in const ['Emergency contact', 'Briefing recipient']) ...[
        Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
          child: Text(type == 'Emergency contact' ? 'EMERGENCY NUMBERS' : 'BRIEFING RECIPIENTS',
            style: const TextStyle(color: Color(0xffe9c77c), fontWeight: FontWeight.bold))),
        for (var i = 0; i < people.length; i++)
          if (people[i]['type'] == type)
            ListTile(
              title: Text(people[i]['name'] ?? ''),
              subtitle: Text(people[i]['phone'] ?? ''),
              trailing: Wrap(children: [
                IconButton(tooltip: 'Edit', icon: const Icon(Icons.edit), onPressed: () => _edit(i)),
                IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline), onPressed: () => _delete(i)),
              ]),
            ),
      ],
      const SizedBox(height: 90),
    ]),
  );
}
).hasMatch(p)) {
              ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Enter a name and valid phone number')));
              return;
            }
            Navigator.pop(ctx, {'name': n, 'phone': p, 'type': type});
          }, child: const Text('Save')),
        ],
      )));
    name.dispose(); phone.dispose();
    if (result == null || !mounted) return;
    setState(() { if (index == null) { people.add(result); } else { people[index] = result; } });
    await _persist();
  }
  Future<void> _delete(int index) async {
    final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Delete saved number?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
      ],
    ));
    if (confirmed != true || !mounted) return;
    setState(() => people.removeAt(index));
    await _persist();
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Saved recipients & emergency numbers')),
    floatingActionButton: FloatingActionButton.extended(onPressed: () => _edit(), icon: const Icon(Icons.person_add), label: const Text('Add number')),
    body: ListView(children: [
      const Padding(padding: EdgeInsets.all(16), child: Text(
        'Keep emergency contacts separate from briefing recipients. A saved number does not mean a briefing was sent, received or understood.')),
      for (final type in const ['Emergency contact', 'Briefing recipient']) ...[
        Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
          child: Text(type == 'Emergency contact' ? 'EMERGENCY NUMBERS' : 'BRIEFING RECIPIENTS',
            style: const TextStyle(color: Color(0xffe9c77c), fontWeight: FontWeight.bold))),
        for (var i = 0; i < people.length; i++)
          if (people[i]['type'] == type)
            ListTile(
              title: Text(people[i]['name'] ?? ''),
              subtitle: Text(people[i]['phone'] ?? ''),
              trailing: Wrap(children: [
                IconButton(tooltip: 'Edit', icon: const Icon(Icons.edit), onPressed: () => _edit(i)),
                IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline), onPressed: () => _delete(i)),
              ]),
            ),
      ],
      const SizedBox(height: 90),
    ]),
  );
}
).hasMatch(p)) {
              ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Enter a name and valid phone number')));
              return;
            }
            Navigator.pop(ctx, {'name': n, 'phone': p, 'type': type});
          }, child: const Text('Save')),
        ],
      )));
    name.dispose(); phone.dispose();
    if (result == null || !mounted) return;
    setState(() { if (index == null) { people.add(result); } else { people[index] = result; } });
    await _persist();
  }
  Future<void> _delete(int index) async {
    final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Delete saved number?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
      ],
    ));
    if (confirmed != true || !mounted) return;
    setState(() => people.removeAt(index));
    await _persist();
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Saved recipients & emergency numbers')),
    floatingActionButton: FloatingActionButton.extended(onPressed: () => _edit(), icon: const Icon(Icons.person_add), label: const Text('Add number')),
    body: ListView(children: [
      const Padding(padding: EdgeInsets.all(16), child: Text(
        'Keep emergency contacts separate from briefing recipients. A saved number does not mean a briefing was sent, received or understood.')),
      for (final type in const ['Emergency contact', 'Briefing recipient']) ...[
        Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
          child: Text(type == 'Emergency contact' ? 'EMERGENCY NUMBERS' : 'BRIEFING RECIPIENTS',
            style: const TextStyle(color: Color(0xffe9c77c), fontWeight: FontWeight.bold))),
        for (var i = 0; i < people.length; i++)
          if (people[i]['type'] == type)
            ListTile(
              title: Text(people[i]['name'] ?? ''),
              subtitle: Text(people[i]['phone'] ?? ''),
              trailing: Wrap(children: [
                IconButton(tooltip: 'Edit', icon: const Icon(Icons.edit), onPressed: () => _edit(i)),
                IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline), onPressed: () => _delete(i)),
              ]),
            ),
      ],
      const SizedBox(height: 90),
    ]),
  );
}
