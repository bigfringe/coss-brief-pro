import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:record/record.dart';
import 'dart:ui' as ui;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
// Keep compatibility with Flutter SDKs predating the Material package split.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle, MethodChannel;
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const CossApp());

const headings = <String>[
  'Introduction and Personnel','Work Location and Details','Safe System of Work',
  'Protection Arrangements','Route to Site','Site Hazards and Risks',
  'Electrification','Plant and Equipment','Personal Protective Equipment',
  'Environmental Conditions','Emergency Arrangements','First Aid and Welfare',
  'Communications','Briefing Confirmation','Authority to Start Work',
  'Monitoring and Changes','Worksite Clearance','Handback and Sign-Off'
];
const options = <List<String>>[
  ['COSS name','Engineering Supervisor name','ES contact number','PICOP name','PICOP contact number','Other'],
  ['ELR','Start mileage','Finish mileage','Access Point / Egress Point','Work description','Other','Blocked lines at site','Open lines at site'],
  ['Possession','Line blockage','Other authorised arrangement','Other','Line Block Authority Number'],
  ['ES MARKER BOARDS','Reference','Adjacent lines','Other'],
  ['Route details','Additional route information','Walking route','Crossing point','Other'],
  ['Site hazards','Control measures / additional details'],
  ['Electrical arrangements','Additional details'],
  ['Plant and equipment selection','Additional details'],
  ['PPE selection','Other'],
  ['Environmental conditions','Additional precautions'],
  ['Emergency contact','Emergency access point','Meeting point','Evacuation route','Nearest A&E hospital (or call 999 in an emergency)','Other'],
  ['Name of First Aider','First Aid Kit Location','Welfare Facilities','Other'],
  ['Mobile phone','Railway radio','Face-to-face','Communication failure','Other'],
  ['Briefing delivered','Questions answered','Understanding confirmed','Other'],
  ['Worksite authority confirmed','Other'],
  ['Conditions changed','Reassessment','Rebrief required','Stop work','Other'],
  ['Machinery separation distance (metres)','Tools and plant clear','Personnel accounted for','Other'],
  ['Time requested to be clear (HH:MM)','Actual clearance time (HH:MM)','Handback confirmed','COSS sign-off','Other']
];

// Common UK track IDs. Additional site-specific IDs can be entered manually.
const trackIds = <String>[
  '1100 — Up Main',
  '1200 — Up Slow',
  '1300 — Up Goods',
  '1400 — Up Single',
  '1500 — Up Loop',
  '1600 — Up Terminal / Bay',
  '1700 — Up Crossover',
  '1800 — Up Other',
  '1900 — Up Siding',
  '2100 — Down Main / Down Fast',
  '2200 — Down Relief / Down Slow',
  '2300 — Down Goods',
  '2400 — Down Single',
  '2500 — Down Loop',
  '2600 — Down Terminal / Bay',
  '2700 — Down Crossover',
  '2800 — Down Other',
  '2900 — Down Siding',
  '3100 — Bi-directional Main / Fast',
  '3200 — Bi-directional Relief / Slow',
  '3300 — Bi-directional Goods',
  '3400 — Bi-directional Single',
  '3500 — Bi-directional Loop',
  '3600 — Bi-directional Other',
  '3700 — Bi-directional Crossover',
  '3900 — Bi-directional Siding'
];

class CossApp extends StatelessWidget {
  const CossApp({super.key});
  @override Widget build(BuildContext context) => MaterialApp(
    builder: (context, child) => _LaunchEye(child: child!),
    title: 'COSS Brief Pro', theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xffd8a93b), brightness: Brightness.dark),
      scaffoldBackgroundColor: const Color(0xff13232c), useMaterial3: true),
    home: const BriefingHome());
}
class BriefQuestion {
  const BriefQuestion(this.question, this.answer);
  final String question;
  final String answer;
}

class BriefingHome extends StatefulWidget {
  const BriefingHome({super.key, this.trainingExample = false});
  final bool trainingExample;
  @override State<BriefingHome> createState() => _BriefingHomeState();
}
class _BriefingHomeState extends State<BriefingHome> with WidgetsBindingObserver {
  @override void initState(){super.initState();WidgetsBinding.instance.addObserver(this);if(widget.trainingExample){populateExample();}else{load();}}
  @override void dispose(){resetHoldTimer?.cancel();WidgetsBinding.instance.removeObserver(this);for(final controller in controllers.values){controller.dispose();}hornPlayer.dispose();eventPlayer.dispose();eventRecorder.dispose();super.dispose();}
  @override void didChangeAppLifecycleState(AppLifecycleState state){if(loaded && !resetting && (state==AppLifecycleState.inactive || state==AppLifecycleState.paused)){save();}}
  final AudioPlayer hornPlayer = AudioPlayer();
  final AudioRecorder eventRecorder = AudioRecorder();
  final AudioPlayer eventPlayer = AudioPlayer();
  final List<Map<String,String>> shiftEvents = [];
  bool recordingEvent = false;
  DateTime? recordingStartedAt;
  String? recordingPath;
  final Map<String,String> notes = {};
  final Map<String,TextEditingController> controllers = {};
  Future<void> pendingSave = Future<void>.value();
  final Set<String> crossed = {};
  DateTime? workStartedAt;
  DateTime? offSiteAt;
  String formatWorkTime(DateTime value) => '${value.day.toString().padLeft(2,'0')}/${value.month.toString().padLeft(2,'0')}/${value.year} ${value.hour.toString().padLeft(2,'0')}:${value.minute.toString().padLeft(2,'0')}';
  List<String?> diagramPaths = <String?>[null, null, null];
  List<BriefQuestion> safetyQuestions = <BriefQuestion>[];
  bool preview = false;
  bool loaded = false;
  bool resetting = false;
  Timer? resetHoldTimer;
  String keyFor(int i,int j) => '$i:$j';

