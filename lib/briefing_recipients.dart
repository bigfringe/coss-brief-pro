import 'dart:convert';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Locally stored briefing recipients. Selecting a person is not evidence
/// of briefing delivery, receipt or understanding.
class BriefingRecipientsPage extends StatefulWidget {
  const BriefingRecipientsPage({super.key, this.selectForSms = false});
  final bool selectForSms;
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
    var name = current?['name'] ?? '';
    var phone = current?['phone'] ?? '';
    var type = current?['type'] ?? 'Briefing recipient';
    String? error;
    final result = await showDialog<Map<String,String>>(context: context, builder: (ctx) =>
      StatefulBuilder(builder: (ctx, update) => AlertDialog(
        title: Text(index == null ? 'Add saved number' : 'Edit saved number'),
        scrollable: true,
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextFormField(initialValue:name,style:const TextStyle(color:Colors.black),onChanged:(v)=>name=v,textCapitalization:TextCapitalization.words,decoration:const InputDecoration(hintText:'Full name')),
          const SizedBox(height:12),
          TextFormField(initialValue:phone,style:const TextStyle(color:Colors.black),onChanged:(v)=>phone=v,keyboardType:TextInputType.phone,decoration:const InputDecoration(hintText:'Mobile number')),
          const SizedBox(height:12),
          DropdownButtonFormField<String>(
            initialValue:type,isExpanded:true,dropdownColor:Colors.white,style:const TextStyle(color:Colors.black,fontSize:16),
            items: const ['Briefing recipient', 'Emergency contact']
              .map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
            onChanged: (v) { if (v != null) update(() => type = v); },
          ),
          if (error != null) Text(error!, style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () {
            final n = name.trim(), p = phone.trim();
            if (n.isEmpty || !RegExp(r'^\+?[0-9 ()-]{7,20}$').hasMatch(p)) {
              update(() => error = 'Enter a name and valid phone number');
              return;
            }
            Navigator.pop(ctx, {'name': n, 'phone': p, 'type': type});
          }, child: const Text('Save')),
        ],
      )));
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
    appBar: AppBar(title: Text(widget.selectForSms ? 'Choose recipient' : 'Saved contacts')),
    floatingActionButton: FloatingActionButton.extended(onPressed: () => _edit(), icon: const Icon(Icons.person_add), label: const Text('Add number')),
    body: ListView(padding:const EdgeInsets.all(16),children: [
      const Text('Keep emergency contacts separate from briefing recipients. Saving a number does not confirm delivery or understanding.',style:TextStyle(height:1.45)),
      for (final type in const ['Emergency contact', 'Briefing recipient']) ...[
        Padding(padding:const EdgeInsets.only(top:24,bottom:6),
          child:Text(type=='Emergency contact'?'Emergency numbers':'Briefing recipients',
            style:const TextStyle(color:Color(0xffedc77e),fontSize:19,fontWeight:FontWeight.w700))),
        if(!people.any((person)=>person['type']==type))
          const Text('No numbers saved',style:TextStyle(color:Colors.white70)),
        for (var i = 0; i < people.length; i++)
          if (people[i]['type'] == type)
            Card(child:ListTile(
              onTap: widget.selectForSms ? () => Navigator.pop(context, jsonEncode({'name':people[i]['name'],'phone':people[i]['phone']})) : null,
              title: Text(people[i]['name'] ?? ''),
              subtitle: Text(people[i]['phone'] ?? ''),
              trailing:PopupMenuButton<String>(
                tooltip:'Contact options',
                onSelected:(action){
                  if(action=='edit')_edit(i);
                  if(action=='delete')_delete(i);
                },
                itemBuilder:(_)=>const [
                  PopupMenuItem(value:'edit',child:Text('Edit number')),
                  PopupMenuItem(value:'delete',child:Text('Delete number')),
                ]),
            )),
      ],
      const SizedBox(height: 90),
    ]),
  );
}
