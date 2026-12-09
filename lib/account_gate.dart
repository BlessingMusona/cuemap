import 'dart:async';
import 'team_workspace.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final db = Supabase.instance.client;
class AccountGate extends StatefulWidget {
  final Widget Function(String userId, VoidCallback signOut) workspace;
  const AccountGate({super.key, required this.workspace});
  @override State<AccountGate> createState() => _AccountGateState();
}
class _AccountGateState extends State<AccountGate> {
  late StreamSubscription<AuthState> sub;
  Map<String,dynamic>? profile;
  String? error;
  bool loading = true;
  int generation = 0;
  @override void initState() { super.initState(); sub = db.auth.onAuthStateChange.listen((_) => refresh()); refresh(); }
  @override void dispose() { sub.cancel(); super.dispose(); }
  Future<void> refresh() async {
    final g = ++generation;
    if (!mounted) return;
    setState(() { loading = true; error = null; profile = null; });
    try {
      final user = db.auth.currentUser;
      final p = user == null ? null : await db.from('profiles').select().eq('id', user.id).single();
      if (mounted && g == generation) setState(() { profile = p; loading = false; });
    } catch(e) { if (mounted && g == generation) setState(() { error = '$e'; loading = false; }); }
  }
  void logout() async { try { await db.auth.signOut(); } catch(e) { if(mounted) setState(() => error = '$e'); } }
  @override Widget build(BuildContext context) {
    if (!loading && error == null && profile?['status'] == 'approved') {
      return Portal(key: ValueKey(profile!['id']), profile: profile!, logout: logout, workspace: widget.workspace);
    }
    return MaterialApp(debugShowCheckedModeBanner:false, theme: portalTheme(), home: Scaffold(body: Center(child: loading ? const CircularProgressIndicator() : error != null ? Column(mainAxisSize: MainAxisSize.min, children:[Text(error!), TextButton(onPressed:refresh,child:const Text('Retry')),TextButton(onPressed:logout,child:const Text('Sign out'))]) : db.auth.currentUser == null ? const Login() : Column(mainAxisSize:MainAxisSize.min,children:[const Icon(Icons.hourglass_top,size:48), Text('Account status: ${profile?['status'] ?? 'unknown'}'), const Text('Contact your administrator if you need assistance.'), FilledButton(onPressed:refresh,child:const Text('Check status')),TextButton(onPressed:logout,child:const Text('Sign out'))]))));
  }
}
ThemeData portalTheme() => ThemeData(useMaterial3:true,colorSchemeSeed:const Color(0xff234d9b), scaffoldBackgroundColor:const Color(0xfff4f6fa), inputDecorationTheme:const InputDecorationTheme(border:OutlineInputBorder()));
class Login extends StatefulWidget { const Login({super.key}); @override State<Login> createState()=>_LoginState(); }
class _LoginState extends State<Login> {
 final username=TextEditingController(), display=TextEditingController(), password=TextEditingController();
 bool register=false,busy=false; String? error;
 @override void dispose(){username.dispose();display.dispose();password.dispose();super.dispose();}
 Future<void> submit() async {
  final u=username.text.trim().toLowerCase();
  if(!RegExp(r'^[a-z0-9_]{3,32}$').hasMatch(u) || password.text.length<8 || (register && (display.text.trim().isEmpty || display.text.trim().length>80))){setState(()=>error='Enter a valid username, display name (for registration), and password of at least 8 characters.');return;}
  setState((){busy=true;error=null;});
  try { final email='$u@accounts.cuemap.invalid'; if(register){await db.auth.signUp(email:email,password:password.text,data:{'username':u,'display_name':display.text.trim()});}else{await db.auth.signInWithPassword(email:email,password:password.text);} }catch(e){if(mounted)setState(()=>error='$e');}finally{if(mounted)setState(()=>busy=false);}
 }
 @override Widget build(BuildContext context)=>SingleChildScrollView(padding:const EdgeInsets.all(24),child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:440),child:Card(child:Padding(padding:const EdgeInsets.all(28),child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[const Icon(Icons.library_music,size:48,color:Color(0xff234d9b)),const Text('CueMap',textAlign:TextAlign.center,style:TextStyle(fontSize:36,fontWeight:FontWeight.bold)),const Text('Your worship team workspace',textAlign:TextAlign.center),const SizedBox(height:28),Text(register?'Create account':'Welcome back',style:Theme.of(context).textTheme.headlineSmall),const SizedBox(height:16),TextField(controller:username,decoration:const InputDecoration(labelText:'Username')),if(register)...[const SizedBox(height:12),TextField(controller:display,decoration:const InputDecoration(labelText:'Display name'))],const SizedBox(height:12),TextField(controller:password,obscureText:true,decoration:const InputDecoration(labelText:'Password'),onSubmitted:(_){if(!busy)submit();}),if(error!=null) Padding(padding:const EdgeInsets.all(8),child:Text(error!,style:const TextStyle(color:Colors.red))),const SizedBox(height:20),FilledButton(onPressed:busy?null:submit,child:Text(busy?'Please wait…':register?'Request account':'Sign in')),TextButton(onPressed:busy?null:()=>setState((){register=!register;error=null;}),child:Text(register?'Already have an account? Sign in':'Create an account'))])))));
}
class Portal extends StatefulWidget {
 final Map<String,dynamic> profile; final VoidCallback logout; final Widget Function(String,VoidCallback) workspace;
 const Portal({super.key,required this.profile,required this.logout,required this.workspace});
 @override State<Portal> createState()=>_PortalState();
}
class _PortalState extends State<Portal>{
 bool local=false; int page=0;
 @override Widget build(BuildContext context){if(local)return widget.workspace(widget.profile['id'] as String,()=>setState(()=>local=false));final owner=widget.profile['is_owner']==true;return MaterialApp(debugShowCheckedModeBanner:false,theme:portalTheme(),home:Scaffold(appBar:AppBar(title:const Text('CueMap'),actions:[if(owner)const Icon(Icons.workspace_premium,color:Colors.amber),Text('${widget.profile['display_name']}${owner?' (Owner)':''}'),IconButton(onPressed:widget.logout,icon:const Icon(Icons.logout),tooltip:'Sign out')]),body:page==0?Teams(openLocal:()=>setState(()=>local=true)):page==1?AccountSettings(profile:widget.profile):const OwnerStudio(),bottomNavigationBar:NavigationBar(selectedIndex:page,onDestinationSelected:(i)=>setState(()=>page=i),destinations:[const NavigationDestination(icon:Icon(Icons.groups),label:'Teams'),const NavigationDestination(icon:Icon(Icons.settings),label:'Account'),if(owner)const NavigationDestination(icon:Icon(Icons.admin_panel_settings),label:'Owner Studio')])));}
}
class Teams extends StatefulWidget {final VoidCallback openLocal;const Teams({super.key,required this.openLocal});@override State<Teams> createState()=>_TeamsState();}
class _TeamsState extends State<Teams>{
 late Future<List<Map<String,dynamic>>> data;
 Future<List<Map<String,dynamic>>> load() async=>await db.from('teams').select().order('name');
 @override void initState(){super.initState();data=load();}
 Future<void> create() async {final c=TextEditingController();final name=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Create worship team'),content:TextField(controller:c,decoration:const InputDecoration(labelText:'Team name')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,c.text.trim()),child:const Text('Create'))]));c.dispose();if(name==null||name.isEmpty)return;try{await db.rpc('create_team',params:{'team_name':name});if(mounted)setState(()=>data=load());}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));}}
 @override Widget build(BuildContext context)=>ListView(padding:const EdgeInsets.all(24),children:[Text('Worship teams',style:Theme.of(context).textTheme.headlineMedium),const Text('Manage your teams and prepare for worship.'),const SizedBox(height:16),FilledButton.icon(onPressed:create,icon:const Icon(Icons.add),label:const Text('Create team')),OutlinedButton.icon(onPressed:widget.openLocal,icon:const Icon(Icons.music_note),label:const Text('Open personal roadmap workspace')),const SizedBox(height:16),FutureBuilder<List<Map<String,dynamic>>>(future:data,builder:(context,s){if(s.hasError)return Text('${s.error}');if(!s.hasData)return const Center(child:CircularProgressIndicator());return Column(children:[for(final t in s.data!)Card(child:ListTile(leading:const Icon(Icons.groups),title:Text('${t['name']}'),subtitle:const Text('Open team workspace'),trailing:const Icon(Icons.chevron_right),onTap:()=>Navigator.of(context).push(MaterialPageRoute(builder:(_)=>TeamWorkspace(team:t)))))]);})]);
}
class AccountSettings extends StatefulWidget{final Map<String,dynamic> profile;const AccountSettings({super.key,required this.profile});@override State<AccountSettings> createState()=>_AccountSettingsState();}
class _AccountSettingsState extends State<AccountSettings>{late final TextEditingController name;final pass=TextEditingController();bool busy=false;@override void initState(){super.initState();name=TextEditingController(text:widget.profile['display_name'] as String);}@override void dispose(){name.dispose();pass.dispose();super.dispose();}Future<void> save(bool password)async{setState(()=>busy=true);try{if(password){if(pass.text.length<8)throw Exception('Use at least 8 characters');await db.auth.updateUser(UserAttributes(password:pass.text));pass.clear();}else{await db.from('profiles').update({'display_name':name.text.trim()}).eq('id',widget.profile['id']);widget.profile['display_name']=name.text.trim();}if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Saved')));}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));}finally{if(mounted)setState(()=>busy=false);}}@override Widget build(BuildContext context)=>ListView(padding:const EdgeInsets.all(24),children:[Text('Account settings',style:Theme.of(context).textTheme.headlineMedium),Text('Username: ${widget.profile['username']} (permanent)'),const SizedBox(height:20),TextField(controller:name,decoration:const InputDecoration(labelText:'Display name')),FilledButton(onPressed:busy?null:()=>save(false),child:const Text('Save display name')),const SizedBox(height:24),TextField(controller:pass,obscureText:true,decoration:const InputDecoration(labelText:'New password')),FilledButton(onPressed:busy?null:()=>save(true),child:const Text('Change password'))]);}
class OwnerStudio extends StatefulWidget{const OwnerStudio({super.key});@override State<OwnerStudio> createState()=>_OwnerStudioState();}
class _OwnerStudioState extends State<OwnerStudio>{late Future<Map<String,dynamic>> data;bool busy=false;Future<Map<String,dynamic>> load()async=>{'settings':await db.from('platform_settings').select().single(),'users':await db.from('profiles').select().order('username')};@override void initState(){super.initState();data=load();}Future<void> action(String rpc,Map<String,dynamic> params)async{setState(()=>busy=true);try{await db.rpc(rpc,params:params);if(mounted)setState(()=>data=load());}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));}finally{if(mounted)setState(()=>busy=false);}}@override Widget build(BuildContext context)=>FutureBuilder<Map<String,dynamic>>(future:data,builder:(context,s){if(s.hasError)return Center(child:Text('${s.error}'));if(!s.hasData)return const Center(child:CircularProgressIndicator());final d=s.data!;return ListView(padding:const EdgeInsets.all(24),children:[Text('Owner Studio',style:Theme.of(context).textTheme.headlineMedium),SwitchListTile(title:const Text('Automatically approve new accounts'),value:d['settings']['auto_approve']==true,onChanged:busy?null:(v)=>action('set_auto_approval',{'enabled':v})),const Divider(),const Text('Account requests and users'),for(final u in d['users'])Card(child:ListTile(title:Text('${u['display_name']}${u['is_owner']==true?' (Owner)':''}'),subtitle:Text('@${u['username']} • ${u['status']}'),trailing:u['is_owner']==true?const Icon(Icons.workspace_premium):PopupMenuButton<String>(enabled:!busy,onSelected:(v)=>action('review_account',{'target':u['id'],'decision':v}),itemBuilder:(_)=>[for(final v in ['approved','declined','suspended','pending'])PopupMenuItem(value:v,child:Text(v))])))]);});}