  void openExampleBrief() {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => const BriefingHome(trainingExample: true),
    ));
  }
  void populateExample() {
    notes.addAll(const <String,String>{
      '0:0': "Anthony Horbury — historical training example",
      '0:1': "S. Whiting — historical training example",
      '0:2': "Not for live use — verify ES contact before work",
      '1:1': "Not supplied — verify before operational use",
      '1:2': "Not supplied — verify before operational use",
      '1:0': "LEC2 — historical briefing example",
      '1:3': "Tesco access — historical example, not verified for current use",
      '1:4': "Rail lipping removal using a lipping machine and hand tools",
      '1:6': "Historical example wording: ALL LINES AT SITE ARE BLOCKED UNDER SAFEGUARD",
      '2:0': "Safeguarded worksite example — no live authority granted",
      '3:0': "ES marker boards — historical example; limits not verified",
      '4:0': "Tesco access — historical example, not verified for current use",
      '4:1': "Tesco access — historical example, not verified for current use",
      '5:1': "Wet and slippery underfoot; slips, trips and falls",
      '5:5': "Welding flash — protect eyes and avoid exposure",
      '6:0': "OLE treated as live in the example; actual status must be verified",
      '6:1': "Nine-foot rule — applicability must be confirmed against current rules",
      '7:9': "Hand tools",
      '7:10': "Lipping machine",
      '8:0': "High-visibility clothing",
      '8:1': "Safety footwear",
      '8:2': "Helmet",
      '8:3': "Gloves",
      '8:4': "Eye protection",
      '8:5': "Hearing protection",
      '9:0': "Wet conditions and slippery walking surfaces",
      '10:0': "999 in a real emergency; do not call during this exercise",
      '11:0': "Anthony Horbury — historical example; verify before work",
      '11:1': "First aid kit in the COSS bag",
      '12:0': "Mobile phone — verify ES and ECO contact details before work",
      '12:2': "Face-to-face briefing",
      '12:3': "Stop work if safe communication cannot be maintained",
      '13:0': "Reading exercise only",
      '13:1': "Invite questions from the team",
      '13:2': "Check understanding before any real work",
      '14:0': "NOT GRANTED — TRAINING ONLY",
      '14:1': "No actual authority",
      '15:0': "Stop and report changed conditions",
      '15:1': "Reassess the safe system of work",
      '15:2': "Rebrief the team before restarting",
      '15:3': "Stop work if unsafe",
      '16:1': "Check tools and plant are clear",
      '16:2': "Account for all personnel",
      '17:2': "No actual handback",
      '17:3': "Not signed — training only",
    });
    for(var i=0;i<headings.length;i++) {
      for(var j=0;j<options[i].length;j++) {
        final k=keyFor(i,j);
        if(!notes.containsKey(k)) crossed.add(k);
      }
    }
    loaded=true;
  }
  void beginResetHold() {
    if (resetting || resetHoldTimer != null) return;
    resetHoldTimer = Timer(const Duration(seconds: 5), () {
      resetHoldTimer = null;
      if (mounted) unawaited(confirmFullReset());
    });
  }

  void cancelResetHold() {
    resetHoldTimer?.cancel();
    resetHoldTimer = null;
  }

  Future<void> confirmFullReset() async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset Entire Briefing?'),
        content: const Text(
          'Reset the entire COSS briefing? All entered information and diagram markings will be cleared.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('CANCEL')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('YES, RESET EVERYTHING')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => resetting = true);
    try {
      await pendingSave.catchError((Object error) {
        debugPrint('Pending save before reset failed: $error');
      });
      final oldPaths = List<String?>.from(diagramPaths);
      final p = await SharedPreferences.getInstance();
      for (var i = 0; i < 3; i++) {
        await p.remove('diagram_ink_${i + 1}');
      }
      await p.remove('diagram_ink');

      for (final controller in controllers.values) {
        controller.dispose();
      }
      controllers.clear();
      notes.clear();
      shiftEvents.clear();
      crossed.clear();
      for(var i=0;i<options.length;i++){
        for(var j=0;j<options[i].length;j++){crossed.add(keyFor(i,j));}
      }
      workStartedAt = null;
      offSiteAt = null;

      for (final oldPath in oldPaths.whereType<String>()) {
        await FileImage(File(oldPath)).evict();
        final oldFile = File(oldPath);
        if (await oldFile.exists()) await oldFile.delete();
      }
      if (!mounted) return;
      setState(() {
        diagramPaths = <String?>[null, null, null];
        preview = false;
      });
      await save();
      if (!mounted) return;
      setState(() => resetting = false);
      await playBriefingHorn();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Briefing reset successfully')));
      }
    } catch (error) {
      if (mounted) {
        setState(() => resetting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not reset briefing: $error')));
      }
    }
  }

  Widget resetButton({bool compact = false}) => Tooltip(
    message: 'Hold for 5 seconds to reset the entire briefing',
    child: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) => beginResetHold(),
      onPointerUp: (_) => cancelResetHold(),
      onPointerCancel: (_) => cancelResetHold(),
      child: compact
        ? IconButton(
            onPressed: () {},
            tooltip: 'Reset briefing',
            icon: Image.asset(
              'Screenshot_20261101_142524_com_google_android_googlequicksearchbox_GoogleAppActivi_edit_959661593088761.jpg',
              width: 42,
              height: 42,
              fit: BoxFit.contain,
            ))
        : SizedBox(
            width: double.infinity,
            height: 64,
            child: FilledButton.tonal(
              onPressed: () {},
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Image.asset('Screenshot_20261101_142524_com_google_android_googlequicksearchbox_GoogleAppActivi_edit_959661593088761.jpg',
                    width: 56, height: 56, fit: BoxFit.contain),
                  const SizedBox(width: 12),
                  const Flexible(
                    child: Text('HOLD FOR 5 SECONDS TO RESET BRIEFING',
                      textAlign: TextAlign.center),
                  ),
                ],
              ),
            ),
          ),
    ),
  );
  Future<void> load() async {
    final p=await SharedPreferences.getInstance();
    final dir=await getApplicationDocumentsDirectory();
    final file=File('${dir.path}/briefing_draft.json');
    final saved=await file.exists()?await file.readAsString():p.getString('briefing');
    if(saved!=null) {
      try {
        final data=jsonDecode(saved) as Map<String,dynamic>;
        notes.addAll((data['notes'] as Map).map((k,v)=>MapEntry(k.toString(),v.toString())));
        crossed.addAll((data['crossed'] as List).map((v)=>v.toString()));
        workStartedAt = DateTime.tryParse(data['workStartedAt']?.toString() ?? '');
        offSiteAt = DateTime.tryParse(data['offSiteAt']?.toString() ?? '');
        final storedEvents = data['shiftEvents'];
        if(storedEvents is List){for(final item in storedEvents){if(item is Map){shiftEvents.add(item.map((k,v)=>MapEntry(k.toString(),v.toString())));}}}
        diagramPaths = <String?>[null, null, null];
        final savedPaths = data['diagramPaths'];
        if (savedPaths is List) {
          for (var i = 0; i < savedPaths.length && i < 3; i++) {
            diagramPaths[i] = savedPaths[i] as String?;
          }
        } else {
          // Migrate a briefing saved by an earlier one-diagram version.
          diagramPaths[0] = data['diagramPath'] as String?;
        }
      } catch (_) {}
    }
    // Fresh and legacy drafts show no ticks unless an option has saved content.
    // Preserve previous deliberate exclusions and entered values.
    for(var i=0;i<options.length;i++){
      for(var j=0;j<options[i].length;j++){
        final k=keyFor(i,j);
        if((notes[k]??'').trim().isEmpty) crossed.add(k);
      }
    }
    for(final entry in notes.entries){controllers[entry.key]=TextEditingController(text:entry.value);}
    if(mounted)setState(()=>loaded=true);
  }
  Future<void> save() {
    if(widget.trainingExample) return Future<void>.value();
    final snapshot=jsonEncode({
      'notes':notes,
      'crossed':crossed.toList(),
      'workStartedAt':workStartedAt?.toIso8601String(),
      'offSiteAt':offSiteAt?.toIso8601String(),
      'shiftEvents':shiftEvents,
      'diagramPaths':diagramPaths,
      // Keep the first photo available to earlier app versions.
      'diagramPath':diagramPaths.first,
    });
    pendingSave=pendingSave.catchError((Object error){debugPrint('Previous save failed: $error');}).then((_) async {
      final p=await SharedPreferences.getInstance();
      final dir=await getApplicationDocumentsDirectory();
      final file=File('${dir.path}/briefing_draft.json');
      final temp=File('${file.path}.tmp');
      await temp.writeAsString(snapshot,flush:true);
      await temp.rename(file.path);
      final ok=await p.setString('briefing',snapshot);
      if(!ok) throw StateError('Briefing save failed');
    });
    return pendingSave;
  }
  Future<void> archiveBriefing() async {
    if(widget.trainingExample) return;
    if(!loaded || resetting) return;
    if(recordingEvent){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Stop and save the recording before archiving')));return;}
    try {
      await save();
      final dir=await getApplicationDocumentsDirectory();
      final folder=Directory('${dir.path}/saved_briefings');
      await folder.create(recursive:true);
      final id=DateTime.now().microsecondsSinceEpoch;
      final paths=<String?>[];
      final p=await SharedPreferences.getInstance();
      final ink=<String?>[];
      for(var i=0;i<diagramPaths.length;i++){
        final path=diagramPaths[i];
        paths.add(path==null?null:(await File(path).copy('${folder.path}/${id}_$i.jpg')).path);
        ink.add(p.getString('diagram_ink_${i+1}') ?? (i==0?p.getString('diagram_ink'):null));
      }
      final archivedEvents=<Map<String,String>>[];
      for(var i=0;i<shiftEvents.length;i++){
        final event=Map<String,String>.from(shiftEvents[i]);
        final original=event['audioPath'];
        if(original!=null && await File(original).exists()){
          final destination='${folder.path}/${id}_event_${i+1}.m4a';
          event['audioPath']=(await File(original).copy(destination)).path;
        }
        archivedEvents.add(event);
      }
      final file=File('${folder.path}/$id.json');
      final temp=File('${file.path}.tmp');
      await temp.writeAsString(jsonEncode({'date':DateTime.now().toIso8601String(),'notes':notes,'crossed':crossed.toList(),'diagramPaths':paths,'ink':ink,'shiftEvents':archivedEvents,'workStartedAt':workStartedAt?.toIso8601String(),'offSiteAt':offSiteAt?.toIso8601String()}),flush:true);
      await temp.rename(file.path);
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Briefing saved on this device')));
    } catch(error) {
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Save failed: $error')));
    }
  }
  Future<void> showSavedBriefings() async {
    final dir=await getApplicationDocumentsDirectory();
    final folder=Directory('${dir.path}/saved_briefings');
    final files=await folder.exists()?await folder.list().where((f)=>f is File && f.path.endsWith('.json')).cast<File>().toList():<File>[];
    files.sort((a,b)=>b.path.compareTo(a.path));
    if(!mounted)return;
    await showDialog<void>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('Saved Briefings'),
      content:SizedBox(width:500,child:files.isEmpty?const Text('No saved briefings yet'):ListView(shrinkWrap:true,children:files.map((file){
        final data=jsonDecode(file.readAsStringSync()) as Map<String,dynamic>;
        final values=data['notes'] as Map;
        return ListTile(title:Text('${values['1:0']??'Briefing'}'),subtitle:Text('${data['date']}'),onTap:(){
          Navigator.pop(ctx);
          showDialog<void>(context:context,builder:(detail)=>AlertDialog(title:const Text('Saved briefing — read only'),content:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            for(var i=0;i<headings.length;i++) for(var j=0;j<options[i].length;j++) if(values[keyFor(i,j)]!=null && !(data['crossed'] as List).contains(keyFor(i,j))) Text('${options[i][j]}: ${values[keyFor(i,j)]}'),
            for(final event in ((data['shiftEvents'] as List?)??[]) ) if(event is Map) Text('Voice event: ${event['timestamp']??''} — ${event['note']??''} (audio archived separately)'),
            for(final path in (data['diagramPaths'] as List).whereType<String>()) if(File(path).existsSync()) Image.file(File(path)),
          ])),actions:[TextButton(onPressed:()=>Navigator.pop(detail),child:const Text('Close'))]));
        });
      }).toList())),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Close'))]));
  }
  // Play the user's supplied rocket sound when opening the written briefing or after reset.
  Future<void> playBriefingHorn() async {
    try {
      await hornPlayer.stop();
      await hornPlayer.setReleaseMode(ReleaseMode.stop);
      await hornPlayer.setVolume(0.5);
      final audioData = await rootBundle.load('mixkit-fast-rocket-whoosh-1714.wav');
      final audioBytes = audioData.buffer.asUint8List(
        audioData.offsetInBytes,
        audioData.lengthInBytes,
      );
      final tempDirectory = await getTemporaryDirectory();
      final rocketFile = File('${tempDirectory.path}/mixkit-fast-rocket-whoosh-1714.wav');
      await rocketFile.writeAsBytes(audioBytes, flush: true);
      await hornPlayer.play(DeviceFileSource(rocketFile.path), volume: 0.5);
    } catch(error) {
      debugPrint('Rocket sound unavailable: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not play rocket sound: $error')),
        );
      }
    }
  }
  Future<void> pickDiagram(int index) async {
    try {
      final image=await ImagePicker().pickImage(source:ImageSource.gallery);
      if(image==null)return;
      final dir=await getApplicationDocumentsDirectory();
      // Unique, numbered files keep each diagram separate and avoid stale image cache entries.
      final saved=await File(image.path).copy(
        '${dir.path}/five_mile_diagram_${index + 1}_${DateTime.now().microsecondsSinceEpoch}.jpg');
      final p=await SharedPreferences.getInstance();
      await p.remove('diagram_ink_${index + 1}');
      if(index==0) await p.remove('diagram_ink'); // Remove legacy first-diagram markings.
      if(!mounted)return;
      final oldPath=diagramPaths[index];
      if(oldPath!=null) await FileImage(File(oldPath)).evict();
      if(!mounted)return;
      setState(()=>diagramPaths[index]=saved.path);
      imageCache.clear();
      imageCache.clearLiveImages();
      await save();
      if(mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content:Text('Diagram ${index + 1} uploaded successfully')));
      }
      if(oldPath!=null && oldPath!=saved.path) {
        final oldFile=File(oldPath);
        if(await oldFile.exists()) {await oldFile.delete();}
      }
    } catch (error) {
      if(mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content:Text('Could not upload Diagram ${index + 1}: $error')));
      }
    }
  }
  Future<void> removeDiagram(int index) async {
    if(diagramPaths[index]==null)return;
    final confirmed=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:Text('Remove Diagram ${index + 1}?'),
      content:const Text('This removes only this diagram and its pen markings. Other diagrams and briefing details will be kept.'),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),
        TextButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Remove Diagram')),
      ]));
    if(confirmed!=true || !mounted)return;
    final oldPath=diagramPaths[index];
    setState(()=>diagramPaths[index]=null);
    final p=await SharedPreferences.getInstance();
    await p.remove('diagram_ink_${index + 1}');
    if(index==0) await p.remove('diagram_ink');
    await save();
    if(oldPath!=null){
      final file=File(oldPath);
      if(await file.exists()) {await file.delete();}
    }
    if(mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content:Text('Diagram ${index + 1} removed')));
    }
  }
  List<BriefQuestion> generateSafetyQuestions() {
    final pool=<BriefQuestion>[];
    // Build questions from safety details actually entered in the briefing.
    for(var i=2;i<headings.length;i++) {
      for(var j=0;j<options[i].length;j++) {
        final key=keyFor(i,j);
        final value=(notes[key]??'').trim();
        final label=options[i][j];
        if(crossed.contains(key) || value.isEmpty || label=='Other') continue;
        pool.add(BriefQuestion(
          'According to this briefing, what is recorded for $label?',
          value,
        ));
      }
    }
    pool.shuffle();
    final questions=pool.take(3).toList();
    // If few details have been entered, fill remaining questions with general
    // safe-response checks rather than inventing site-specific answers.
    final fallback=<BriefQuestion>[
      const BriefQuestion(
        'What should you do if any part of this briefing is unclear?',
        'Ask the COSS to explain it and make sure you understand before work starts.',
      ),
      const BriefQuestion(
        'What should you do if the site conditions change or become unsafe?',
        'Stop and tell the COSS so the arrangements can be reviewed and the team rebriefed.',
      ),
      const BriefQuestion(
        'If an emergency occurs, which arrangements should you follow?',
        'Follow the emergency arrangements recorded in this briefing and contact the named responsible person.',
      ),
      const BriefQuestion(
        'Before starting work, what should you do if the protection or authority is not clear?',
        'Do not start. Check with the COSS and wait until the arrangements are confirmed.',
      ),
    ]..shuffle();
    while(questions.length<3 && fallback.isNotEmpty) {
      questions.add(fallback.removeAt(0));
    }
    return questions;
  }
  void showSafetyAnswer(int index) {
    final item=safetyQuestions[index];
    Navigator.of(context).push(MaterialPageRoute<void>(
      fullscreenDialog:true,
      builder:(ctx)=>Scaffold(
        appBar:AppBar(
          title:const Text('COSS ONLY — ANSWER'),
          actions:[IconButton(
            tooltip:'Close answer',
            onPressed:()=>Navigator.pop(ctx),
            icon:const Icon(Icons.close),
          )],
        ),
        body:SafeArea(child:Center(child:SingleChildScrollView(
          padding:const EdgeInsets.all(24),
          child:ConstrainedBox(
            constraints:const BoxConstraints(maxWidth:800),
            child:Column(mainAxisSize:MainAxisSize.min,children:[
              Text('QUESTION ${index+1}',style:const TextStyle(
                fontSize:22,fontWeight:FontWeight.w900,color:Color(0xFFFFEB3B))),
              const SizedBox(height:16),
              Text(item.question,textAlign:TextAlign.center,
                style:const TextStyle(fontSize:26,fontWeight:FontWeight.bold)),
              const SizedBox(height:36),
              const Text('ANSWER',style:TextStyle(
                fontSize:24,fontWeight:FontWeight.w900,color:Color(0xFFFFEB3B))),
              const SizedBox(height:16),
              Text(item.answer,textAlign:TextAlign.center,
                style:const TextStyle(fontSize:36,fontWeight:FontWeight.w900,color:Colors.amber)),
              const SizedBox(height:24),
              FilledButton.icon(
                onPressed:()=>Navigator.pop(ctx),
                icon:const Icon(Icons.arrow_back),
                label:const Text('BACK TO QUESTIONS'),
              ),
            ]),
          ),
        ))),
      ),
    ));
  }
  void viewDiagram(int index) {
    final path=diagramPaths[index];
    if(path==null || !File(path).existsSync())return;
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder:(context)=>DiagramEditor(path:path,index:index)));
  }
  Widget diagramSlot(int index) {
    final path=diagramPaths[index];
    return Padding(
      padding:const EdgeInsets.only(top:12),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text('Diagram ${index + 1}',style:const TextStyle(
          color:Color(0xFFFFEB3B),fontSize:19,fontWeight:FontWeight.bold)),
        OutlinedButton.icon(onPressed:()=>pickDiagram(index),
          icon:const Icon(Icons.add_photo_alternate_outlined),
          label:Text(path==null?'Upload Diagram ${index + 1}':'Replace Diagram ${index + 1}')),
        if(path!=null) TextButton.icon(onPressed:()=>removeDiagram(index),
          icon:const Icon(Icons.delete_outline),label:const Text('Remove this diagram')),
        if(path!=null && File(path).existsSync()) ...[
          const Text('Double-tap to open. Choose Pen to mark up, or Zoom to pinch in and out.'),
          GestureDetector(onDoubleTap:()=>viewDiagram(index),
            child:Image.file(File(path),key:ValueKey(path),
              height:170,width:double.infinity,fit:BoxFit.contain,gaplessPlayback:false)),
        ],
        const Divider(),
      ]));
  }
  Widget diagramPanel()=>Card(child:Padding(
    padding:const EdgeInsets.all(12),child:Column(
      crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('19. Five-Mile Diagrams',style:TextStyle(
        color:Color(0xFFFFEB3B),fontSize:22,fontWeight:FontWeight.w900)),
      const SizedBox(height:4),
      ...List<Widget>.generate(3, diagramSlot),
    ])));
  Widget lineSelector(int j) {
    final k=keyFor(1,j);
    final label=options[1][j];
    final selected=(notes[k]??'').split(',').map((s)=>s.trim()).where((s)=>s.isNotEmpty).toSet();
    return Card(child:ExpansionTile(
      title:Text(label,style:const TextStyle(color:Color(0xFFFFEB3B),fontSize:21,fontWeight:FontWeight.w900)),
      subtitle:Text(selected.isEmpty?'Tap to select track IDs':selected.join(', ')),
      children:[
        if(j==6) CheckboxListTile(
          title:const Text('Total block safeguarded'),
          value:selected.contains('Total block safeguarded'),
          onChanged:(checked){
            setState((){
              if(checked==true){selected.add('Total block safeguarded');}
              else{selected.remove('Total block safeguarded');}
              notes[k]=selected.join(', ');
              if(selected.isEmpty){crossed.add(k);}else{crossed.remove(k);}
            });
            save();
          }),
        ...trackIds.map((id)=>CheckboxListTile(
          title:Text(id),value:selected.contains(id),
          onChanged:(checked){
            setState((){
              if(checked==true){selected.add(id);}else{selected.remove(id);}
              notes[k]=selected.join(', ');
              if(selected.isEmpty){crossed.add(k);}else{crossed.remove(k);}
            });
            save();
          })),
        Padding(padding:const EdgeInsets.all(12),child:TextFormField(
          key:ValueKey('extra-$k'),
          initialValue:selected.where((id)=>!trackIds.contains(id) && id!='Total block safeguarded').join(', '),
          decoration:const InputDecoration(labelText:'Other track IDs (comma-separated)'),
          onChanged:(value){
            final known=selected.where((id)=>trackIds.contains(id) || id=='Total block safeguarded').toList();
            final extra=value.split(',').map((v)=>v.trim()).where((v)=>v.isNotEmpty);
            setState((){
              notes[k]=[...known,...extra].join(', ');
              if(notes[k]!.isEmpty){crossed.remove(k);}else{crossed.add(k);}
            });
            save();
          }))
      ]));
  }
  // Approved quick-choice menus. These are collapsed until tapped, and start
  // with NO selections. Multiple choices are supported where applicable.
  List<String>? quickChoices(int i,int j) {
    const choices=<String,List<String>>{
      '1:4':['Track inspection','S&C inspection','Rail grinding','Rail changing','Rail defect inspection','Ultrasonic testing','Track maintenance','S&C maintenance','Track patrolling','Vegetation clearance','Surveying','Other'],
      '2:0':['Safeguarded possession','Separated possession','Single line possession'],
      '2:1':['Line blockage without additional protection','Line blockage with additional protection'],
      '4:2':['Designated walking route','Up cess','Down cess','Within blocked lines','Other'],
      '4:3':['No crossing required','Designated crossing point','Other authorised crossing arrangement'],
      '5:0':['Moving trains','Moving engineering trains','On-track plant (OTP)','Uneven ballast','Slips / trips / falls','Limited clearance','Noise','Poor visibility','Moving points','Manual handling','Wet / icy conditions','Steep embankments','Bridges / tunnels','Vegetation','Trailing cables / equipment','Dust / flying particles','Other'],
      '6:0':['Non-electrified area','25,000 V OLE','Nine-foot rule (verify applicability)','DC third rail','Permits are on my person','Other'],
      '7:0':['RRV','On-track machine','MEWP (Mobile Elevating Work Platform)','Excavator','Rail grinder','Rail saw','Impact wrench','Generator','Lighting tower','Hand tools','Other'],
      '8:0':['All PPE required','Air-fed mask','Anti-vibration gloves','Other'],
      '9:0':['Dry / clear','Rain','Snow / ice','Strong winds','Fog','Poor lighting','Extreme heat','Flooding','Other'],
    };
    return choices[keyFor(i,j)];
  }
  Widget field(int i,int j) {
    final k=keyFor(i,j), label=options[i][j], selected=!crossed.contains(k);
    final choices=quickChoices(i,j);
    if(choices!=null) {
      final chosen=(notes[k]??'').split(' | ').where((v)=>v.trim().isNotEmpty).toSet();
      return Padding(padding:const EdgeInsets.symmetric(vertical:5),child:Container(
        decoration:BoxDecoration(color:Colors.white,border:Border.all(color:const Color(0xFFD8A93B),width:2),borderRadius:BorderRadius.circular(10)),
        child:Theme(data:Theme.of(context).copyWith(dividerColor:Colors.transparent,unselectedWidgetColor:Colors.black54),
          child:ExpansionTile(
            iconColor:const Color(0xFF9B741B),collapsedIconColor:const Color(0xFF9B741B),
            title:Text(label,style:const TextStyle(color:Colors.black,fontWeight:FontWeight.bold)),
            subtitle:Text(chosen.isEmpty?'Tap to choose — nothing selected':chosen.join(', '),style:const TextStyle(color:Colors.black87)),
            children:choices.map((choice)=>CheckboxListTile(
              title:Text(choice,style:const TextStyle(color:Colors.black)),
              value:chosen.contains(choice),activeColor:const Color(0xFFD8A93B),checkColor:Colors.black,
              onChanged:(checked){
                setState((){
                  if(checked==true){chosen.add(choice);}else{chosen.remove(choice);}
                  notes[k]=choices.where(chosen.contains).join(' | ');
                  if(chosen.isEmpty){crossed.add(k);}else{crossed.remove(k);}
                });
                save();
              })).toList()))));
    }
    if(i==3 && j==0) {
      return const Padding(padding:EdgeInsets.symmetric(vertical:12),child:Text(
        'ES MARKER BOARDS',style:TextStyle(color:Colors.yellow,fontSize:20,fontWeight:FontWeight.bold)));
    }
    return Padding(padding:const EdgeInsets.symmetric(vertical:6),child:Row(
      crossAxisAlignment:CrossAxisAlignment.start,children:[
        IconButton(tooltip:selected?'Deselect option':'Select option',
          onPressed:(){setState((){if(selected){crossed.add(k);}else{crossed.remove(k);}});save();},
          icon:Icon(selected?Icons.check_box:Icons.check_box_outline_blank,color:selected?Colors.greenAccent:Colors.white54)),
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(label,style:TextStyle(color:selected?Colors.amber:Colors.white70,fontWeight:selected?FontWeight.bold:FontWeight.normal)),
          if(selected) TextFormField(key:ValueKey('field-$k'),controller:controllers.putIfAbsent(k,()=>TextEditingController(text:notes[k]??'')),
            maxLines:null,decoration:InputDecoration(hintText:label=='Other'?'Enter other details':'Enter verified details',isDense:true),
            onChanged:(v){notes[k]=v;save();})
        ]))
      ]));
  }
  @override Widget build(BuildContext context) => Scaffold(
    appBar:AppBar(title:Text(widget.trainingExample?'TRAINING EXAMPLE':'COSS Brief Pro'),actions:[
      if(!widget.trainingExample) ...[
      resetButton(compact:true),
      IconButton(tooltip:'Saved Briefings',onPressed:loaded && !resetting?showSavedBriefings:null,icon:const Icon(Icons.folder_open)),
      IconButton(tooltip:'Save Briefing',onPressed:loaded && !resetting?archiveBriefing:null,icon:const Icon(Icons.save_outlined))
      ]
    ]),
    body:!loaded?const Center(child:CircularProgressIndicator()):resetting?const Center(child:CircularProgressIndicator()):preview?buildPreview():buildEditor(),
    bottomNavigationBar:SafeArea(child:Padding(padding:const EdgeInsets.all(12),
      child:FilledButton.icon(onPressed:() async {
        final opening = !preview;
        if (opening) {
          unawaited(playBriefingHorn());
          setState(() {
            safetyQuestions=generateSafetyQuestions();
            preview=true;
          });
        } else {
          setState(() {
            preview=false;
          });
        }
        await save();
      },
        icon:Icon(preview?Icons.edit:Icons.article),label:Text(preview?'Back to Edit':'ENTER – Written Briefing')))));
  Future<void> toggleEventRecording() async {
    if(recordingEvent){
      try {
        final path=await eventRecorder.stop();
        if(!mounted)return;
        setState((){
          recordingEvent=false;
          if(path!=null && path.isNotEmpty){
            shiftEvents.add({'timestamp':recordingStartedAt!.toIso8601String(),'audioPath':path,'note':''});
          }
          recordingStartedAt=null;
          recordingPath=null;
        });
        await save();
      }catch(e){
        if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Could not save recording: $e')));
      }
      return;
    }
    if(shiftEvents.length>=10)return;
    try {
      if(!await eventRecorder.hasPermission()){
        if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Microphone permission required')));
        return;
      }
      final now=DateTime.now();
      final dir=Directory('${(await getApplicationDocumentsDirectory()).path}/shift_recordings');
      await dir.create(recursive:true);
      final path='${dir.path}/event_${now.microsecondsSinceEpoch}.m4a';
      await eventRecorder.start(const RecordConfig(encoder:AudioEncoder.aacLc),path:path);
      if(mounted)setState((){recordingEvent=true;recordingStartedAt=now;recordingPath=path;});
    }catch(e){
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Recording failed: $e')));
    }
  }
  Widget shiftRecordingPanel()=>Card(child:Padding(
    padding:const EdgeInsets.all(14),
    child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('Shift Recording & Event Log',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold,color:Colors.amber)),
      const Text('Up to 10 separate timestamped voice recordings. Inform those being recorded and follow your employer\'s recording policy.'),
      const SizedBox(height:8),
      FilledButton.icon(
        onPressed:recordingEvent || shiftEvents.length<10 ? toggleEventRecording : null,
        icon:Icon(recordingEvent?Icons.stop_circle:Icons.mic),
        label:Text(recordingEvent?'STOP & SAVE RECORDING':'RECORD EVENT (${shiftEvents.length}/10)')),
      if(recordingEvent)Text('Recording since ${formatWorkTime(recordingStartedAt!)}',style:const TextStyle(color:Colors.redAccent)),
      ...List.generate(shiftEvents.length,(i){
        final event=shiftEvents[i];
        final time=DateTime.tryParse(event['timestamp']??'');
        return Card(child:Padding(padding:const EdgeInsets.all(8),child:Column(
          crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text('Event ${i+1} — ${time==null?'Time unavailable':formatWorkTime(time)}'),
            Row(children:[
              IconButton(tooltip:'Play recording',onPressed:()async{
                final path=event['audioPath'];
                if(path==null || !await File(path).exists()){
                  if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Audio file unavailable')));
                  return;
                }
                await eventPlayer.stop();
                await eventPlayer.play(DeviceFileSource(path));
              },icon:const Icon(Icons.play_circle)),
              IconButton(tooltip:'Stop playback',onPressed:()async=>eventPlayer.stop(),icon:const Icon(Icons.stop)),
              const Expanded(child:Text('Voice recording saved')),
            ]),
            TextFormField(
              initialValue:event['note']??'',
              decoration:const InputDecoration(labelText:'Event notes (optional)'),
              onChanged:(value){event['note']=value;save();},
            ),
          ])));
      }),
    ]),
  ));
  Widget buildEditor()=>ListView(padding:const EdgeInsets.all(12),children:[
    Align(alignment:Alignment.centerRight,child:Image.asset('assets/think_atlas.gif', width: 64, height: 42, semanticLabel: 'Think Atlas')),
    SizedBox(height:138,child:ClipRRect(borderRadius:BorderRadius.circular(16),child:Image.asset(
      'Screenshot_20261031_104232_com_openai_chatgpt_MainActivity_edit_903578487073645.jpg',
      width:double.infinity,fit:BoxFit.cover,alignment:Alignment.center,
      errorBuilder:(context,error,stackTrace)=>const Center(child:Text('Train image unavailable'))))),
    const Padding(padding:EdgeInsets.symmetric(vertical:8,horizontal:4),child:Text(
      'Draft briefing only — verify safety arrangements before work.',
      style:TextStyle(fontSize:12,color:Colors.amber))),
    if(widget.trainingExample) const Text('TRAINING EXAMPLE — NOT FOR OPERATIONAL USE',style:TextStyle(color:Colors.amber,fontWeight:FontWeight.bold)) else FilledButton.icon(onPressed:openExampleBrief,icon:const Icon(Icons.school),label:const Text('LOAD EXAMPLE BRIEF')),
    ...List.generate(headings.length,(i)=>Card(child:ExpansionTile(
      title:Text('${i+1}. ${headings[i]}', style:const TextStyle(color:Color(0xFFFFEB3B),fontSize:22,fontWeight:FontWeight.w900)),
      children:[Padding(padding:const EdgeInsets.all(12),child:Column(
        children:(i==1 ? <int>[0,6,7,1,2,3,4,5] : List<int>.generate(options[i].length,(j)=>j)).map((j)=>(i==1 && (j==6 || j==7))?lineSelector(j):field(i,j)).toList()))]))),
    if(!widget.trainingExample) shiftRecordingPanel(),
    if(!widget.trainingExample) Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      const Text('Start work / Time off site',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold,color:Colors.amber)),
      const SizedBox(height:8),
      FilledButton.icon(
        onPressed:workStartedAt!=null?null:() async {
          final confirmed=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
            title:const Text('Confirm permission to start'),
            content:const Text('Only record the start time after you have confirmed the required authority and protection arrangements. This button does not grant authority.'),
            actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Confirm authority'))]));
          if(confirmed==true && mounted){setState(()=>workStartedAt=DateTime.now());await save();}
        },
        icon:const Icon(Icons.play_arrow),label:const Text('Permission to Start Work')),
      Text(workStartedAt==null?'Start time not recorded':'Start: ${formatWorkTime(workStartedAt!)}'),
      const SizedBox(height:12),
      FilledButton.tonalIcon(
        onPressed:workStartedAt==null || offSiteAt!=null?null:() async {
          final confirmed=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
            title:const Text('Confirm site is clear'),
            content:const Text('Confirm all personnel are off site. This does not replace any required handback or worksite clearance procedure.'),
            actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Record off-site time'))]));
          if(confirmed==true && mounted){setState(()=>offSiteAt=DateTime.now());await save();}
        },
        icon:const Icon(Icons.access_time),label:const Text('Time Off Site')),
      Text(offSiteAt==null?'Off-site time not recorded':'Off site: ${formatWorkTime(offSiteAt!)}'),
      if(workStartedAt!=null && offSiteAt!=null) Text('Elapsed: ${offSiteAt!.difference(workStartedAt!).inMinutes ~/ 60}h ${offSiteAt!.difference(workStartedAt!).inMinutes % 60}m'),
    ]))),
    if(!widget.trainingExample) diagramPanel()
  ]);
  // Spoken presentation is deterministic and offline: every saved active item
  // appears verbatim, without AI inventing or dropping safety-critical details.
  Future<void> enhanceBriefing() async {
    final original = <String>[];
    final compact = <String>[];
    for (var i=0;i<headings.length;i++) {
      for (var j=0;j<options[i].length;j++) {
        final k=keyFor(i,j);
        final v=(notes[k]??'').trim();
        if (!crossed.contains(k)&&v.isNotEmpty) {
          original.add('${headings[i]} — ${options[i][j]}: $v');
          compact.add('${options[i][j]}: $v');
        }
      }
    }
    if(original.isEmpty)return;
    final source=original.join('\n');
    final mode = await showDialog<String>(context:context,builder:(ctx)=>SimpleDialog(
      title:const Text('Choose briefing method'),
      children:[
        SimpleDialogOption(onPressed:()=>Navigator.pop(ctx,'auto'),child:const Text('Automatic — local AI or offline')),
        SimpleDialogOption(onPressed:()=>Navigator.pop(ctx,'local'),child:const Text('Local AI — where supported')),
        SimpleDialogOption(onPressed:()=>Navigator.pop(ctx,'offline'),child:const Text('Offline briefing — no internet required')),
        SimpleDialogOption(onPressed:()=>Navigator.pop(ctx,'short'),child:const Text('Short briefing — compact offline summary')),
        SimpleDialogOption(onPressed:()=>Navigator.pop(ctx,'spoken'),child:const Text('As spoken — AI wording')),
        const ListTile(enabled:false,title:Text('Online AI'),subtitle:Text('Not configured yet')),
      ]));
    if(!mounted || mode==null)return;
    final offline = 'Hello everyone. I’ll run through the recorded briefing arrangements.\n\n$source\n\nPlease ask about anything that is unclear before work starts.';
    final shortBrief = compact.join('\n\n');
    var usedOffline = mode=='offline' || mode=='short';
    final enhancement = () async {
      if(mode=='short')return shortBrief;
      if(mode=='offline')return offline;
      try {
        final result=await const MethodChannel('think_atlas/local_ai')
          .invokeMethod<String>('enhance', {'text': source})
          .timeout(const Duration(seconds:30));
        if(result!=null && result.trim().isNotEmpty)return result;
      } catch (_) {
        // Unsupported devices and unavailable models use the original data.
      }
      usedOffline=true;
      return offline;
    }();
    await showDialog<void>(context:context,builder:(ctx)=>AlertDialog(
      title:Text(widget.trainingExample?'TRAINING EXAMPLE — AI wording':'Experimental AI wording assistant'),
      content: SizedBox(width:600,child:FutureBuilder<String?>(
        future:enhancement,
        builder:(context,snapshot){
          if(snapshot.connectionState!=ConnectionState.done)return const Column(mainAxisSize:MainAxisSize.min,children:[CircularProgressIndicator(),Text('Preparing briefing — offline fallback is available')]);
          if(snapshot.hasError || snapshot.data==null || snapshot.data!.trim().isEmpty) {
            return Text(snapshot.error is TimeoutException
              ? 'Local AI did not respond within two minutes. Return to the original briefing and try again later. The model may still be preparing.'
              : 'Local AI unavailable on this device. Your original briefing is unchanged.');
          }
          return SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(mode=='short'?'SHORT BRIEFING — REVIEW REQUIRED':usedOffline?'OFFLINE BRIEFING — REVIEW REQUIRED':'UNVERIFIED AI DRAFT — NOT AUTHORITY TO WORK',style:const TextStyle(color:Colors.amber,fontWeight:FontWeight.bold)),
            SelectableText(snapshot.data!),
            const Divider(),
            const Text('ORIGINAL RECORDED INFORMATION'),
            SelectableText(source),
            const Text('Check every detail. Only the original briefing remains in the app; generated wording is not saved or approved.')
          ]));
        })),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('RETURN TO ORIGINAL'))],
    ));
  }
  Widget _briefingDashboard() {
    String value(int i, int j) {
      final k = keyFor(i,j);
      final v = (notes[k] ?? '').trim();
      return crossed.contains(k) || v.isEmpty ? 'Not entered' : v;
    }
    Widget panel(Widget child) => Container(
      margin: const EdgeInsets.only(bottom:12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors:[Color(0xff25221b),Color(0xff080808)]),
        border: Border.all(color:const Color(0xffd9aa48),width:1.5),
        borderRadius: BorderRadius.circular(18)),
      child: child);
    Widget field(String label,String data) => Padding(
      padding:const EdgeInsets.symmetric(vertical:4),
      child: Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Expanded(child:Text(label,style:const TextStyle(color:Colors.amber,fontWeight:FontWeight.bold))),
        Expanded(flex:2,child:Text(data,style:const TextStyle(color:Colors.white))),
      ]));
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      panel(const Column(children:[
        Icon(Icons.train,color:Colors.amber,size:36),
        Text('COSS BRIEFING',textAlign:TextAlign.center,style:TextStyle(color:Colors.amber,fontSize:30,fontWeight:FontWeight.w900)),
        Text('COMPILED BRIEFING • DRAFT',style:TextStyle(color:Colors.white70)),
      ])),
      panel(const Wrap(alignment:WrapAlignment.spaceEvenly,spacing:12,runSpacing:8,children:[
        Text('1  Compile',style:TextStyle(color:Colors.amber)),
        Text('2  AI Enhance',style:TextStyle(color:Colors.amber)),
        Text('3  Review',style:TextStyle(color:Colors.white70)),
        Text('4  Deliver',style:TextStyle(color:Colors.white70)),
      ])),
      panel(Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        const Text('Compiled Briefing Summary',style:TextStyle(color:Colors.amber,fontSize:20,fontWeight:FontWeight.bold)),
        const Divider(color:Colors.amber),
        field('COSS',value(0,0)),
        field('ELR',value(1,0)),
        field('Start mileage',value(1,1)),
        field('Finish mileage',value(1,2)),
        field('Access / egress',value(1,3)),
        field('Work activity',value(1,4)),
        field('Protection limits',value(3,0)),
      ])),
      panel(const Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text('✦  Enhance Your Briefing with AI',style:TextStyle(color:Colors.amber,fontSize:20,fontWeight:FontWeight.bold)),
        SizedBox(height:8),
        Text('Improve wording and flow. Compare every detail with the original before delivery.',style:TextStyle(color:Colors.white)),
      ])),
    ]);
  }

  Widget buildPreview()=>ListView(padding:const EdgeInsets.all(16),children:[
    _briefingDashboard(),
    if(shiftEvents.isNotEmpty) Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('Shift event log',style:TextStyle(fontWeight:FontWeight.bold)),...shiftEvents.asMap().entries.map((e)=>Text('Event ${e.key+1}: ${e.value['timestamp']??''} — ${e.value['note']??''} (audio saved separately)'))]))),
    const Text('COSS SAFETY BRIEFING – DRAFT',style:TextStyle(fontSize:22,fontWeight:FontWeight.bold)),
    const SizedBox(height:8),
    const Text('Demonstration / draft only. Check all details against the approved briefing and current site arrangements. Not authority to work.',style:TextStyle(color:Colors.amber)),
    const SizedBox(height:12),
    if(widget.trainingExample) const Text('TRAINING EXAMPLE — NOT FOR OPERATIONAL USE',style:TextStyle(color:Colors.amber,fontWeight:FontWeight.bold)),
    if(!widget.trainingExample) FilledButton.icon(onPressed:archiveBriefing,icon:const Icon(Icons.save),label:const Text('SAVE BRIEFING')),
    const SizedBox(height:8),
    FilledButton.icon(onPressed:enhanceBriefing,style:FilledButton.styleFrom(backgroundColor:Colors.amber,foregroundColor:Colors.black),icon:const Icon(Icons.auto_awesome),label:const Text('GENERATE SMART BRIEFING')),
    const SizedBox(height:18),
    Text('Morning everyone, I’m ${(notes[keyFor(0,0)]??'').trim().isEmpty ? '[COSS name not entered]' : notes[keyFor(0,0)]!.trim()}, your COSS today. I’ll run through the arrangements. You can ask questions during the briefing or at the end.'),
    ...List.generate(headings.length,(i){
      final active=<String>[];
      for(var j=0;j<options[i].length;j++){
        final k=keyFor(i,j);
        final value=(notes[k]??'').trim();
        if(crossed.contains(k)||value.isEmpty)continue;
        // Preserve the exact saved value; only shorten surrounding wording.
        active.add('${options[i][j]}: $value');
      }
      if(active.isEmpty)return const SizedBox.shrink();
      return Padding(padding:const EdgeInsets.only(top:16),child:Column(
        crossAxisAlignment:CrossAxisAlignment.start,children:[
          Container(width:double.infinity,padding:const EdgeInsets.symmetric(horizontal:12,vertical:9),decoration:BoxDecoration(color:const Color(0xFFFFEB3B),borderRadius:BorderRadius.circular(6)),child:Text('${i+1}. ${headings[i]}',style:const TextStyle(color:Colors.black,fontSize:20,fontWeight:FontWeight.w900))),
          const SizedBox(height:6),
          Text(active.join('; ')),
        ]));
    }),
    const SizedBox(height:24),
    if(!widget.trainingExample) diagramPanel(),
    const SizedBox(height:28),
    const Text('Final briefing confirmation',style:TextStyle(fontSize:22,fontWeight:FontWeight.bold)),
    const SizedBox(height:12),
    const Text('That’s the briefing. Any questions, or anything you’d like me to explain again?'),
    const SizedBox(height:12),
    const Text('Does everybody understand the safe system of work, hazards and emergency arrangements? If not, please ask before we start.'),
    const SizedBox(height:12),
    const Text('If everyone understands, can I take your competency cards, please, to sign you in?'),
    const SizedBox(height:18),
    const Text('Do not proceed until questions have been answered and everyone has confirmed understanding.',style:TextStyle(color:Colors.amber)),
    const SizedBox(height:24),
    const Text('Random Safety Questions',style:TextStyle(
      color:Color(0xFFFFEB3B),fontSize:22,fontWeight:FontWeight.w900)),
    const SizedBox(height:8),
    const Text('Ask the team these three questions. The COSS can reveal each answer after the team has responded.'),
    ...List<Widget>.generate(safetyQuestions.length,(i){
      final item=safetyQuestions[i];
      return Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(
        crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('Question ${i+1}: ${item.question}',style:const TextStyle(fontWeight:FontWeight.bold)),
          TextButton.icon(
            onPressed:()=>showSafetyAnswer(i),
            icon:const Icon(Icons.visibility),
            label:const Text('REVEAL ANSWER — COSS ONLY'),
          ),
        ],
      )));
    }),
  ]);
}


