import 'package:video_player/video_player.dart';
import 'emergency_send_log.dart';
import 'briefing_recipients.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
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
  'Protection Arrangements','Access and Egress','Site Hazards and Risks',
  'Electrification','Plant and Equipment','Personal Protective Equipment',
  'Environmental Conditions','Emergency Arrangements','First Aid and Welfare',
  'Communications','Briefing Confirmation','Authority to Start Work',
  'Monitoring and Changes','Worksite Clearance','Handback and Sign-Off'
];
const options = <List<String>>[
  ['COSS name and PTS number','Engineering Supervisor name','ES contact number','PICOP name','PICOP contact number','Other','COSS contact number','ECO name','ECO contact number'],
  ['ELR','Start mileage','Finish mileage','Access Point / Egress Point','Nature of Work','Other','Blocked lines at site','Open lines at site'],
  ['Possession','Line blockage','Other authorised arrangement','Other','Line Block Authority Number'],
  ['Protection limits','Reference','Adjacent lines','Other'],
  ['Designated access','Designated egress','Walking route','Crossing point','Other'],
  ['Moving trains','Uneven ballast','Limited clearance','Noise','Poor visibility','Other'],
  ['25,000 V overhead line equipment','Nine-foot rule — maintain required separation from live OLE under the applicable safe system of work','DC third rail','DC fourth rail','Isolation arrangements','Return current / bonding','Other'],
  ['RRV','OTM on track machine','MEWP','Excavator','Tamper','Rail saw','Impact wrench','Generator','Lighting tower','Hand tools','Stoneblower','Lipping machine (MC3)','Profile machine (MV3)','Other'],
  ['High-visibility clothing','Safety footwear','Helmet','Gloves','Eye protection','Hearing protection','Other'],
  ['Rain','Snow / ice','Wind','Fog','Poor lighting','Other'],
  ['Emergency contact','Emergency access','Meeting point','Evacuation route','Other'],
  ['First aider','First aid kit','Hospital','Welfare','Other'],
  ['Mobile phone','Railway radio','Face-to-face','Communication failure','Other'],
  ['Briefing delivered','Questions answered','Understanding confirmed','Other'],
  ['Permission to start work granted','Worksite authority confirmed','Other'],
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

// Approved quick-choice categories. Site-specific information remains editable.
const quickChoices = <String,List<String>>{
  '2:0':['Safeguarded possession — all lines blocked','Separated worksite — open lines elsewhere in possession','Single line possession'],
  '2:1':['Line blockage without additional protection','Line blockage with additional protection'],
  '3:0':['ES marker boards','Worksite limits confirmed','Protection limits to be verified'],
  '3:1':['Site warden required where an adjacent line is open without rigid barriers','Site warden to warn by shouting Get back','Site warden to use an agreed touch warning where appropriate','Site warden to use the agreed machine cut-out where provided'],
  '4:2':['Designated walking route','Down cess walking route','Up cess walking route','Four-foot walking route','Authorised crossing point','Other'],
  '5:0':['Moving trains','Adjacent open line','On-track plant movements'],
  '5:1':['Uneven ballast','Slips, trips and falls','Wet or slippery surfaces'],
  '5:2':['Limited clearance','Restricted access','Obstructions'],
  '5:3':['Noise','Machinery noise','Hearing protection required','Airborne dust','Flying sparks','Hot metal','Moving machinery','Fire risk','Grinder white lights indicate forward movement; red lights indicate movement away'],
  '5:4':['Poor visibility','Low light','Obscured sighting'],
  '5:5':['Manual handling','Sharp edges','Flying debris','Hot work','Welding flash','Dust','Slips and trips','Machine movement','Fire extinguishers at the worksite','Other'],
  '6:0':['25,000 V overhead line equipment (OLE)'],
  '6:1':['Nine-foot rule (where applicable)'],
  '6:2':['DC third rail — check with an approved live-line tester in accordance with the authorised procedure'],
  '6:3':['DC fourth rail — check with an approved live-line tester in accordance with the authorised procedure'],
  '6:4':['Electrical isolation arrangements','Permit'],
  '6:5':['Return current / bonding'],
  
  '7:0':['RRV'],'7:1':['OTM on track machine'],'7:2':['MEWP'],'7:3':['Excavator'],
  '7:4':['Tamper'],'7:5':['Rail saw'],'7:6':['Impact wrench'],'7:7':['Generator'],
  '7:8':['Lighting tower'],'7:9':['Hand tools'],'7:10':['Stoneblower'],'7:11':['Lipping machine (MC3)'],'7:12':['Profile machine (MV3)'],
  '8:0':['High-visibility clothing'],'8:1':['Safety footwear'],'8:2':['Helmet'],
  '8:3':['Gloves'],'8:4':['Eye protection'],'8:5':['Hearing protection'],
  '8:6':['Respiratory protection','Face mask','Air-fed mask','Other'],
  '9:0':['Rain','Wet conditions'],'9:1':['Snow','Ice','Slippery surfaces'],
  '9:2':['Strong wind'],'9:3':['Fog','Reduced visibility'],
  '9:4':['Poor lighting','Darkness'],'9:5':['Heat','Cold','Other'],
};
class CossApp extends StatelessWidget {
  const CossApp({super.key});
  @override Widget build(BuildContext context) => MaterialApp(
    builder: (context, child) => _LaunchIntro(child: child!),
    debugShowCheckedModeBanner: false,
    title: 'COSS Brief Pro', theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xffd8a93b), brightness: Brightness.dark),
      scaffoldBackgroundColor: const Color(0xff0b0c0e), useMaterial3: true,
      appBarTheme: const AppBarTheme(backgroundColor: Color(0xff101114), foregroundColor: Color(0xffe9c77c), elevation: 0, titleTextStyle: TextStyle(color: Color(0xffe9c77c), fontSize: 22, fontWeight: FontWeight.w800)),
      cardTheme: CardThemeData(color: const Color(0xff181b20), elevation: 2, shadowColor: const Color(0x66000000), margin: const EdgeInsets.symmetric(vertical: 5), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: Color(0xffb88b39), width: 1.5))),
      filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(backgroundColor: const Color(0xffd9b66f), foregroundColor: const Color(0xff17130c), elevation: 3, shadowColor: const Color(0x66000000), minimumSize: const Size(0, 52), textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)))),
      expansionTileTheme: const ExpansionTileThemeData(iconColor: Color(0xffe9c77c), collapsedIconColor: Color(0xffe9c77c)),
      inputDecorationTheme:InputDecorationTheme(filled:true,fillColor:Colors.white,hintStyle:const TextStyle(color:Colors.black54),labelStyle:const TextStyle(color:Colors.black),enabledBorder:OutlineInputBorder(borderSide:const BorderSide(color:Color(0xffd8a93b),width:2),borderRadius:BorderRadius.circular(12)),focusedBorder:OutlineInputBorder(borderSide:const BorderSide(color:Color(0xffffd580),width:2.5),borderRadius:BorderRadius.circular(12)))),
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
class _BriefingHomeState extends State<BriefingHome> with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  @override void initState(){super.initState();briefPulse=AnimationController(vsync:this,duration:const Duration(milliseconds:900))..repeat(reverse:true);WidgetsBinding.instance.addObserver(this);if(widget.trainingExample){populateExample();}else{load();loadBranding();}}
  @override void dispose(){resetHoldTimer?.cancel();briefPulse.dispose();profileHold?.cancel();WidgetsBinding.instance.removeObserver(this);for(final controller in controllers.values){controller.dispose();}hornPlayer.dispose();super.dispose();}
  @override void didChangeAppLifecycleState(AppLifecycleState state){if(loaded && !resetting && (state==AppLifecycleState.inactive || state==AppLifecycleState.paused)){save();}}
  final AudioPlayer hornPlayer = AudioPlayer();
  final Map<String,String> notes = {};
  List<EmergencySendRecord> emergencySendRecords = [];
  String get emergencyBriefingId => '${startTime?.toIso8601String() ?? 'draft'}_${notes['1:0'] ?? ''}_${notes['1:1'] ?? ''}';
  Future<void> refreshEmergencySendRecords() async { final records = await EmergencySendLog.load(emergencyBriefingId); if(mounted) setState(() => emergencySendRecords = records); }

  final Map<String,TextEditingController> controllers = {};
  Future<void> pendingSave = Future<void>.value();
  final Set<String> crossed = {};
  List<String?> diagramPaths = <String?>[null, null, null];
  List<BriefQuestion> safetyQuestions = <BriefQuestion>[];
  String? openSubject;
  void toggleSubject(String key) => setState(() => openSubject = openSubject == key ? null : key);
  Widget subjectPanel(String key, String label, String summary, List<Widget> children) {
    final opened = openSubject == key;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(color: const Color(0xfffffdf8), borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xffb88b39), width: 1.5), boxShadow: const [BoxShadow(color: Color(0x44000000), blurRadius: 8, offset: Offset(0, 3))]),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Material(color: const Color(0xfffffdf8), child: ListTile(
          onTap: () => toggleSubject(key),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
          title: Text(label, style: const TextStyle(color: Color(0xff24201a), fontSize: 17, fontWeight: FontWeight.w700)),
          subtitle: Text(summary, style: const TextStyle(color: Color(0xff625b50), fontSize: 13)),
          trailing: Icon(opened ? Icons.expand_less : Icons.expand_more, color: const Color(0xff94702e)),
        )),
        if (opened) Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 12), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children)),
      ]),
    );
  }
  String companyName='';
  String? companyLogo;
  Future<void> loadBranding() async {
    final p=await SharedPreferences.getInstance();
    if(mounted)setState((){companyName=p.getString('companyName')??'';companyLogo=p.getString('companyLogo');});
  }
  Future<void> editBranding() async {
    String entered=companyName;
    String? logo=companyLogo;
    final accepted=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,refresh)=>AlertDialog(
      title:const Text('Optional company letterhead'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        TextFormField(initialValue:companyName,onChanged:(value)=>entered=value,decoration:const InputDecoration(labelText:'Company name'),style:const TextStyle(color:Colors.black)),
        if(logo!=null && File(logo!).existsSync()) Image.file(File(logo!),height:90,fit:BoxFit.contain),
        TextButton.icon(icon:const Icon(Icons.image),label:const Text('Replace with company logo'),onPressed:() async {
          final picked=await ImagePicker().pickImage(source:ImageSource.gallery,maxWidth:1600);
          if(picked==null)return;
          final dir=await getApplicationDocumentsDirectory();
          final copy=await File(picked.path).copy('${dir.path}/company_logo_${DateTime.now().millisecondsSinceEpoch}.jpg');
          refresh(()=>logo=copy.path);
        }),
        TextButton(onPressed:()=>refresh(()=>logo=null),child:const Text('Remove logo')),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Save'))],
    )));
    entered=entered.trim();
    if(accepted!=true || !mounted)return;
    final p=await SharedPreferences.getInstance();
    await p.setString('companyName',entered);
    if(logo==null){await p.remove('companyLogo');}else{await p.setString('companyLogo',logo!);}
    if(mounted)setState((){companyName=entered;companyLogo=logo;});
  }
  bool preview = false;
  int briefingPage = 0;
  bool reviewing = false;
  final Set<int> skippedPages = <int>{};
  bool loaded = false;
  bool resetting = false;
  Timer? resetHoldTimer;
  late final AnimationController briefPulse;
  Timer? profileHold;

  String cossProfileName='';
  String cossProfilePts='';
  String cossProfilePhone='';
  String? cossProfilePhoto;
  DateTime? startTime;
  Future<void> captureBriefStart() async {
    if(!loaded || resetting || startTime!=null) return;
    setState(()=>startTime=DateTime.now());
    briefPulse.stop();
    await save();
  }
  String ukDateTime(DateTime value){final d=value.toLocal();String p(int n)=>n.toString().padLeft(2,'0');return '${p(d.day)}/${p(d.month)}/${d.year} ${p(d.hour)}:${p(d.minute)}';}
  Widget startTimePanel({VoidCallback? onStarted})=>Card(child:Padding(
    padding:const EdgeInsets.all(8),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    AnimatedBuilder(animation:briefPulse,builder:(context,child){
      final started=startTime!=null;
      final glow=started?0.0:briefPulse.value;
      return DecoratedBox(decoration:BoxDecoration(borderRadius:BorderRadius.circular(14),
        boxShadow:[BoxShadow(color:Colors.green.withValues(alpha:0.12+glow*0.38),blurRadius:4+glow*12,spreadRadius:glow*3)]),
        child:FilledButton.icon(
          onPressed:started || !loaded || resetting?null:() async {await captureBriefStart();onStarted?.call();},
          style:FilledButton.styleFrom(
            backgroundColor:Color.lerp(const Color(0xff087b36),const Color(0xff28c75a),glow),
            foregroundColor:Colors.white,disabledBackgroundColor:const Color(0xff14532d),
            disabledForegroundColor:Colors.white,minimumSize:const Size(0,50),
            side:const BorderSide(color:Color(0xffc9a54c),width:2)),
          icon:Icon(started?Icons.check_circle:Icons.play_arrow),
          label:Text(started?'BRIEF IN PROGRESS':'START BRIEF',textAlign:TextAlign.center)));
    }),
    const SizedBox(height:4),
    Text(startTime==null?'Briefing time: Not started':'Started: ${ukDateTime(startTime!)}',
      textAlign:TextAlign.center,style:const TextStyle(fontWeight:FontWeight.bold)),
  ])));


  Future<void> loadCossProfile() async {
    final prefs=await SharedPreferences.getInstance();
    cossProfileName=prefs.getString('coss_profile_name')??'';
    cossProfilePts=prefs.getString('coss_profile_pts')??'';
    cossProfilePhone=prefs.getString('coss_profile_phone')??'';
    cossProfilePhoto=prefs.getString('coss_profile_photo');
    applyCossProfile();
    if(!widget.trainingExample && (cossProfileName.trim().isEmpty || cossProfilePts.trim().isEmpty)) {
      WidgetsBinding.instance.addPostFrameCallback((_){
        if(mounted) unawaited(editCossProfile(requiredSetup:true));
      });
    }
  }
  void applyCossProfile() {
    if(widget.trainingExample || cossProfileName.trim().isEmpty || cossProfilePts.trim().isEmpty) return;
    notes['0:0']='$cossProfileName — PTS $cossProfilePts';
    crossed.remove('0:0');
    if(cossProfilePhone.isNotEmpty) notes['0:6']=cossProfilePhone;
    crossed.remove('0:6');
    crossed.addAll(['3:1','3:2']);
    controllers['0:0']?.text=notes['0:0']!;
    controllers['0:6']?.text=notes['0:6']??'';
  }
  Future<void> editCossProfile({bool requiredSetup=false}) async {
    final name=TextEditingController(text:cossProfileName);
    final pts=TextEditingController(text:cossProfilePts);
    final phone=TextEditingController(text:cossProfilePhone);
    String? photo=cossProfilePhoto;
    try {
      final saved=await showDialog<bool>(
        context:context,barrierDismissible:!requiredSetup,
        builder:(ctx)=>StatefulBuilder(builder:(ctx,refresh)=>AlertDialog(
          backgroundColor:const Color(0xff111b21),
          shape:RoundedRectangleBorder(side:const BorderSide(color:Color(0xffd8a93b),width:2),borderRadius:BorderRadius.circular(18)),
          title:const Text('COSS PROFILE',style:TextStyle(color:Color(0xffffd580),fontWeight:FontWeight.bold)),
          content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
            const Text('One-time setup. These details automatically appear in Question 1 of every briefing.',style:TextStyle(color:Colors.white)),
            const SizedBox(height:16),
            Listener(
              onPointerDown:(_){
                profileHold?.cancel();
                profileHold=Timer(const Duration(seconds:3),() async {
                  profileHold=null;
                  if(!ctx.mounted)return;
                  final source=await showDialog<ImageSource>(context:ctx,builder:(dialogContext)=>SimpleDialog(
                    title:const Text('Profile photograph'),
                    children:[
                      SimpleDialogOption(onPressed:()=>Navigator.pop(dialogContext,ImageSource.camera),child:const ListTile(leading:Icon(Icons.camera_alt),title:Text('Take photograph'))),
                      SimpleDialogOption(onPressed:()=>Navigator.pop(dialogContext,ImageSource.gallery),child:const ListTile(leading:Icon(Icons.photo_library),title:Text('Choose from gallery'))),
                    ],
                  ));
                  if(source==null || !ctx.mounted)return;
                  try {
                    final picked=await ImagePicker().pickImage(source:source,imageQuality:75);
                    if(picked==null || !ctx.mounted)return;
                    final dir=await getApplicationDocumentsDirectory();
                    final target=File('${dir.path}/coss_profile_photo_${DateTime.now().millisecondsSinceEpoch}.jpg');
                    await File(picked.path).copy(target.path);
                    if(ctx.mounted)refresh(()=>photo=target.path);
                  } catch (_) {
                    if(ctx.mounted)ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content:Text('Unable to open photograph. Check camera permissions.')));
                  }
                });
              },
              onPointerUp:(_){profileHold?.cancel();profileHold=null;},
              onPointerCancel:(_){profileHold?.cancel();profileHold=null;},
              child:Container(
                padding:const EdgeInsets.all(3),
                decoration:BoxDecoration(shape:BoxShape.circle,border:Border.all(color:const Color(0xffd8a93b),width:2)),
                child:CircleAvatar(radius:42,backgroundColor:const Color(0xffd8a93b),
                  backgroundImage:photo!=null && File(photo!).existsSync()?FileImage(File(photo!)):null,
                  child:photo!=null && File(photo!).existsSync()?null:const Icon(Icons.person,color:Colors.black,size:42)),
              ),
            ),
            const SizedBox(height:8),
            const Text('Hold photograph for 3 seconds to add or change',textAlign:TextAlign.center,style:TextStyle(color:Color(0xffffd580),fontSize:12)),
            const SizedBox(height:20),
            const Align(alignment:Alignment.centerLeft,child:Text('COSS FULL NAME',style:TextStyle(color:Color(0xffffd580),fontWeight:FontWeight.bold))),
            const SizedBox(height:6),
            TextField(controller:name,style:const TextStyle(color:Colors.black),textCapitalization:TextCapitalization.words,decoration:const InputDecoration(hintText:'Enter full name')),
            const SizedBox(height:16),
            const Align(alignment:Alignment.centerLeft,child:Text('PTS NUMBER',style:TextStyle(color:Color(0xffffd580),fontWeight:FontWeight.bold))),
            const SizedBox(height:6),
            TextField(controller:pts,style:const TextStyle(color:Colors.black),decoration:const InputDecoration(hintText:'Enter PTS number')),
             const SizedBox(height:16),
             const Align(alignment:Alignment.centerLeft,child:Text('COSS CONTACT NUMBER',style:TextStyle(color:Color(0xffffd580),fontWeight:FontWeight.bold))),
             TextField(controller:phone,keyboardType:TextInputType.phone,style:const TextStyle(color:Colors.black),decoration:const InputDecoration(hintText:'Enter contact number')),
          ])),
          actions:[
            if(requiredSetup) TextButton.icon(
              onPressed:()=>Navigator.pop(ctx,false),
              icon:const Icon(Icons.skip_next,size:17),
              label:const Text('Skip for now'),
            ) else TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('CANCEL')),
            FilledButton(onPressed:(){
              if(name.text.trim().isEmpty || pts.text.trim().isEmpty){
                ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content:Text('Enter your name and PTS number')));
                return;
              }
              Navigator.pop(ctx,true);
            },child:const Text('SAVE PROFILE')),
          ],
        )));
      if(saved==true && mounted){
        final prefs=await SharedPreferences.getInstance();
        await prefs.setString('coss_profile_name',name.text.trim());
        await prefs.setString('coss_profile_pts',pts.text.trim());
        await prefs.setString('coss_profile_phone',phone.text.trim());
        if(photo!=null)await prefs.setString('coss_profile_photo',photo!);
        setState((){
          cossProfileName=name.text.trim();
          cossProfilePts=pts.text.trim();
          cossProfilePhone=phone.text.trim();
          notes['0:6']=cossProfilePhone;
          cossProfilePhoto=photo;
          applyCossProfile();
        });
        await save();
      }
    } finally {
      profileHold?.cancel();
      profileHold=null;
      name.dispose();
      pts.dispose();
      phone.dispose();
    }
  }
  Widget cossProfilePanel()=>Container(
    margin:const EdgeInsets.symmetric(vertical:10),
    padding:const EdgeInsets.all(14),
    decoration:BoxDecoration(color:const Color(0xff111b21),border:Border.all(color:const Color(0xffd8a93b),width:2),borderRadius:BorderRadius.circular(16)),
    child:Listener(
      onPointerDown:(_){profileHold?.cancel();profileHold=Timer(const Duration(seconds:3),(){profileHold=null;if(mounted)unawaited(editCossProfile());});},
      onPointerUp:(_){profileHold?.cancel();profileHold=null;},
      onPointerCancel:(_){profileHold?.cancel();profileHold=null;},
      child:Row(children:[
        if(cossProfilePhoto!=null && File(cossProfilePhoto!).existsSync()) CircleAvatar(radius:28,backgroundImage:FileImage(File(cossProfilePhoto!)))
        else const CircleAvatar(radius:28,backgroundColor:Color(0xffd8a93b),child:Icon(Icons.person,color:Colors.black)),
        const SizedBox(width:12),
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          const Text('1. COSS NAME & PTS',style:TextStyle(color:Color(0xffffd580),fontWeight:FontWeight.bold)),
          Text(cossProfileName.isEmpty?'Set up your COSS profile':cossProfileName,style:const TextStyle(color:Colors.white,fontSize:18,fontWeight:FontWeight.bold)),
          Text(cossProfilePts.isEmpty?'PTS number required':'PTS: $cossProfilePts',style:const TextStyle(color:Colors.white70)),
          const Text('Hold 3 seconds to edit profile',style:TextStyle(color:Colors.white54,fontSize:11)),
        ])),
        const SizedBox(width:8),
        Flexible(child:Row(mainAxisAlignment:MainAxisAlignment.end,children:[const Icon(Icons.phone,color:Color(0xffffd580),size:24),const SizedBox(width:6),Flexible(child:FittedBox(fit:BoxFit.scaleDown,child:Text((notes['0:6']??'').trim().isEmpty?'Add phone':notes['0:6']!,style:const TextStyle(color:Color(0xffffd580),fontSize:24,fontWeight:FontWeight.bold))))])),
      ])));

  String keyFor(int i,int j) => '$i:$j';

  void openExampleBrief() {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => const BriefingHome(trainingExample: true),
    ));
  }
  void populateExample() {
    notes.addAll(const <String,String>{
      '0:0': 'Steven Horbury',
      '0:1': 'William Hall',
      '0:2': '07700900121',
      '0:3': 'James Bolmont',
      '0:4': '07700900122',
      '0:7': 'Ethan Foster',
      '0:8': '07700900123',
      '1:0': 'LTN1',
      '1:1': '24M 50Y',
      '1:2': '30M 130Y',
      '1:3': 'Shenfield to Chelmsford — Church Lane access bridge',
      '1:4': 'Grinding on points 2349A/B',
      '1:6': 'Up Main and Down Main blocked; no lines open at the worksite',
      '2:0': 'Safeguarded possession — Up Main and Down Main blocked, no open lines',
      '3:0': 'Engineering Supervisor marker boards at each end of the worksite',
      '4:0': 'Church Lane access bridge',
      '4:1': 'Church Lane access bridge',
      '4:2': 'Access and egress using the Down cess',
      '5:1': 'Slips and trips on uneven walking surfaces',
      '5:3': 'Noise, airborne dust, flying sparks, hot metal, moving machinery and fire risk. Wear ear defenders and face protection as appropriate. Grinder white lights indicate forward movement; red lights indicate movement away. In an incident move to a place of safety and inform the COSS.',
      '7:1': 'OTM on track machine',
      'extra:7:1': 'Harsco S&C rail grinder (training example only)',
      '7:9': 'Hand tools and fire extinguishers',
      '7:10': 'Stoneblower',
      '8:0': 'High-visibility clothing',
      '8:1': 'Safety footwear',
      '8:2': 'Safety helmet',
      '8:3': 'Protective gloves',
      '8:4': 'Eye protection',
      '8:5': 'Ear defenders',
      '8:6': 'Face mask or air-fed mask, as appropriate to the task and assessment',
      '10:0': 'Emergency services 999; inform the COSS and Engineering Supervisor',
      '10:1': 'Church Lane access bridge',
      '11:0': 'Owen Wilkes',
      '11:2': 'Shenfield Hospital — training example, location must be verified',
      '12:0': 'Mobile phone',
      '12:2': 'Face-to-face briefing',
      '12:3': 'Stop work if communication is lost',
      '13:1': 'Has anybody got any questions?',
      '13:2': 'Confirm everyone understands the arrangements',
      '14:0': 'Permission to start only after the authorised arrangements are confirmed',
      '15:0': 'Stop work if conditions change',
      '15:1': 'Reassess the safe system of work',
      '15:2': 'Rebrief before restarting',
      '16:1': 'Check all tools and equipment are clear',
      '16:2': 'Account for all personnel',
      '17:2': 'Confirm worksite clearance with the Engineering Supervisor',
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
      crossed.clear();
      applyCossProfile();
      startTime=null;
      briefPulse.repeat(reverse:true);

      for (final oldPath in oldPaths.whereType<String>()) {
        await FileImage(File(oldPath)).evict();
        final oldFile = File(oldPath);
        if (await oldFile.exists()) await oldFile.delete();
      }
      if (!mounted) return;
      setState(() {
        diagramPaths = <String?>[null, null, null];
        preview = false;
        briefingPage = 0;
        reviewing = false;
        skippedPages.clear();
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

  Widget resetButton({bool compact = false}) => compact
      ? IconButton(
          onPressed: resetting ? null : () => unawaited(confirmFullReset()),
          tooltip: 'Reset current briefing (confirmation required)',
          icon: const Icon(Icons.restart_alt, color: Color(0xffe9c77c), size: 30))
      : SizedBox(
          width: double.infinity,
          height: 64,
          child: FilledButton.tonal(
            onPressed: resetting ? null : () => unawaited(confirmFullReset()),
            child: const Text('RESET CURRENT BRIEFING',
                textAlign: TextAlign.center),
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
        startTime=DateTime.tryParse((data['startTime']??'').toString());
        notes.addAll((data['notes'] as Map).map((k,v)=>MapEntry(k.toString(),v.toString())));
        crossed.addAll((data['crossed'] as List).map((v)=>v.toString()));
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
    if(startTime!=null) briefPulse.stop();
    if(!widget.trainingExample) await loadCossProfile();
    for(final entry in notes.entries){controllers[entry.key]=TextEditingController(text:entry.value);}
    if(mounted)setState(()=>loaded=true);
  }
  Future<void> save() {
    if(widget.trainingExample) return Future<void>.value();
    final snapshot=jsonEncode({
      'notes':notes,
      'startTime':startTime?.toIso8601String(),
      'crossed':crossed.toList(),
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
    if(!loaded || resetting) return;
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
        ink.add(widget.trainingExample ? null : (p.getString('diagram_ink_${i+1}') ?? (i==0?p.getString('diagram_ink'):null)));
      }
      final file=File('${folder.path}/$id.json');
      final temp=File('${file.path}.tmp');
      await temp.writeAsString(jsonEncode({'example':widget.trainingExample,'date':DateTime.now().toIso8601String(),'startTime':startTime?.toIso8601String(),'notes':notes,'crossed':crossed.toList(),'diagramPaths':paths,'ink':ink}),flush:true);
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
        return ListTile(title:Text(data['example']==true ? 'Example briefing' : '${values['1:0']??'Briefing'}'),subtitle:Text('${data['date']}'),onTap:(){
          Navigator.pop(ctx);
          showDialog<void>(context:context,builder:(detail)=>AlertDialog(title:const Text('Saved briefing — read only'),content:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            for(var i=0;i<headings.length;i++) for(var j=0;j<options[i].length;j++) if(values[keyFor(i,j)]!=null && !(data['crossed'] as List).contains(keyFor(i,j))) Text('${options[i][j]}: ${values[keyFor(i,j)]}'),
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
    String recorded(String k) {
      if(crossed.contains(k)) return '';
      return [(notes[k]??'').trim(),(notes['extra:$k']??'').trim()].where((v)=>v.isNotEmpty).join(' — ');
    }
    void add(String question,List<String> keys) {
      final answers=<String>[];
      for(final k in keys) {
        final value=recorded(k);
        if(value.isEmpty) continue;
        final parts=k.split(':');
        answers.add('${options[int.parse(parts[0])][int.parse(parts[1])]}: $value');
      }
      if(answers.isNotEmpty) pool.add(BriefQuestion(question,answers.join('\n')));
    }
    add('Which lines are blocked or open, and what protection arrangements apply?', ['1:6','1:7','2:0','2:1','2:2','3:0']);
    add('What are the limits of our safe working area?', ['3:0']);
    add('Where is our designated crossing point and what route must we follow?', ['4:3','4:2']);
    add('What electrical hazards and restrictions have been briefed?', ['6:0','6:1','6:2','6:3','6:4','6:5','6:6']);
    add('What plant or machinery is present, and what separation arrangements have been recorded?', ['7:0','7:1','7:2','7:3','7:4','7:5','7:6','7:7','7:8','7:9','7:10','7:11','7:12','16:0']);
    add('What site hazards have been identified and what controls have been recorded?', ['5:0','5:1','5:2','5:3','5:4','5:5']);
    add('What emergency access, meeting point or evacuation route has been briefed?', ['10:1','10:2','10:3','10:4']);
    add('Who is our first aider and where are the first aid arrangements?', ['11:0','11:1','11:2']);
    final questions=pool.take(4).toList();
    questions.add(const BriefQuestion('What must you do if the safe system of work changes or becomes unsafe?', 'Stop work, tell the COSS and wait for the arrangements to be reviewed and rebriefed before restarting.'));
    return questions;
  }
  final Set<int> safetyNeedsReview=<int>{};
  final Set<int> safetyUnderstood=<int>{};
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
                fontSize:20,fontWeight:FontWeight.w700,color:Color(0xffe9c77c))),
              const SizedBox(height:16),
              Text(item.question,textAlign:TextAlign.center,
                style:const TextStyle(fontSize:26,fontWeight:FontWeight.bold)),
              const SizedBox(height:36),
              const Text('ANSWER',style:TextStyle(
                fontSize:24,fontWeight:FontWeight.w900,color:Color(0xffe9c77c))),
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
          color:Color(0xffe9c77c),fontSize:19,fontWeight:FontWeight.bold)),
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
        color:Color(0xffe9c77c),fontSize:20,fontWeight:FontWeight.w800)),
      const SizedBox(height:4),
      ...List<Widget>.generate(3, diagramSlot),
    ])));
  Widget tapChoice({required Widget title, required bool value, required ValueChanged<bool?> onChanged}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: SizedBox(width: double.infinity, child: Material(
        color: value ? const Color(0xffead29a) : const Color(0xfffffdf8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: Color(0xffd8a93b), width: 2)),
        clipBehavior: Clip.antiAlias,
        child: Semantics(selected: value, button: true,
          child: InkWell(onTap: () => onChanged(!value),
            child: Padding(padding: const EdgeInsets.all(14),
              child: Row(children: [Expanded(child: DefaultTextStyle.merge(style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w600), child: title)), Icon(value ? Icons.check_circle : Icons.circle_outlined, color: const Color(0xff76551b), size: 22)])))),
      )),
    );
  }
  int trackMode=6;
  Future<void> showTrackPage() async {
    await Navigator.of(context).push(MaterialPageRoute(builder:(ctx)=>StatefulBuilder(builder:(ctx,refresh){
      final blocked=(notes['1:6']??'').split(',').map((v)=>v.trim()).where((v)=>v.isNotEmpty).toSet();
      final open=(notes['1:7']??'').split(',').map((v)=>v.trim()).where((v)=>v.isNotEmpty).toSet();
      return Scaffold(appBar:AppBar(title:const Text('Track selection')),body:Column(children:[
        Padding(padding:const EdgeInsets.all(12),child:SegmentedButton<int>(segments:const [ButtonSegment(value:6,label:Text('Blocked lines')),ButtonSegment(value:7,label:Text('Open lines'))],selected:{trackMode},onSelectionChanged:(v)=>refresh(()=>trackMode=v.first))),
        if(trackMode==7) Padding(padding:const EdgeInsets.symmetric(horizontal:12),child:tapChoice(title:const Text('All other lines open'),value:open.contains('All other lines open'),onChanged:(checked){refresh((){if(checked==true){open.add('All other lines open');}else{open.remove('All other lines open');}notes['1:7']=open.join(', ');crossed.remove('1:7');});save();})),
        Expanded(child:GridView.builder(padding:const EdgeInsets.all(12),gridDelegate:const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent:230,mainAxisExtent:68,crossAxisSpacing:8,mainAxisSpacing:8),itemCount:trackIds.length,itemBuilder:(ctx,index){
          final id=trackIds[index];final active=trackMode==6?blocked:open;final other=trackMode==6?open:blocked;final chosen=active.contains(id);
          return Material(color:chosen?const Color(0xffead29a):Colors.white,shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(18),side:const BorderSide(color:Color(0xffd8a93b))),clipBehavior:Clip.antiAlias,child:InkWell(onTap:() {
            refresh((){if(chosen){active.remove(id);}else{active.add(id);other.remove(id);}notes['1:6']=blocked.join(', ');notes['1:7']=open.join(', ');crossed.removeAll(['1:6','1:7']);});save();
          },child:Padding(padding:const EdgeInsets.all(8),child:Row(children:[Expanded(child:Text(id,style:const TextStyle(color:Colors.black,fontWeight:FontWeight.w600))),Icon(chosen?Icons.check_circle:Icons.circle_outlined,color:const Color(0xff76551b),size:18)]))));
        })),
        SafeArea(child:Padding(padding:const EdgeInsets.all(12),child:FilledButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Done'))))
      ]));
    })));
    if(mounted)setState((){});
    await save();
  }
  Widget lineSelector(int j) {
    if(j==7)return const SizedBox.shrink();
    final blocked=(notes['1:6']??'').trim();
    final open=(notes['1:7']??'').trim();
    final filled=blocked.isNotEmpty || open.isNotEmpty;
    return Padding(
      padding:const EdgeInsets.symmetric(vertical:6),
      child:OutlinedButton(
        onPressed:showTrackPage,
        style:OutlinedButton.styleFrom(
          padding:const EdgeInsets.symmetric(horizontal:14,vertical:16),
          side:BorderSide(color:filled?const Color(0xff3c9565):const Color(0xffffbf47),width:2),
          shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(18)),
        ),
        child:Row(children:[
          Icon(filled?Icons.check_circle:Icons.circle,color:filled?const Color(0xff3c9565):const Color(0xffffbf47),size:20),
          const SizedBox(width:10),
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            const Text('Select track IDs',style:TextStyle(fontWeight:FontWeight.bold)),
            Text(filled?'Track selections entered':'Awaiting track selection',style:const TextStyle(fontSize:12)),
          ])),
          const Icon(Icons.chevron_right),
        ]),
      ),
    );
  }
  Widget quickChoiceField(String k,String label) {
    final choices=quickChoices[k]!;
    final current=choices.where((choice) => (notes[k]??'').replaceAll('Isolation reference / permit number','Permit').contains(choice)).toSet();
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      subjectPanel(k, label, current.isEmpty?'Tap to select':current.join(', '), choices.map((choice)=>tapChoice(
            
            title:Text(choice,style:const TextStyle(color:Colors.black)),
            value:current.contains(choice),onChanged:(checked){
              setState((){
                if(checked==true){current.add(choice);}else{current.remove(choice);}
                notes[k]=current.join(' | ');
                if(current.isNotEmpty) { crossed.remove(k); } else { crossed.add(k); }
                controllers[k]?.text=notes[k]!;
              });
              save();
            })).toList()),
      if(openSubject==k) const SizedBox(height:6),
      if(openSubject==k) TextFormField(key:ValueKey('extra-choice-$k'),initialValue:notes['extra:$k']??'',style:const TextStyle(color:Colors.black),
        decoration:InputDecoration(hintText:k=='6:4' && current.contains('Permit')?'Enter permit number':'Comments about your selection (optional)',isDense:true),
        onChanged:(value){notes['extra:$k']=value;save();}),
    ]);
  }
  Widget field(int i,int j) {
    final k=keyFor(i,j), label=k=='6:6'?'Other electrical hazards':options[i][j], excluded=crossed.contains(k);
    if((i==0 && (j==0||j==6)) || (i==3 && (j==1||j==2))) return const SizedBox.shrink();
    // Selection-only for standard briefing checks; site-specific data stays editable.
    const manualFields=<String>{
      '0:0','0:1','0:2','0:3','0:4','0:5','0:6','0:7','0:8',
      '1:0','1:1','1:2','1:3','1:5',
      '2:2','2:3','2:4','3:1','3:3',
      '4:0','4:1','4:3','4:4','6:6',
      '10:0','10:1','10:2','10:3','10:4',
      '11:0','11:1','11:2','11:3','11:4',
      '14:2','16:0','17:0','17:1','17:3',
    };
    if(k=='6:6') {
      final selected=!excluded && notes.containsKey(k);
      return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        tapChoice(title:Text(label),value:selected,onChanged:(value){
          setState((){if(value==true){crossed.remove(k);notes[k]='';}else{crossed.add(k);notes.remove(k);controllers.remove(k)?.dispose();}});save();
        }),
        if(selected) TextFormField(key:const ValueKey('electrical-other'),initialValue:notes[k],style:const TextStyle(color:Colors.black),decoration:const InputDecoration(hintText:'Enter other electrical hazards'),onChanged:(v){if(k=='0:6'){setState((){notes[k]=v;});}else{notes[k]=v;}save();}),
      ]);
    }
    final singleChoice = quickChoices[k];
    if(singleChoice != null && singleChoice.length == 1) {
      final choice = singleChoice.single;
      final selected = !excluded && (notes[k] ?? '').split(', ').contains(choice);
      return SizedBox(width: double.infinity, child: tapChoice(
        title: Text(choice, style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w700)),
        value: selected,
        onChanged: (value) {
          setState(() {
            if(value == true) {
              crossed.remove(k);
              notes[k] = choice;
            } else {
              crossed.add(k);
              notes.remove(k);
            }
            controllers[k]?.text = notes[k] ?? '';
          });
          save();
        },
      ));
    }
    if(quickChoices.containsKey(k)) {
      return Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: quickChoiceField(k,label));
    }
    if(!manualFields.contains(k) && !quickChoices.containsKey(k)) {
      return Padding(padding:const EdgeInsets.symmetric(vertical:4),
        child:Container(
          decoration:BoxDecoration(color:Colors.white,
            border:Border.all(color:const Color(0xffd8a93b),width:2),
            borderRadius:BorderRadius.circular(12)),
          child:tapChoice(
            title:Text(label,style:const TextStyle(color:Colors.black,fontWeight:FontWeight.w600)),
            value:!excluded && (notes[k]??'').trim().isNotEmpty,
            onChanged:(value){
              setState((){
                if(value==true){crossed.remove(k);notes[k]=label;}
                else{crossed.add(k);notes.remove(k);}
              });
              save();
            })));
    }
    return Padding(padding:const EdgeInsets.symmetric(vertical:6),child:Row(
      crossAxisAlignment:CrossAxisAlignment.start,children:[
        IconButton(tooltip:excluded?'Restore item':'Cross out item',
          onPressed:(){setState((){if(excluded){crossed.remove(k);}else{crossed.add(k);}});save();},
          icon:Icon(excluded?Icons.cancel:Icons.circle_outlined,color:excluded?Colors.redAccent:Colors.amber)),
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(k=='0:8'?'ECO contact number (if available)':label,style:TextStyle(color:k=='0:8'?Colors.redAccent:null,decoration:excluded?TextDecoration.lineThrough:null)),
          if(!excluded && quickChoices.containsKey(k)) quickChoiceField(k,label),
           if(!excluded && !quickChoices.containsKey(k)) TextFormField(style:const TextStyle(color:Colors.black),key:ValueKey('field-$k'),controller:controllers.putIfAbsent(k,()=>TextEditingController(text:notes[k]??'')),
            maxLines:k=='0:8'?1:null,keyboardType:k=='0:8'?TextInputType.phone:null,decoration:InputDecoration(hintText:k=='0:8'?'Enter ECO contact number':k=='4:3'?'Enter crossing point details':label=='Other'?'Enter other details':'Write details alongside this item',isDense:true,enabledBorder:k=='0:8'?OutlineInputBorder(borderRadius:BorderRadius.circular(12),borderSide:const BorderSide(color:Colors.redAccent,width:2)):null,focusedBorder:k=='0:8'?OutlineInputBorder(borderRadius:BorderRadius.circular(12),borderSide:const BorderSide(color:Colors.redAccent,width:2)):null),
            onChanged:(v){notes[k]=v;save();})
        ]))
      ]));
  }
  @override Widget build(BuildContext context) => Scaffold(
    appBar:AppBar(title:Text(widget.trainingExample?'EXAMPLE BRIEFING':'COSS Brief Pro'),actions:[
      if(!widget.trainingExample) resetButton(compact:true),
      IconButton(tooltip:'Saved Briefings',onPressed:loaded && !resetting?showSavedBriefings:null,icon:const Icon(Icons.folder_open)),
      IconButton(tooltip:'Save Briefing',onPressed:loaded && !resetting?archiveBriefing:null,icon:const Icon(Icons.save_outlined))
    ]),
    body:!loaded?const Center(child:CircularProgressIndicator()):resetting?const Center(child:CircularProgressIndicator()):preview?buildPreview():buildEditor(),
    bottomNavigationBar:!loaded || resetting ? null : SafeArea(child:Padding(padding:const EdgeInsets.all(12),child:buildNavigation())));
  Future<void> movePage(int page, {bool skip=false}) async {
    FocusManager.instance.primaryFocus?.unfocus();
    setState((){
      if(skip && briefingPage<headings.length) { skippedPages.add(briefingPage); }
      else { skippedPages.remove(briefingPage); }
      openSubject=null;
      briefingPage=page.clamp(0,headings.length).toInt();
      reviewing=briefingPage==headings.length;
    });
    await save();
  }
  Future<void> openWrittenBriefing() async {
    final eco=(notes['0:8']??notes['6:8']??'').trim();
    if(eco.isNotEmpty)notes['0:8']=eco;
    crossed.remove('0:8');
    unawaited(playBriefingHorn());
    setState((){safetyQuestions=generateSafetyQuestions();safetyNeedsReview.clear();safetyUnderstood.clear();preview=true;});
    await save();
  }
  Widget buildNavigation(){
    if(preview){ return Row(children:[
      Expanded(child:OutlinedButton.icon(onPressed:(){setState((){preview=false;reviewing=true;briefingPage=headings.length;});},icon:const Icon(Icons.edit),label:const Text('Edit'))),
      const SizedBox(width:8),
      Expanded(child:FilledButton.icon(onPressed:archiveBriefing,icon:const Icon(Icons.save),label:const Text('Save brief'))),
    ]); }
    if(reviewing){ return Row(children:[
      Expanded(child:OutlinedButton(onPressed:()=>movePage(headings.length-1),child:const Text('Previous'))),
      const SizedBox(width:8),
      Expanded(child:FilledButton(onPressed:openWrittenBriefing,child:const Text('Written briefing'))),
    ]); }
    return Row(children:[
      Expanded(child:OutlinedButton(onPressed:briefingPage==0?null:()=>movePage(briefingPage-1),child:const Text('Previous'))),
      const SizedBox(width:6),
      Expanded(child:OutlinedButton(onPressed:()=>movePage(briefingPage+1,skip:true),child:const Text('Skip'))),
      const SizedBox(width:6),
      Expanded(child:FilledButton(onPressed:()=>movePage(briefingPage+1),child:const Text('Next'))),
    ]);
  }
  bool hasSectionAnswers(int i)=>List.generate(options[i].length,(j)=>keyFor(i,j)).any((k)=>!crossed.contains(k)&&((notes[k]??'').trim().isNotEmpty||(notes['extra:$k']??'').trim().isNotEmpty));
  Widget buildEditor(){
    final i=briefingPage;
    return Column(children:[
      Padding(padding:const EdgeInsets.fromLTRB(16,12,16,8),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Row(children:[
          Expanded(child:Text(reviewing?'REVIEW BRIEFING':'SECTION ${i+1} OF ${headings.length}',style:const TextStyle(color:Color(0xffe9c77c),fontWeight:FontWeight.w800))),
          TextButton(onPressed:()=>movePage(headings.length),child:const Text('Review / Edit')),
        ]),
        LinearProgressIndicator(value:reviewing?1:(i+1)/headings.length,color:const Color(0xffd8a93b),backgroundColor:const Color(0xff38332b)),
      ])),
      Expanded(child:ListView(key:ValueKey('brief-page-$i'),padding:const EdgeInsets.all(12),children:[
        if(!reviewing && i==0)...[
          Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(
            crossAxisAlignment:CrossAxisAlignment.stretch,children:[
              const Text('ATTACH PERSON AND PHONE NUMBER FOR EMERGENCY DETAILS',
                style:TextStyle(fontWeight:FontWeight.bold,color:Color(0xffb68b2b))),
              const SizedBox(height:6),
              const Text('Add the names and mobile numbers before the briefing. At the end, Send Emergency Details opens a prepared text message.'),
              const SizedBox(height:8),
              OutlinedButton.icon(
                onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const BriefingRecipientsPage())),
                icon:const Icon(Icons.person_add_alt_1),
                label:const Text('Add or edit recipients'),
              ),
            ]))),
          const SizedBox(height:8),
        ],
        if(reviewing)...[
          const Text('Review all sections before generating the briefing. Skipped or incomplete information must be checked against the approved safe system of work.',style:TextStyle(color:Colors.amber)),
          ...List.generate(headings.length,(j)=>Card(child:ListTile(
            title:Text('${j+1}. ${headings[j]}'),
            subtitle:Text(skippedPages.contains(j)?'Skipped — review required':hasSectionAnswers(j)?'Information recorded — verify':'No information recorded — review required',style:TextStyle(color:skippedPages.contains(j)||!hasSectionAnswers(j)?Colors.amber:null)),
            trailing:const Icon(Icons.edit_outlined),onTap:()=>movePage(j)))),
          const Text('That completes the briefing. Have you got any questions?',style:TextStyle(fontWeight:FontWeight.bold)),
          if(!widget.trainingExample) diagramPanel(),
        ]else...[
          if(i==0)...[
            if(!widget.trainingExample)cossProfilePanel(),
            Align(alignment:Alignment.centerRight,child:Image.asset('assets/think_atlas.gif',width:64,height:42)),
            if(!widget.trainingExample)OutlinedButton.icon(onPressed:openExampleBrief,icon:const Icon(Icons.school),label:const Text('Load example brief')),
          ],
          Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            Text('${i+1}. ${headings[i]}',style:const TextStyle(color:Color(0xffe9c77c),fontSize:22,fontWeight:FontWeight.w800)),
            const SizedBox(height:12),
            if(i==1)...[
              const Text('NATURE OF WORK',style:TextStyle(color:Color(0xffe9c77c),fontWeight:FontWeight.w800,fontSize:18)),
              const SizedBox(height:8),
              TextFormField(
                key:const ValueKey('nature-of-work'),
                initialValue:notes['1:4']??'',
                style:const TextStyle(color:Colors.black),
                minLines:2,maxLines:5,
                decoration:const InputDecoration(hintText:'Enter nature of work, e.g. grinding on points 2349A/B'),
                onChanged:(value){notes['1:4']=value;if(value.trim().isEmpty){crossed.add('1:4');}else{crossed.remove('1:4');}save();},
              ),
              const SizedBox(height:16),
              const Text('WORK LOCATION AND DETAILS',style:TextStyle(color:Color(0xffe9c77c),fontWeight:FontWeight.w800,fontSize:18)),
            ],
            ...(i==0?<int>[0,6,1,2,3,4,7,8,5]:i==1?<int>[0,6,7,1,2,3,5]:List<int>.generate(options[i].length,(j)=>j)).map((j)=>(i==1&&(j==6||j==7))?lineSelector(j):field(i,j)),
          ]))),
        ],
      ])),
    ]);
  }
  String briefingItem(String label, String value, String extra) {
    final v=value.trim();
    final e=extra.trim();
    final l=label.trim();
    String norm(String x) => x.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
    String main;
    if(v.isEmpty || norm(v)==norm(l)) { main=l; }
    else if(l=='DC third rail' || l=='DC fourth rail') { main=v; }
    else if(l.startsWith('25,000 V overhead') && v.toLowerCase().contains('25,000')) { main=v; }
    else if(norm(v).startsWith('${norm(l)} ') || (l.startsWith('Nine-foot rule') && norm(v).contains('nine foot rule'))) { main=v; }
    else if(norm(l)=='other' || norm(l)=='others' || norm(l).startsWith('other ')) { main=v.isEmpty ? e : v; }
    else if(l=='Rain' && norm(v)=='wet conditions') { main='Wet conditions'; }
    else if(norm(v).contains(norm(l))) { main=v; }
    else { main='$l: $v'; }
    if(e.isNotEmpty && norm(e)!=norm(v) && norm(e)!=norm(main)) main='$main — $e';
    return main;
  }
  String spokenSection(int i, List<String> items) {
    if(items.isEmpty) return '';
    final joined=items.join('; ');
    if(i==11) {
      final first=(notes['11:0']??'').trim();
      final kit=(notes['11:1']??'').trim();
      final hospital=(notes['11:2']??'').trim();
      final parts=<String>[];
      if(first.isNotEmpty)parts.add('Our first aider today is $first.');
      if(kit.isNotEmpty)parts.add('The first aid kit is $kit.');
      if(hospital.isNotEmpty && !hospital.toLowerCase().contains('confirm local'))parts.add('Our nearest hospital is $hospital.');
      return parts.join(' ');
    }
    if(i==6) {
      final unique=<String>[];
      for(final item in items) {
        if(item.toLowerCase().contains('nine-foot rule') && unique.any((x)=>x.toLowerCase().contains('nine-foot rule'))) continue;
        unique.add(item);
      }
      return unique.join('. ').replaceAll(RegExp(r'\\.\\s*\\.'), '.');
    }
    if(i==10) return items.join('. ');
    if(i==5) return 'The hazards to be aware of today are ${items.join('; ')}.';
    if(i==7) return 'The plant and equipment for this job are $joined.';
    if(i==8) return 'The PPE required today is $joined.';
    if(i==9) return 'The conditions today are $joined.';
    return joined;
  }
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
          final extra=(notes['extra:$k']??'').trim();
          final label=k=='6:6'?'Other electrical hazards':options[i][j];
          original.add('${headings[i]} — ${briefingItem(label,v,extra)}');
          compact.add(briefingItem(label,v,extra));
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
    final offline = 'Hello everyone. I’ll run through the recorded briefing arrangements.\n\n$source\n\nBefore we start, make sure you have all the tools, equipment and materials needed for the job so we do not keep returning to the vehicles. If you have any questions or problems, speak to me and we will sort them out before carrying on. Has anybody got any questions? Are we all happy with what we are doing?';
    final emergency = <String>[];
    for(final i in [10,11]){
      emergency.add(headings[i].toUpperCase());
      for(var j=0;j<options[i].length;j++){
        final k=keyFor(i,j);
        final value=contactValue(k);
        final extra=(notes['extra:$k']??'').trim();
        emergency.add('${options[i][j]}: ${value=='Not entered'?'Not recorded — verify before work':value}${extra.isEmpty||crossed.contains(k)?'':' — $extra'}');
      }
    }
    final shortBrief = [...compact, ...emergency].join('\n\n');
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
    await showDialog<void>(context:context,builder:(ctx)=>StatefulBuilder(builder:(dialogContext,refresh)=>AlertDialog(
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
          return Column(mainAxisSize:MainAxisSize.min,children:[
            startTimePanel(onStarted:(){if(dialogContext.mounted)refresh((){});}),
            Flexible(child:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            premiumBriefingHeader(mode=='short'?'SHORT COSS BRIEFING':'AI-ENHANCED COSS BRIEFING'),
            const SizedBox(height:14),
            Text(mode=='short'?'SHORT BRIEFING — REVIEW REQUIRED':usedOffline?'OFFLINE BRIEFING — REVIEW REQUIRED':'UNVERIFIED AI DRAFT — NOT AUTHORITY TO WORK',style:const TextStyle(color:Colors.amber,fontWeight:FontWeight.bold)),
            Container(width:double.infinity,padding:const EdgeInsets.all(14),decoration:BoxDecoration(color:Colors.white,border:Border.all(color:const Color(0xffc49a40)),borderRadius:BorderRadius.circular(18)),child:SelectableText(snapshot.data!,style:const TextStyle(color:Colors.black,fontSize:16,height:1.5))),
            ssowpReminder(),
            const Divider(),
            const Text('ORIGINAL RECORDED INFORMATION'),
            SelectableText(source),
            const Text('Check every detail. Only the original briefing remains in the app; generated wording is not saved or approved.')
            ]))),
          ]);
        })),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('RETURN TO ORIGINAL'))],
    )));
  }
  String contactValue(String key) {
    final value=(notes[key]??'').trim();
    return crossed.contains(key)||value.isEmpty?'Not entered':value;
  }
  Widget contactColumn(String title,List<String> values,{bool divider=false}) => Container(
    padding:const EdgeInsets.all(8),
    decoration:BoxDecoration(border:divider?const Border(left:BorderSide(color:Color(0xffc49a40))):null),
    child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(title,style:const TextStyle(color:Color(0xff805b16),fontWeight:FontWeight.w900,fontSize:15)),
      const SizedBox(height:6),
      ...values.map((value)=>Padding(padding:const EdgeInsets.only(bottom:4),child:Text(value,style:const TextStyle(color:Colors.black,fontSize:13)))),
    ]),
  );
  Widget premiumBriefingHeader(String kind) => Container(
    width:double.infinity,
    padding:const EdgeInsets.all(18),
    decoration:BoxDecoration(color:Colors.white,border:Border.all(color:const Color(0xffc49a40),width:2),borderRadius:BorderRadius.circular(20)),
    child:Column(crossAxisAlignment:CrossAxisAlignment.center,children:[
      if(companyLogo!=null && File(companyLogo!).existsSync()) Image.file(File(companyLogo!),height:90,fit:BoxFit.contain) else const Text('COSS BRIEF PRO',style:TextStyle(color:Color(0xff9a7227),fontSize:25,fontWeight:FontWeight.w900,letterSpacing:2)),
      if(companyName.isNotEmpty) Text(companyName,style:const TextStyle(color:Colors.black,fontSize:26,fontWeight:FontWeight.w900)),
      const Divider(color:Color(0xffc49a40),thickness:2),
      Text(kind,style:const TextStyle(color:Color(0xff956a1e),fontSize:22,fontWeight:FontWeight.bold)),
      const SizedBox(height:14),
      Container(
        decoration:BoxDecoration(border:Border.all(color:const Color(0xffc49a40)),borderRadius:BorderRadius.circular(8)),
        child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Expanded(child:contactColumn('COSS', [contactValue('0:0'), 'Tel: ${contactValue('0:6')}'])),
          Expanded(child:contactColumn('PICOP', [contactValue('0:3'), 'Tel: ${contactValue('0:4')}'], divider:true)),
          Expanded(child:contactColumn('ES', [contactValue('0:1'), 'Tel: ${contactValue('0:2')}'], divider:true)),
          Expanded(child:contactColumn('ECO', [contactValue('0:7'), 'Tel: ${contactValue('0:8')}'], divider:true)),
        ]),
      ),
      const SizedBox(height:10),
      Text('ELR: ${notes['1:0']??'—'}   |   Location: ${notes['1:3']??'—'}',style:const TextStyle(color:Colors.black87)),
    ]),
  );
  Future<void> sendEmergencyText() async {
    if (widget.trainingExample) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Emergency texting is disabled for training examples.')));
      return;
    }
    final lines = <String>['COSS EMERGENCY CONTACT DETAILS'];
    for (final i in [0, 1, 10, 11]) {
      for (var j = 0; j < options[i].length; j++) {
        if (i == 0 && ![0,1,2,3,4,6,7,8].contains(j)) continue;
        if (i == 1 && ![0,1,2,3].contains(j)) continue;
        if (i == 11 && ![0,1,2].contains(j)) continue;
        final k = keyFor(i,j);
        final value = (notes[k] ?? '').trim();
        final extra = (notes['extra:$k'] ?? '').trim();
        lines.add('${options[i][j]}: ${crossed.contains(k) ? 'Not applicable - verify' : [value,extra].where((v)=>v.isNotEmpty).join(' - ').isEmpty ? 'Not recorded - verify' : [value,extra].where((v)=>v.isNotEmpty).join(' - ')}');
      }
    }
    final message = lines.join('\n');
    final selected = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const BriefingRecipientsPage(selectForSms: true)));
    if (!mounted || selected == null) return;
    final recipient = Map<String, dynamic>.from(jsonDecode(selected) as Map);
    final phone = (recipient['phone'] ?? '').toString();
    final name = (recipient['name'] ?? '').toString();
    if (phone.isEmpty || name.isEmpty) return;
    try {
      final uri = Uri(scheme: 'sms', path: phone.replaceAll(RegExp(r'[^0-9+]'), ''), query: 'body=${Uri.encodeComponent(message)}');
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        throw StateError('No SMS app available');
      }
      if (!mounted) return;
      // The SMS URI only opens the composer. The platform cannot verify delivery.
      final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
        title: const Text('Confirm emergency text'),
        content: Text('Did you press Send in your messaging app to send the emergency details to $name ($phone)? Opening the messaging app alone does not count.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Not sent')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('I sent it')),
        ],
      ));
      if (confirmed == true) {
        await EmergencySendLog.append(emergencyBriefingId, EmergencySendRecord(name, phone, DateTime.now()));
        await refreshEmergencySendRecords();
      }
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open text messaging. Use your phone messaging app.')));
    }
  }
  Widget ssowpReminder()=>Container(width:double.infinity,margin:const EdgeInsets.symmetric(vertical:12),padding:const EdgeInsets.all(12),decoration:BoxDecoration(color:const Color(0xffffff00),borderRadius:BorderRadius.circular(8)),child:const Text('(Please check all details are correct with your SSOWP.)',textAlign:TextAlign.center,style:TextStyle(color:Colors.black,fontWeight:FontWeight.bold,fontSize:16)));
  Widget buildPreview()=>Column(children:[
    Padding(padding:const EdgeInsets.fromLTRB(12,4,12,0),child:startTimePanel()),
    Expanded(child:ListView(padding:const EdgeInsets.all(16),children:[
    premiumBriefingHeader('COSS SAFETY BRIEFING'),
    OutlinedButton.icon(onPressed:editBranding,icon:const Icon(Icons.business),label:const Text('Optional company letterhead')),
    const Text('COSS SAFETY BRIEFING – DRAFT',style:TextStyle(fontSize:22,fontWeight:FontWeight.bold)),
    const SizedBox(height:8),
    const Text('Demonstration / draft only. Check all details against the approved briefing and current site arrangements. Not authority to work.',style:TextStyle(color:Colors.amber)),
    const SizedBox(height:12),
    if(widget.trainingExample) const Text('EXAMPLE BRIEFING',style:TextStyle(color:Colors.amber,fontWeight:FontWeight.bold)),
    FilledButton.icon(onPressed:archiveBriefing,icon:const Icon(Icons.save),label:const Text('SAVE BRIEFING')),
    const SizedBox(height:8),
    FilledButton.icon(
      onPressed:sendEmergencyText,
      style:FilledButton.styleFrom(backgroundColor: emergencySendRecords.isEmpty ? Colors.orange : Colors.green,foregroundColor:Colors.white),
      icon:Icon(emergencySendRecords.isEmpty ? Icons.notifications_active : Icons.check_circle),
      label:Text(emergencySendRecords.isEmpty ? 'SEND EMERGENCY TEXT — PENDING' : 'SEND EMERGENCY TEXT — RECORDED'),
    ),
    FutureBuilder<List<EmergencySendRecord>>(
      future:EmergencySendLog.load(emergencyBriefingId),
      builder:(context,snapshot)=>EmergencySendHistory(records:snapshot.data ?? emergencySendRecords),
    ),
    const SizedBox(height:8),
    OutlinedButton.icon(onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const BriefingRecipientsPage())),icon:const Icon(Icons.contacts),label:const Text('SAVED RECIPIENTS & EMERGENCY NUMBERS')),
    const SizedBox(height:8),
    FilledButton.icon(onPressed:enhanceBriefing,style:FilledButton.styleFrom(backgroundColor:Colors.amber,foregroundColor:Colors.black),icon:const Icon(Icons.auto_awesome),label:const Text('GENERATE SMART BRIEFING')),
    const SizedBox(height:18),
    Container(color:Colors.white,padding:const EdgeInsets.all(18),child:DefaultTextStyle(style:const TextStyle(color:Colors.black,fontSize:16,height:1.5),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text('Morning everyone, I’m ${(notes[keyFor(0,0)]??'').trim().isEmpty ? '[COSS name not entered]' : notes[keyFor(0,0)]!.trim()}, your COSS today. I’ll run through the arrangements. Please hold your questions until the end of the briefing.'),
    if(!crossed.contains('1:4') && (notes['1:4']??'').trim().isNotEmpty)...[
      const SizedBox(height:16),
      const Text('Nature of Work',style:TextStyle(color:Colors.black,backgroundColor:Color(0xffffdfb5),fontSize:18,fontWeight:FontWeight.w800)),
      const SizedBox(height:6),
      Text((notes['1:4']??'').trim()),
    ],
    ...List.generate(headings.length,(i){
      final active=<String>[];
      for(var j=0;j<options[i].length;j++){
        final k=keyFor(i,j);
        final value=(notes[k]??'').trim();
        final extra=(notes['extra:$k']??'').trim();
        if(k=='0:0'||k=='1:4'||crossed.contains(k)||(value.isEmpty && extra.isEmpty))continue;
        // Preserve the exact saved value; only shorten surrounding wording.
        active.add(briefingItem(options[i][j],value,extra));
      }
      if(active.isEmpty)return const SizedBox.shrink();
      return Padding(padding:const EdgeInsets.only(top:16),child:Column(
        crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(headings[i],style:const TextStyle(color:Colors.black,backgroundColor:Color(0xffffdfb5),fontSize:18,fontWeight:FontWeight.w800)),
          const SizedBox(height:6),
          Text(spokenSection(i,active)),
        ]));
    }),
    const SizedBox(height:24),
    ]))),
    if(!widget.trainingExample) diagramPanel(),
    const SizedBox(height:28),
    const Text('Final briefing confirmation',style:TextStyle(fontSize:22,fontWeight:FontWeight.bold)),
    const SizedBox(height:12),
    const Text('Before we start, make sure you’ve got all the tools, equipment and materials you need to complete the job, so we’re not having to keep going back to the vehicles.'),
    const SizedBox(height:12),
    const Text('If you’ve got any questions or you’re unsure about anything, please ask me. If any problems arise during the work, come and speak to me and we’ll get them sorted before carrying on.'),
    const SizedBox(height:12),
    const Text('What are the main risks associated with today’s work, and what control measures have we put in place to protect ourselves?'),
    const SizedBox(height:18),
    const Text('Do not proceed until questions have been answered and everyone has confirmed understanding.',style:TextStyle(color:Colors.amber)),
    ssowpReminder(),
    const SizedBox(height:24),
    const Text('Safety Questions & Understanding',style:TextStyle(
      color:Color(0xffe9c77c),fontSize:22,fontWeight:FontWeight.w900)),
    const SizedBox(height:8),
    const Text('Ask the team these questions based on the recorded briefing. Reveal the recorded details after they respond. Missing controls must be clarified by the COSS; this check is not authority to work.'),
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
          Wrap(spacing:8,children:[
            OutlinedButton(onPressed:()=>setState((){safetyUnderstood.add(i);safetyNeedsReview.remove(i);}),child:const Text('Understanding confirmed')),
            OutlinedButton(onPressed:()=>setState((){safetyNeedsReview.add(i);safetyUnderstood.remove(i);}),child:const Text('Explain again')),
          ]),
          if(safetyNeedsReview.contains(i)) const Text('Further explanation required',style:TextStyle(color:Colors.redAccent,fontWeight:FontWeight.bold)),
          if(safetyUnderstood.contains(i)) const Text('Understanding confirmed',style:TextStyle(color:Colors.green)),
        ],
      )));
    }),
    const SizedBox(height:16),
    const Text('Does anyone have any safety concerns or questions regarding today’s briefing?',style:TextStyle(fontWeight:FontWeight.bold)),
    if(safetyUnderstood.length!=safetyQuestions.length) const Text('Understanding checks outstanding. Address any misunderstanding before work starts.',style:TextStyle(color:Colors.amber)),
    ])),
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
          minScale:fitScale,maxScale:fitScale*9,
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

