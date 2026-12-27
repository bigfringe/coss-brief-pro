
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

// Keep the original wording and field order in every recorded section.
Map<String,List<({String label,String detail})>> briefSections(
    Map<String,String> values,Set<String> excluded) {
  final result=<String,List<({String label,String detail})>>{};
  for(var i=0;i<headings.length;i++){
    for(var j=0;j<options[i].length;j++){
      final key='$i:$j';
      if(excluded.contains(key))continue;
      final value=(values[key]??'').trim();
      final extra=(values['extra:$key']??'').trim();
      if(value.isEmpty && extra.isEmpty)continue;
      final label=key=='6:6'?'Other electrical hazards':options[i][j];
      final detail=[if(value.isNotEmpty)value,if(extra.isNotEmpty && extra!=value)extra].join('\n');
      final items=result.putIfAbsent(headings[i],()=>[]);
      items.add((label:label==detail || label=='Other'?'':label,detail:detail));
    }
  }
  return result;
}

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
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xffe5bf77),
        brightness: Brightness.dark).copyWith(primary: const Color(0xfff0cd87),
        surface: const Color(0xff17212d), outline: const Color(0xff687789)),
      scaffoldBackgroundColor: const Color(0xff0c131d),
      appBarTheme: const AppBarTheme(backgroundColor: Color(0xff101a26),
        foregroundColor: Color(0xfff0cd87), centerTitle:false, scrolledUnderElevation:0,
        titleTextStyle: TextStyle(color: Colors.white,fontSize:19,fontWeight:FontWeight.w700)),
      cardTheme: CardThemeData(color: const Color(0xff172330), elevation:0,
        margin: const EdgeInsets.symmetric(vertical:6),
        shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(16),
          side:const BorderSide(color:Color(0xff304051)))),
      filledButtonTheme: FilledButtonThemeData(style:FilledButton.styleFrom(
        backgroundColor:const Color(0xffedc77e),foregroundColor:const Color(0xff17130c),
        minimumSize:const Size(0,50),padding:const EdgeInsets.symmetric(horizontal:12,vertical:12),
        textStyle:const TextStyle(fontSize:16,fontWeight:FontWeight.w700),
        shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12)))),
      outlinedButtonTheme:OutlinedButtonThemeData(style:OutlinedButton.styleFrom(
        minimumSize:const Size(0,48),padding:const EdgeInsets.symmetric(horizontal:10,vertical:10),
        shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12)))),
      expansionTileTheme: const ExpansionTileThemeData(iconColor: Color(0xffe9c77c), collapsedIconColor: Color(0xffe9c77c)),
      inputDecorationTheme:InputDecorationTheme(filled:true,fillColor:const Color(0xfff6f8fa),
        hintStyle:const TextStyle(color:Color(0xff576473)),labelStyle:const TextStyle(color:Colors.black),
        enabledBorder:OutlineInputBorder(borderSide:BorderSide.none,borderRadius:BorderRadius.circular(10)),
        focusedBorder:OutlineInputBorder(borderSide:const BorderSide(color:Color(0xffedc77e),width:2),borderRadius:BorderRadius.circular(10)))),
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
    decoration:BoxDecoration(gradient:const LinearGradient(colors:[Color(0xff25394b),Color(0xff172330)]),borderRadius:BorderRadius.circular(16)),
    child:Listener(
      onPointerDown:(_){profileHold?.cancel();profileHold=Timer(const Duration(seconds:3),(){profileHold=null;if(mounted)unawaited(editCossProfile());});},
      onPointerUp:(_){profileHold?.cancel();profileHold=null;},
      onPointerCancel:(_){profileHold?.cancel();profileHold=null;},
      child:Row(children:[
        if(cossProfilePhoto!=null && File(cossProfilePhoto!).existsSync()) CircleAvatar(radius:28,backgroundImage:FileImage(File(cossProfilePhoto!)))
        else const CircleAvatar(radius:28,backgroundColor:Color(0xffd8a93b),child:Icon(Icons.person,color:Colors.black)),
        const SizedBox(width:12),
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          const Text('COSS PROFILE',style:TextStyle(color:Color(0xffffd580),letterSpacing:1.4,fontWeight:FontWeight.bold)),
          Text(cossProfileName.isEmpty?'Set up your COSS profile':cossProfileName,style:const TextStyle(color:Colors.white,fontSize:18,fontWeight:FontWeight.bold)),
          Text(cossProfilePts.isEmpty?'PTS number required':'PTS: $cossProfilePts',style:const TextStyle(color:Colors.white70)),
          if(contactValue('0:6')!='Not entered') Text(contactValue('0:6'),style:const TextStyle(color:Color(0xfff0cd87),fontSize:17)),
          const SizedBox(height:6),
          const Text('Hold for 3 seconds to edit',style:TextStyle(color:Colors.white70,fontSize:13)),
        ])),
        const Icon(Icons.touch_app_outlined,color:Color(0xfff0cd87)),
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
        final excluded=Set<String>.from(data['crossed'] as List);
        final saved=DateTime.tryParse(data['date'].toString())?.toLocal();
        final dateLabel=saved==null?'Date unavailable':MaterialLocalizations.of(ctx).formatMediumDate(saved);
        final timeLabel=saved==null?'':TimeOfDay.fromDateTime(saved).format(ctx);
        final elr=excluded.contains('1:0')?'':(values['1:0']??'').toString().trim();
        return Card(child:ListTile(title:Text(data['example']==true?'Training example':elr.isEmpty?'Site briefing':elr),
          subtitle:Text('$dateLabel  $timeLabel'),trailing:const Icon(Icons.chevron_right),onTap:(){
          Navigator.pop(ctx);
          showDialog<void>(context:context,builder:(detail)=>AlertDialog(title:const Text('Saved briefing — read only'),content:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            if(data['example']==true)const Text('Training example',style:TextStyle(color:Colors.amber)),
            const Text('Saved record only. This does not authorise work.'),
            const SizedBox(height:12),
            writtenSections(Map<String,String>.from(values),excluded),
            for(final path in (data['diagramPaths'] as List).whereType<String>()) if(File(path).existsSync()) Image.file(File(path)),
          ])),actions:[TextButton(onPressed:()=>Navigator.pop(detail),child:const Text('Close'))]));
        }));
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
          Padding(padding:const EdgeInsets.only(bottom:7),child:Text(k=='0:8'?'ECO contact number (if available)':label,style:TextStyle(fontWeight:FontWeight.w600,color:k=='0:8'?const Color(0xffff9999):null,decoration:excluded?TextDecoration.lineThrough:null))),
          if(!excluded && quickChoices.containsKey(k)) quickChoiceField(k,label),
           if(!excluded && !quickChoices.containsKey(k)) TextFormField(style:const TextStyle(color:Colors.black),key:ValueKey('field-$k'),controller:controllers.putIfAbsent(k,()=>TextEditingController(text:notes[k]??'')),
            maxLines:k=='0:8'?1:null,keyboardType:k=='0:8'?TextInputType.phone:null,decoration:InputDecoration(hintText:k=='0:8'?'Enter ECO contact number':k=='4:3'?'Enter crossing point details':label=='Other'?'Enter other details':'Enter details',isDense:true,enabledBorder:k=='0:8'?OutlineInputBorder(borderRadius:BorderRadius.circular(12),borderSide:const BorderSide(color:Colors.redAccent,width:2)):null,focusedBorder:k=='0:8'?OutlineInputBorder(borderRadius:BorderRadius.circular(12),borderSide:const BorderSide(color:Colors.redAccent,width:2)):null),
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
    body:SafeArea(bottom:false,child:Align(alignment:Alignment.topCenter,child:ConstrainedBox(
      constraints:const BoxConstraints(maxWidth:840),
      child:!loaded || resetting?const Center(child:CircularProgressIndicator()):preview?buildPreview():buildEditor()))),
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
          Expanded(child:Text(reviewing?'Review your briefing':'Section ${i+1} of ${headings.length}',style:const TextStyle(color:Color(0xfff0cd87),fontSize:16,fontWeight:FontWeight.w700))),
          if(!reviewing)TextButton.icon(onPressed:()=>movePage(headings.length),icon:const Icon(Icons.list_alt),label:const Text('Review')),
        ]),
        Row(children:[for(var n=0;n<headings.length;n++)Expanded(child:Container(
          height:5,margin:const EdgeInsets.symmetric(horizontal:1),
          decoration:BoxDecoration(borderRadius:BorderRadius.circular(4),
            color:n==i?const Color(0xffffd580):skippedPages.contains(n)?Colors.orange:
              n<i?const Color(0xff91a6bd):const Color(0xff354352))))]),
      ])),
      Expanded(child:ListView(key:ValueKey('brief-page-$i'),padding:const EdgeInsets.all(12),children:[
        if(!reviewing && i==0)...[
          if(!widget.trainingExample)cossProfilePanel(),
          Card(child:ListTile(
            leading:const Icon(Icons.contacts_outlined,color:Color(0xffedc77e)),
            title:const Text('Emergency text recipients'),
            subtitle:const Text('Add names and numbers for the prepared message.'),
            trailing:const Icon(Icons.chevron_right),
            onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const BriefingRecipientsPage())),
          )),
          if(!widget.trainingExample)TextButton.icon(onPressed:openExampleBrief,icon:const Icon(Icons.school_outlined),label:const Text('View training example')),
        ],
        if(reviewing)...[
          const Text('Check each section against the approved safe system of work. Tap a section to edit it.',style:TextStyle(height:1.5)),
          const SizedBox(height:10),
          ...List.generate(headings.length,(j){
            final recorded=hasSectionAnswers(j);
            final attention=skippedPages.contains(j)||!recorded;
            return Card(child:ListTile(
              leading:CircleAvatar(backgroundColor:const Color(0xff263647),child:Text('${j+1}')),
              title:Text(headings[j],style:const TextStyle(fontWeight:FontWeight.w600)),
              subtitle:Text(skippedPages.contains(j)?'Skipped · Review required':recorded?'Recorded · Check details':'Empty · Review required',
                style:TextStyle(color:attention?const Color(0xffffcc80):Colors.white70)),
              trailing:const Icon(Icons.chevron_right),onTap:()=>movePage(j)));
          }),
          if(!widget.trainingExample) diagramPanel(),
        ]else...[

          Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            Text(headings[i],style:const TextStyle(color:Colors.white,fontSize:22,fontWeight:FontWeight.w700)),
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
              const Divider(),
            ],
            ...(i==0?<int>[0,6,1,2,3,4,7,8,5]:i==1?<int>[0,6,7,1,2,3,5]:List<int>.generate(options[i].length,(j)=>j)).map((j)=>(i==1&&(j==6||j==7))?lineSelector(j):field(i,j)),
          ]))),
        ],
      ])),
    ]);
  }
  static const closing = 'Before we start, check that you have the tools, equipment and materials you need. If anything is unclear or changes during the work, raise it with me before continuing.';
  static const question = 'What are the main risks on this job, and how will we control them?';
  static const hold = 'Do not proceed until all questions have been answered and everyone has confirmed they understand the arrangements.';

  String get introduction {
    final who=contactValue('0:0').split(' — PTS ').first;
    final lead=who=='Not entered'?'COSS name not recorded.':'I’m $who, your COSS for this shift.';
    return 'Hello everyone. $lead We’ll cover the job, where we’ll be working and how we’ll manage the risks. If anything is unclear, please ask as we go.';
  }

  Widget paper(List<Widget> children)=>Container(
    width:double.infinity,padding:const EdgeInsets.all(18),
    decoration:BoxDecoration(color:Colors.white,borderRadius:BorderRadius.circular(16)),
    child:DefaultTextStyle(style:const TextStyle(color:Color(0xff172330),fontSize:16,height:1.45),
      child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:children)));

  Widget writtenSections(Map<String,String> values,Set<String> excluded,{bool live=false}){
    final sections=briefSections(values,excluded);
    return paper([
      if(live)Text(introduction,style:const TextStyle(fontSize:17,height:1.5)),
      for(final section in sections.entries)...[
        const SizedBox(height:16),
        Container(padding:const EdgeInsets.symmetric(vertical:9,horizontal:12),
          decoration:const BoxDecoration(color:Color(0xffedf1f5),
            border:Border(left:BorderSide(color:Color(0xffab7723),width:4))),
          child:Text(section.key,style:const TextStyle(fontWeight:FontWeight.w800,fontSize:17))),
        for(final item in section.value)Padding(
          padding:const EdgeInsets.only(top:10,left:4),
          child:Text.rich(TextSpan(children:[
            if(item.label.isNotEmpty)TextSpan(text:'${item.label}\n',
              style:const TextStyle(color:Color(0xff63502a),fontSize:14,fontWeight:FontWeight.w700)),
            TextSpan(text:item.detail),
          ]))),
      ],
      if(sections.isEmpty)const Text('No briefing details recorded.'),
    ]);
  }

  Future<void> enhanceBriefing() async {
    final sections=briefSections(notes,crossed);
    if(sections.isEmpty)return;
    final source=sections.entries.map((section)=>[
      section.key,
      for(final item in section.value)
        item.label.isEmpty?item.detail:'${item.label} — ${item.detail}',
    ].join('\n')).join('\n\n');
    final mode = await showDialog<String>(context:context,builder:(ctx)=>SimpleDialog(
      title:const Text('Choose briefing method'),
      children:[
        SimpleDialogOption(onPressed:()=>Navigator.pop(ctx,'auto'),child:const Text('Automatic — local AI or offline')),
        SimpleDialogOption(onPressed:()=>Navigator.pop(ctx,'local'),child:const Text('Local AI — where supported')),
        SimpleDialogOption(onPressed:()=>Navigator.pop(ctx,'offline'),child:const Text('Offline briefing · Recorded details')),
        SimpleDialogOption(onPressed:()=>Navigator.pop(ctx,'short'),child:const Text('Short briefing — compact offline summary')),
        SimpleDialogOption(onPressed:()=>Navigator.pop(ctx,'spoken'),child:const Text('Spoken draft · On-device AI')),
        const ListTile(enabled:false,title:Text('Online AI'),subtitle:Text('Not configured yet')),
      ]));
    if(!mounted || mode==null)return;
    final offline = '$introduction\n\n$source\n\nBefore work starts\n$closing\n\n$question\n\n$hold';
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
    final shortBrief = [
      for(final section in sections.entries)
        if(section.key!=headings[10] && section.key!=headings[11])
          [section.key,for(final item in section.value)
            item.label.isEmpty?item.detail:'${item.label} — ${item.detail}'].join('\n'),
      ...emergency,
    ].join('\n');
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
      insetPadding:const EdgeInsets.symmetric(horizontal:12,vertical:20),
      contentPadding:const EdgeInsets.fromLTRB(14,12,14,0),
      title:Text(widget.trainingExample?'Training example':'Briefing draft'),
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
            premiumBriefingHeader(mode=='short'?'Short briefing':usedOffline?'Offline briefing':'AI briefing draft'),
            const SizedBox(height:14),
            Text(mode=='short'?'SHORT BRIEFING — REVIEW REQUIRED':usedOffline?'OFFLINE BRIEFING — REVIEW REQUIRED':'UNVERIFIED AI DRAFT — NOT AUTHORITY TO WORK',style:const TextStyle(color:Colors.amber,fontWeight:FontWeight.bold)),
            Container(width:double.infinity,padding:const EdgeInsets.all(14),decoration:BoxDecoration(color:Colors.white,border:Border.all(color:const Color(0xffc49a40)),borderRadius:BorderRadius.circular(18)),child:SelectableText(snapshot.data!,style:const TextStyle(color:Colors.black,fontSize:16,height:1.5))),
            ssowpReminder(),
            const Divider(),
            const Text('Original details',style:TextStyle(fontSize:19,fontWeight:FontWeight.bold)),
            const Text('Check the draft against these details. Only the original entries are saved. Generated wording is unapproved.'),
            const SizedBox(height:12),
            SelectableText(source,style:const TextStyle(height:1.45)),
            ]))),
          ]);
        })),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Back to briefing'))],
    )));
  }
  String contactValue(String key) {
    final value=(notes[key]??'').trim();
    return crossed.contains(key)||value.isEmpty?'Not entered':value;
  }
  Widget premiumBriefingHeader(String kind)=>paper([
    if(companyLogo!=null && File(companyLogo!).existsSync())
      Image.file(File(companyLogo!),height:68,fit:BoxFit.contain),
    Text(companyName.isEmpty?'COSS BRIEF PRO':companyName,
      style:const TextStyle(fontSize:15,letterSpacing:1.2,color:Color(0xff805915),fontWeight:FontWeight.w800)),
    Text(kind,style:const TextStyle(fontSize:23,height:1.25,fontWeight:FontWeight.w800)),
    const Divider(color:Color(0xffb48839),height:24,thickness:2),
    Text('ELR  ·  ${contactValue('1:0')}',style:const TextStyle(fontWeight:FontWeight.bold)),
    Text('Access and egress  ·  ${contactValue('1:3')}'),
    const SizedBox(height:14),
    LayoutBuilder(builder:(context,box){
      final cols=(box.maxWidth/MediaQuery.textScalerOf(context).scale(158)).floor().clamp(1,4);
      return Wrap(spacing:8,runSpacing:8,children:[
        for(final role in const [('COSS',0,6),('PICOP',3,4),('ES',1,2),('ECO',7,8)])
          Container(width:(box.maxWidth-8*(cols-1))/cols,padding:const EdgeInsets.all(10),
            decoration:BoxDecoration(color:const Color(0xffeef2f6),borderRadius:BorderRadius.circular(8)),
            child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text(role.$1,style:const TextStyle(color:Color(0xff785212),fontWeight:FontWeight.w800,fontSize:14)),
              Text(contactValue('0:${role.$2}'),style:const TextStyle(fontWeight:FontWeight.w600)),
              Text(contactValue('0:${role.$3}')),
            ])),
      ]);
    }),
  ]);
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
  Widget ssowpReminder()=>Container(width:double.infinity,margin:const EdgeInsets.symmetric(vertical:12),padding:const EdgeInsets.all(14),
    decoration:BoxDecoration(color:const Color(0xffffeaba),borderRadius:BorderRadius.circular(12)),
    child:const Text('Check every detail against your SSOWP and the current site arrangements.',style:TextStyle(color:Color(0xff372508),fontWeight:FontWeight.w700,height:1.4)));
  Widget buildPreview()=>Column(children:[
    Padding(padding:const EdgeInsets.fromLTRB(12,4,12,0),child:startTimePanel()),
    Expanded(child:ListView(padding:const EdgeInsets.all(16),children:[
    premiumBriefingHeader('COSS safety briefing'),
    const SizedBox(height:12),
    Text(widget.trainingExample?'TRAINING EXAMPLE  ·  DRAFT':'DEMONSTRATION  ·  DRAFT',style:const TextStyle(color:Color(0xffffd580),letterSpacing:1.4,fontWeight:FontWeight.w800)),
    const Text('Check this draft against the approved briefing and current site arrangements. It does not authorise work.',style:TextStyle(height:1.45)),
    const SizedBox(height:10),
    OutlinedButton.icon(onPressed:editBranding,icon:const Icon(Icons.business),label:const Text('Edit company letterhead')),
    const SizedBox(height:8),
    FilledButton.icon(
      onPressed:widget.trainingExample?null:sendEmergencyText,
      style:FilledButton.styleFrom(backgroundColor:const Color(0xff9d3037),foregroundColor:Colors.white),
      icon:const Icon(Icons.sms_outlined),
      label:Text(widget.trainingExample?'Emergency text disabled in training':'Prepare emergency text'),
    ),
    FutureBuilder<List<EmergencySendRecord>>(
      future:EmergencySendLog.load(emergencyBriefingId),
      builder:(context,snapshot)=>EmergencySendHistory(records:snapshot.data ?? emergencySendRecords),
    ),
    const SizedBox(height:8),
    OutlinedButton.icon(onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const BriefingRecipientsPage())),icon:const Icon(Icons.contacts_outlined),label:const Text('Recipients and emergency numbers')),
    const SizedBox(height:8),
    FilledButton.icon(onPressed:enhanceBriefing,icon:const Icon(Icons.auto_awesome),label:const Text('Generate smart briefing')),
    const SizedBox(height:18),
    writtenSections(notes,crossed,live:true),
    if(!widget.trainingExample) diagramPanel(),
    const SizedBox(height:18),
    paper(const [
      Text('Before work starts',style:TextStyle(fontSize:21,fontWeight:FontWeight.w800)),
      SizedBox(height:10),
      Text(closing),
      SizedBox(height:12),
      Text(question,style:TextStyle(fontWeight:FontWeight.w700)),
      SizedBox(height:12),
      Text(hold,style:TextStyle(color:Color(0xff8a252d),fontWeight:FontWeight.w700)),
    ]),
    ssowpReminder(),
    const SizedBox(height:24),
    const Text('Check understanding',style:TextStyle(color:Color(0xffe9c77c),fontSize:22,fontWeight:FontWeight.w800)),
    const SizedBox(height:8),
    const Text('Ask each question before showing the recorded answer. The COSS must clarify any missing controls. This check does not authorise work.',style:TextStyle(height:1.45)),
    ...List<Widget>.generate(safetyQuestions.length,(i){
      final item=safetyQuestions[i];
      return Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(
        crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('Question ${i+1}',style:const TextStyle(color:Color(0xffedc77e),fontWeight:FontWeight.w700)),
          const SizedBox(height:6),
          Text(item.question,style:const TextStyle(fontSize:17,height:1.4,fontWeight:FontWeight.w600)),
          TextButton.icon(
            onPressed:()=>showSafetyAnswer(i),
            icon:const Icon(Icons.visibility),
            label:const Text('Show answer · COSS only'),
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
  bool opening = true;
  Timer? timeout;

  @override
  void initState() {
    super.initState();
    timeout = Timer(const Duration(milliseconds: 2600), finish);
  }

  void finish() {
    if (!mounted || !opening) return;
    timeout?.cancel();
    setState(() => opening = false);
  }

  @override
  void dispose() {
    timeout?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return Stack(fit: StackFit.expand, children: [
      ExcludeFocus(excluding: opening, child: widget.child),
      if (opening)
        BlockSemantics(child: Material(color: Colors.black, child: SafeArea(
          child: Semantics(button:true,label:'Think Atlas. Skip introduction',
            child:GestureDetector(behavior:HitTestBehavior.opaque,onTap:finish,
              child:Center(child:TweenAnimationBuilder<double>(
                tween:Tween(begin:still?1.0:0.0,end:1.0),
                duration:const Duration(milliseconds:850),curve:Curves.easeOutCubic,
                builder:(context,value,child)=>Opacity(opacity:value,child:child),
                child:Padding(padding:const EdgeInsets.all(20),child:Column(
                  mainAxisSize:MainAxisSize.min,children:[
                    Flexible(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:480),
                      child:Image.asset('assets/think_atlas_spartan.webp',
                        fit:BoxFit.contain,excludeFromSemantics:true,
                        errorBuilder:(_,error,stack)=>const SizedBox.shrink()))),
                    const SizedBox(height:12),
                    const FittedBox(fit:BoxFit.scaleDown,child:Text('THINK ATLAS',
                      style:TextStyle(fontFamily:'serif',fontSize:32,letterSpacing:5,
                        color:Color(0xffedc77e),fontWeight:FontWeight.w700))),
                    const SizedBox(height:10),
                    const FittedBox(fit:BoxFit.scaleDown,child:Text('COSS BRIEF PRO',
                      style:TextStyle(color:Colors.white70,fontSize:14,letterSpacing:3))),
                  ])),
              )),
            ),
          ),
        ))),
    ]);
  }
}