// Detailed offline passenger train header, travelling left to right.
class MovingTrainPainter extends CustomPainter {
  MovingTrainPainter(this.progress);
  final double progress;
  @override void paint(Canvas canvas, Size size) {
    final w=size.width,h=size.height;
    canvas.drawRect(Offset.zero & size, Paint()..shader=const LinearGradient(
      begin:Alignment.topCenter,end:Alignment.bottomCenter,
      colors:[Color(0xff253b4c),Color(0xff7c909b),Color(0xff455760)]).createShader(Offset.zero & size));
    final ground=Paint()..color=const Color(0xff343b3e);
    canvas.drawRect(Rect.fromLTWH(0,h*.76,w,h*.24),ground);
    final ballast=Paint()..color=const Color(0xff646567);
    canvas.drawRect(Rect.fromLTWH(0,h*.83,w,h*.17),ballast);
    for(double i=0;i<w;i+=19) {
      canvas.drawLine(Offset(i,h*.86),Offset(i+12,h*.99),
        Paint()..color=const Color(0xff514b42)..strokeWidth=5);
    }
    for(final y in [h*.84,h*.96]) {
      canvas.drawLine(Offset(0,y),Offset(w,y),Paint()..color=const Color(0xffd0d1cd)..strokeWidth=3);
      canvas.drawLine(Offset(0,y+2),Offset(w,y+2),Paint()..color=const Color(0xff343a3d)..strokeWidth=1);
    }
    final wire=Paint()..color=const Color(0xff343d43)..strokeWidth=1.1;
    canvas.drawLine(Offset(0,h*.12),Offset(w,h*.12),wire);
    for(double px=30;px<w;px+=170) {
      canvas.drawLine(Offset(px,0),Offset(px,h*.19),wire);
      canvas.drawLine(Offset(px-18,h*.16),Offset(px+18,h*.16),wire);
    }
    // Two articulated passenger coaches with a rounded modern driving cab.
    final length=w*.98;
    final x=-length-30+(w+length+60)*progress;
    final top=h*.34, bodyH=h*.42, bottom=top+bodyH;
    final body=RRect.fromRectAndRadius(Rect.fromLTWH(x,top,length,bodyH),Radius.circular(h*.055));
    canvas.drawRRect(body,Paint()..color=const Color(0xffe3e7e7));
    canvas.drawRRect(body,Paint()..style=PaintingStyle.stroke..strokeWidth=1.2..color=const Color(0xffa7b2b6));
    canvas.drawRect(Rect.fromLTWH(x+2,top+h*.24,length-10,h*.07),Paint()..color=const Color(0xff174f7b));
    canvas.drawRect(Rect.fromLTWH(x+2,bottom-h*.055,length-13,h*.032),Paint()..color=const Color(0xff8c999d));
    // Roof equipment and seams.
    canvas.drawLine(Offset(x+18,top+3),Offset(x+length-31,top+3),
      Paint()..color=const Color(0xffa1adb2)..strokeWidth=2);
    for(final join in [x+length*.31,x+length*.63]) {
      canvas.drawLine(Offset(join,top+4),Offset(join,bottom-5),
        Paint()..color=const Color(0xff9ca7ac)..strokeWidth=2);
      canvas.drawRect(Rect.fromLTWH(join-3,bottom-7,6,6),Paint()..color=const Color(0xff25323a));
    }
    // Dark reflective glazing and thin aluminium surrounds.
    for(double wx=x+15;wx<x+length-68;wx+=37) {
      final rect=RRect.fromRectAndRadius(Rect.fromLTWH(wx,top+h*.075,27,h*.13),Radius.circular(3));
      canvas.drawRRect(rect,Paint()..color=const Color(0xff193547));
      canvas.drawLine(Offset(wx+5,top+h*.085),Offset(wx+12,top+h*.085),
        Paint()..color=const Color(0xff7c9aab)..strokeWidth=1.3);
    }
    // Passenger door pairs.
    for(final dx in [x+length*.27,x+length*.57]) {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(dx,top+h*.055,17,h*.31),Radius.circular(2)),
        Paint()..style=PaintingStyle.stroke..color=const Color(0xff7e8e94)..strokeWidth=1.5);
      canvas.drawLine(Offset(dx+8.5,top+h*.2),Offset(dx+8.5,bottom-h*.06),
        Paint()..color=const Color(0xff9ba8ac)..strokeWidth=1);
    }
    // Sloping aerodynamic driving end.
    final nose=Path()..moveTo(x+length-38,top+2)
      ..quadraticBezierTo(x+length+8,top+12,x+length+10,top+h*.21)
      ..lineTo(x+length+3,bottom-h*.08)
      ..quadraticBezierTo(x+length-4,bottom,x+length-38,bottom)
      ..close();
    canvas.drawPath(nose,Paint()..color=const Color(0xffe5e9e8));
    canvas.drawPath(nose,Paint()..style=PaintingStyle.stroke..strokeWidth=1.5..color=const Color(0xff96a5ab));
    final windscreen=Path()..moveTo(x+length-34,top+h*.055)
      ..quadraticBezierTo(x+length-2,top+h*.075,x+length+2,top+h*.19)
      ..lineTo(x+length-34,top+h*.19)..close();
    canvas.drawPath(windscreen,Paint()..color=const Color(0xff203c4e));
    canvas.drawLine(Offset(x+length-31,top+h*.067),Offset(x+length-13,top+h*.082),
      Paint()..color=const Color(0xff66889a)..strokeWidth=1.5);
    // Driver silhouette behind cab glass; a raised arm gives a small wave.
    final driverX=x+length-24, driverY=top+h*.125;
    canvas.drawCircle(Offset(driverX,driverY),h*.026,Paint()..color=const Color(0xffd8ae8a));
    canvas.drawLine(Offset(driverX+3,driverY+4),Offset(driverX+11,driverY-8),
      Paint()..color=const Color(0xffd8ae8a)..strokeWidth=2.5..strokeCap=StrokeCap.round);
    canvas.drawCircle(Offset(driverX+11,driverY-8),2.3,Paint()..color=const Color(0xffd8ae8a));
    // Cab lights and lower bogies.
    canvas.drawOval(Rect.fromCenter(center:Offset(x+length+2,top+h*.27),width:7,height:4),
      Paint()..color=const Color(0xfffff4cc));
    for(final bx in [x+length*.12,x+length*.41,x+length*.73]) {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(bx-15,bottom-2,35,7),Radius.circular(2)),
        Paint()..color=const Color(0xff20272b));
      for(final ox in [-8.0,12.0]) {
        canvas.drawCircle(Offset(bx+ox,bottom+4),5,Paint()..color=const Color(0xff171e22));
        canvas.drawCircle(Offset(bx+ox,bottom+4),2,Paint()..color=const Color(0xff8a9498));
      }
    }
  }
  @override bool shouldRepaint(covariant MovingTrainPainter oldDelegate)=>oldDelegate.progress!=progress;
}