class _LaunchIntro extends StatefulWidget {
  const _LaunchIntro({required this.child});
  final Widget child;

  @override
  State<_LaunchIntro> createState() => _LaunchIntroState();
}

class _LaunchIntroState extends State<_LaunchIntro> {
  final player = VideoPlayerController.asset('assets/coss_intro.mp4');
  bool opening = true;
  Timer? timeout;

  @override
  void initState() {
    super.initState();
    player.addListener(onPlayback);
    timeout = Timer(const Duration(seconds: 16), finish);
    start();
  }

  Future<void> start() async {
    try {
      await player.initialize();
      if (!mounted || !opening) return;
      await player.setVolume(0);
      if (!mounted || !opening) return;
      await player.setPlaybackSpeed(1.3);
      if (!mounted || !opening) return;
      setState(() {});
      await player.play();
    } catch (_) {
      finish();
    }
  }

  void onPlayback() {
    if (player.value.hasError || player.value.isCompleted) finish();
  }

  void finish() {
    if (!mounted || !opening) return;
    timeout?.cancel();
    player.removeListener(onPlayback);
    setState(() => opening = false);
    player.dispose();
  }

  @override
  void dispose() {
    timeout?.cancel();
    if (opening) {
      player.removeListener(onPlayback);
      player.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(fit: StackFit.expand, children: [
      ExcludeFocus(excluding: opening, child: widget.child),
      if (opening)
        BlockSemantics(child: ColoredBox(
          color: Colors.black,
          child: Center(child: player.value.isInitialized
              ? AspectRatio(aspectRatio: player.value.aspectRatio, child: VideoPlayer(player))
              : const SizedBox.shrink()),
        )),
    ]);
  }
}