class DiagramEditor extends StatefulWidget {
  const DiagramEditor({super.key,required this.path,required this.index});
  final String path;
  final int index;
  @override State<DiagramEditor> createState()=>_DiagramEditorState();
}
class _DiagramEditorState extends State<DiagramEditor> {
  bool pen=false;
  bool loaded=false;
  ui.Image? image;
  final List<List<Offset>> strokes=[];
  List<Offset>? current;
  final TransformationController transformController=TransformationController();
  double fitScale=1;
  Size viewportSize=Size.zero;
  bool initialFitScheduled=false;

  @override void initState(){super.initState();load();}
  @override void dispose(){transformController.dispose();super.dispose();}

  Future<void> load() async {
    final bytes=await File(widget.path).readAsBytes();
    final codec=await ui.instantiateImageCodec(bytes);
    final frame=await codec.getNextFrame();
    final p=await SharedPreferences.getInstance();
    final saved=p.getString('diagram_ink_${widget.index + 1}') ??
        (widget.index==0 ? p.getString('diagram_ink') : null);
    if(saved!=null) {
      try {
        for(final stroke in jsonDecode(saved) as List) {
          strokes.add((stroke as List).map((point)=>Offset(
            (point[0] as num).toDouble(),(point[1] as num).toDouble())).toList());
        }
      } catch (_) {strokes.clear();}
    }
    if(mounted)setState((){image=frame.image;loaded=true;});
  }

  void fitDiagram(BoxConstraints constraints, ui.Image img) {
    final width=img.width.toDouble(), height=img.height.toDouble();
    final nextFitScale=(constraints.maxWidth/width).clamp(0.001, 100.0).toDouble();
    fitScale=(constraints.maxHeight/height).clamp(0.001, nextFitScale).toDouble();
    if(mounted) setState((){});
    final dx=(constraints.maxWidth-width*fitScale)/2;
    final dy=(constraints.maxHeight-height*fitScale)/2;
    transformController.value=Matrix4.identity()
      ..translateByDouble(dx,dy,0,1)
      ..scaleByDouble(fitScale,fitScale,1,1);
  }

  Future<void> saveInk() async {
    final p=await SharedPreferences.getInstance();
    await p.setString('diagram_ink_${widget.index + 1}',jsonEncode(strokes.map(
      (stroke)=>stroke.map((pt)=>[pt.dx,pt.dy]).toList()).toList()));
    if(mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content:Text('Diagram markings saved')));
    }
  }

  void showInstructions() {
    showDialog<void>(
      context:context,
      builder:(ctx)=>AlertDialog(
        title:const Text('Five-Mile Diagram Instructions'),
        content:const SingleChildScrollView(child:Column(
          crossAxisAlignment:CrossAxisAlignment.start,
          mainAxisSize:MainAxisSize.min,
          children:[
            Text('1. Tap Upload diagram photo and choose your diagram.'),
            SizedBox(height:10),
            Text('2. Double-tap the photo to open it.'),
            SizedBox(height:10),
            Text('3. Tap Zoom, then pinch with two fingers to zoom in or out. Drag to move around the diagram.'),
            SizedBox(height:10),
            Text('4. Tap Pen and draw on the diagram. Your markings save automatically when you lift your finger.'),
            SizedBox(height:10),
            Text('5. Tap Undo to remove the last line. Clear markings erases all pen marks but keeps the original photo.'),
            SizedBox(height:10),
            Text('6. Tap Fit diagram to bring the whole diagram back onto the screen.'),
            SizedBox(height:10),
            Text('7. Use Save markings to save manually before leaving. Your original photo is kept separate from your markings.'),
          ],
        )),
        actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Close'))],
      ),
    );
  }

  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:Text('Diagram ${widget.index + 1}'),actions:[
      IconButton(tooltip:'Diagram instructions',onPressed:showInstructions,
        icon:const Icon(Icons.help_outline)),
      IconButton(tooltip:'Undo last line',onPressed:strokes.isEmpty?null:(){
        setState(()=>strokes.removeLast());saveInk();
      },icon:const Icon(Icons.undo)),
      IconButton(tooltip:'Clear markings',onPressed:strokes.isEmpty?null:()async{
        final clear=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
          title:const Text('Clear all markings?'),
          content:const Text('The original diagram photo will be kept.'),
          actions:[
            TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),
            TextButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Clear')),
          ]));
        if(clear==true){setState(()=>strokes.clear());await saveInk();}
      },icon:const Icon(Icons.delete_outline)),
      IconButton(tooltip:'Save markings',onPressed:saveInk,icon:const Icon(Icons.save)),
    ]),
    body:!loaded||image==null?const Center(child:CircularProgressIndicator()):
      LayoutBuilder(builder:(context,constraints){
        final img=image!;
        final width=img.width.toDouble(),height=img.height.toDouble();
        // Fit large phone photos to the screen and allow the user to zoom all
        // the way back to this readable full-diagram view after drawing.
        viewportSize=Size(constraints.maxWidth,constraints.maxHeight);
        if(!initialFitScheduled) {
          initialFitScheduled=true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if(mounted) fitDiagram(constraints,img);
          });
        }
        return InteractiveViewer(
          transformationController:transformController,
          minScale:fitScale,maxScale:fitScale*6,
          panEnabled:!pen,scaleEnabled:!pen,
          constrained:false,alignment:Alignment.topLeft,
          child:SizedBox(width:width,height:height,child:GestureDetector(
            behavior:HitTestBehavior.opaque,
            onPanStart:pen?(d)=>setState((){
              current=[d.localPosition];strokes.add(current!);
            }):null,
            onPanUpdate:pen?(d)=>setState(()=>current?.add(d.localPosition)):null,
            onPanEnd:pen?(d){current=null;saveInk();}:null,
            child:CustomPaint(painter:DiagramInkPainter(img,strokes),
              size:Size(width,height)))));
      }),
    bottomNavigationBar:SafeArea(child:Padding(padding:const EdgeInsets.all(8),
      child:Row(children:[
        Expanded(child:FilledButton.icon(onPressed:()=>setState(()=>pen=true),
          icon:const Icon(Icons.edit),label:const Text('Pen'),
          style:FilledButton.styleFrom(backgroundColor:pen?Colors.amber:Colors.grey.shade700))),
        const SizedBox(width:8),
        Expanded(child:FilledButton.icon(onPressed:()=>setState(()=>pen=false),
          icon:const Icon(Icons.zoom_in),label:const Text('Zoom'),
          style:FilledButton.styleFrom(backgroundColor:!pen?Colors.amber:Colors.grey.shade700))),
        const SizedBox(width:8),
        Expanded(child:FilledButton.icon(onPressed:(){
          final img=image;
          if(img!=null && viewportSize.width>0 && viewportSize.height>0) {
            fitDiagram(BoxConstraints.tight(viewportSize),img);
          }
          setState(()=>pen=false);
        },icon:const Icon(Icons.fit_screen),label:const Text('Fit diagram'))),
      ]))));
}
class DiagramInkPainter extends CustomPainter {
  DiagramInkPainter(this.photo,this.strokes);
  final ui.Image photo;
  final List<List<Offset>> strokes;
  @override void paint(Canvas canvas,Size size) {
    canvas.drawImage(photo,Offset.zero,Paint());
    final paint=Paint()..color=const Color(0xffff2626)
      ..strokeWidth=5..strokeCap=StrokeCap.round..strokeJoin=StrokeJoin.round
      ..style=PaintingStyle.stroke;
    for(final stroke in strokes){
      if(stroke.isEmpty)continue;
      if(stroke.length==1){
        canvas.drawCircle(stroke.first,2.5,Paint()..color=const Color(0xffff2626));
      }else{
        final path=Path()..moveTo(stroke.first.dx,stroke.first.dy);
        for(final pt in stroke.skip(1)){path.lineTo(pt.dx,pt.dy);}
        canvas.drawPath(path,paint);
      }
    }
  }
  @override bool shouldRepaint(covariant DiagramInkPainter old)=>true;
}

class _LaunchEye extends StatefulWidget {
  const _LaunchEye({required this.child});
  final Widget child;

  @override
  State<_LaunchEye> createState() => _LaunchEyeState();
}

class _LaunchEyeState extends State<_LaunchEye> {
  bool opening = true;

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(seconds: 4), () {
      if (mounted) setState(() => opening = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Stack(fit: StackFit.expand, children: [
      ExcludeFocus(excluding: opening, child: widget.child),
      if (opening)
        BlockSemantics(child: ColoredBox(
          color: Colors.black,
          child: Image.asset('assets/think_atlas.gif',
              fit: BoxFit.contain, semanticLabel: 'Think Atlas'),
        )),
    ]);
  }
}
