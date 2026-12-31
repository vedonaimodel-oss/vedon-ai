import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

// Public address and publishable key only. Never put a secret key in the app.
const appUrl = 'https://ncwonwnaanuwwdibjjkf.supabase.co';
const appKey = 'sb_publishable_aGFDIGrcL_210N3rXId2cA_1EEEAWeh';
const offline = 'Vedon could not be reached. Check your internet connection.';
SupabaseClient get db => Supabase.instance.client;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: appUrl, anonKey: appKey);
  runApp(const VedonApp());
}

ThemeData look(Brightness b) {
  final c = ColorScheme.fromSeed(seedColor: const Color(0xFFB81D2B), brightness: b);
  return ThemeData(colorScheme: c, appBarTheme: AppBarTheme(backgroundColor: b == Brightness.light ? const Color(0xFFB81D2B) : const Color(0xFF7D1420), foregroundColor: Colors.white));
}

void say(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

String why(Object e, String fallback) => e is AuthException ? (e.message.toLowerCase().contains('invalid login') ? 'That email and password do not match.' : e.message) : e is PostgrestException ? fallback : offline;

Future<bool> sure(BuildContext context, String text, String yes) async =>
    await showDialog<bool>(context: context, builder: (c) => AlertDialog(content: Text(text), actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(yes))])) ?? false;

Future<http.StreamedResponse> callServer(http.Client client, Map<String, dynamic> body) async {
  var s = db.auth.currentSession;
  if (s != null && s.isExpired) s = (await db.auth.refreshSession()).session;
  if (s == null) throw const AuthException('Please sign in again.');
  final r = http.Request('POST', Uri.parse('$appUrl/functions/v1/chat'))
    ..headers.addAll({'Content-Type': 'application/json', 'apikey': appKey, 'Authorization': 'Bearer ${s.accessToken}'})
    ..body = jsonEncode(body);
  return client.send(r).timeout(const Duration(seconds: 60));
}

class VedonApp extends StatelessWidget {
  const VedonApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Vedon AI',
        debugShowCheckedModeBanner: false,
        theme: look(Brightness.light),
        darkTheme: look(Brightness.dark),
        home: StreamBuilder<AuthState>(
          stream: db.auth.onAuthStateChange,
          builder: (context, _) {
            final user = db.auth.currentSession?.user;
            return user == null ? const LoginPage() : HomePage(key: ValueKey(user.id));
          },
        ),
      );
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final form = GlobalKey<FormState>(), name = TextEditingController(), email = TextEditingController(), pass = TextEditingController();
  bool joining = false, agreed = false, busy = false, hide = true;

  @override
  void dispose() {
    name.dispose();
    email.dispose();
    pass.dispose();
    super.dispose();
  }

  Future<void> go() async {
    if (busy || !form.currentState!.validate()) return;
    if (joining && !agreed) return say(context, 'Please tick the box to continue.');
    setState(() => busy = true);
    try {
      if (joining) {
        final r = await db.auth.signUp(email: email.text.trim(), password: pass.text, data: {'name': name.text.trim()});
        if (r.session == null && mounted) say(context, 'Check your email to confirm the account, then sign in.');
      } else {
        await db.auth.signInWithPassword(email: email.text.trim(), password: pass.text);
      }
    } catch (e) {
      if (mounted) say(context, why(e, 'Please try again.'));
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Vedon AI')),
        body: SafeArea(
          child: Form(
            key: form,
            child: AutofillGroup(
              child: ListView(padding: const EdgeInsets.all(20), children: [
                Text(joining ? 'Create account' : 'Sign in', style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 16),
                if (joining) ...[TextFormField(controller: name, maxLength: 60, autofillHints: const [AutofillHints.name], decoration: const InputDecoration(labelText: 'Your name', border: OutlineInputBorder())), const SizedBox(height: 8)],
                TextFormField(controller: email, keyboardType: TextInputType.emailAddress, autofillHints: const [AutofillHints.email], decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder()), validator: (v) => (v ?? '').trim().contains('@') ? null : 'Enter your email.'),
                const SizedBox(height: 14),
                TextFormField(controller: pass, obscureText: hide, autofillHints: [joining ? AutofillHints.newPassword : AutofillHints.password], onFieldSubmitted: (_) => go(), decoration: InputDecoration(labelText: 'Password', border: const OutlineInputBorder(), suffixIcon: IconButton(tooltip: hide ? 'Show password' : 'Hide password', icon: Icon(hide ? Icons.visibility : Icons.visibility_off), onPressed: () => setState(() => hide = !hide))), validator: (v) => (v ?? '').length >= 8 ? null : 'Use at least 8 characters.'),
                if (joining) CheckboxListTile(contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading, value: agreed, onChanged: (v) => setState(() => agreed = v ?? false), title: const Text('I am 18 or older. I understand that my messages are sent to an AI provider to get answers, and that answers can be wrong.')),
                const SizedBox(height: 16),
                FilledButton(onPressed: busy ? null : go, child: Padding(padding: const EdgeInsets.all(8), child: Text(busy ? 'Please wait…' : joining ? 'Create account' : 'Sign in'))),
                TextButton(onPressed: busy ? null : () => setState(() => joining = !joining), child: Text(joining ? 'I already have an account' : 'Create an account')),
              ]),
            ),
          ),
        ),
      );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  Map<String, dynamic>? profile;
  String? error;
  final code = TextEditingController();

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  Future<void> load() async {
    setState(() => error = null);
    try {
      final p = await db.from('profiles').select('name,approved,share_learning').eq('id', db.auth.currentUser!.id).maybeSingle();
      if (mounted) setState(() => p == null ? error = 'This account is not set up. Please sign out and create it again.' : profile = p);
    } catch (e) {
      if (mounted) setState(() => error = why(e, 'Vedon could not load your account.'));
    }
  }

  Future<void> useCode() async {
    try {
      final r = await db.rpc('use_invite', params: {'p_code': code.text.trim()});
      if (r == 'ok') return load();
      if (mounted) say(context, r == 'wait' ? 'Too many wrong codes. Try again in an hour.' : 'That code is not valid or has been used up.');
    } catch (e) {
      if (mounted) say(context, why(e, 'Please try again.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = profile;
    if (p != null && p['approved'] == true) return ChatPage(profile: p, needInvite: load);
    return Scaffold(
      appBar: AppBar(title: const Text('Vedon AI')),
      body: SafeArea(
        child: p == null && error == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(padding: const EdgeInsets.all(20), children: [
                if (error != null) ...[Text(error!), const SizedBox(height: 16), FilledButton(onPressed: load, child: const Text('Try again'))] else ...[
                  Text('Enter your invite code', style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 8),
                  const Text('Vedon AI is in a private test. Ask the person who told you about it for a code.'),
                  const SizedBox(height: 16),
                  TextField(controller: code, autocorrect: false, decoration: const InputDecoration(labelText: 'Invite code', border: OutlineInputBorder()), onSubmitted: (_) => useCode()),
                  const SizedBox(height: 16),
                  FilledButton(onPressed: useCode, child: const Text('Continue')),
                ],
                TextButton(onPressed: () => db.auth.signOut(scope: SignOutScope.local), child: const Text('Sign out')),
              ]),
      ),
    );
  }
}

class Msg {
  Msg(this.mine, this.text, {this.id, this.rating = 0});
  final bool mine;
  String text;
  String? id, note;
  int rating;
  bool reported = false;
}

class ChatPage extends StatefulWidget {
  const ChatPage({super.key, required this.profile, required this.needInvite});
  final Map<String, dynamic> profile;
  final Future<void> Function() needInvite;
  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final input = TextEditingController(), scroll = ScrollController();
  List<Msg> list = [];
  String? chat;
  String title = 'Vedon AI';
  bool busy = false;

  @override
  void dispose() {
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  void down() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (scroll.hasClients) scroll.jumpTo(scroll.position.maxScrollExtent);
      });

  void fresh() => setState(() {
        chat = null;
        list = [];
        title = 'Vedon AI';
      });

  Future<void> open(String id, String name) async {
    try {
      final rows = await db.from('messages').select('id,role,content,rating').eq('chat_id', id).order('created_at', ascending: true).limit(500);
      if (!mounted || busy) return;
      setState(() {
        chat = id;
        title = name;
        list = [for (final m in rows) Msg(m['role'] == 'user', m['content'] as String, id: m['id'] as String, rating: m['rating'] as int)];
      });
      down();
    } catch (e) {
      if (mounted) say(context, why(e, "That chat couldn't be opened."));
    }
  }

  Future<void> send() async {
    final text = input.text.trim();
    if (text.isEmpty || busy) return;
    final q = Msg(true, text), a = Msg(false, '');
    setState(() {
      busy = true;
      list.addAll([q, a]);
      input.clear();
    });
    down();
    final client = http.Client();
    String? problem;
    var blocked = false, ended = false;
    try {
      final r = await callServer(client, {'text': text, 'chat_id': chat});
      if (r.statusCode != 200) {
        problem = 'Vedon could not be reached. Please try again.';
        try {
          final j = jsonDecode(await r.stream.bytesToString());
          problem = j['error'] as String? ?? problem;
          blocked = j['code'] == 'not_approved';
        } catch (_) {}
      } else {
        await for (final line in r.stream.transform(utf8.decoder).transform(const LineSplitter()).timeout(const Duration(seconds: 90))) {
          if (line.isEmpty) continue;
          final x = jsonDecode(line) as Map<String, dynamic>;
          if (!mounted) return;
          final near = !scroll.hasClients || scroll.position.maxScrollExtent - scroll.offset < 140;
          setState(() {
            if (x['chat_id'] != null) {
              if (chat == null) title = text.length > 60 ? text.substring(0, 60) : text;
              chat = x['chat_id'] as String;
            }
            if (x['text'] != null) a.text += x['text'] as String;
            if (x['message_id'] != null) {
              a.id = x['message_id'] as String;
              ended = true;
            }
            if (x['error'] != null) {
              a.note = x['error'] as String;
              ended = true;
            }
          });
          if (near) down();
        }
        if (!ended) a.note = 'The connection was lost. Open this chat again to see the full answer.';
      }
    } catch (e) {
      a.text.isEmpty ? problem = why(e, 'Please try again.') : a.note = 'The connection was lost. Open this chat again to see the full answer.';
    } finally {
      client.close();
    }
    if (!mounted) return;
    setState(() {
      busy = false;
      if (problem != null) {
        list.remove(q);
        list.remove(a);
        input.text = text;
      }
    });
    if (problem != null) say(context, problem);
    if (blocked) widget.needInvite();
  }

  Future<void> rate(Msg m, int v) async {
    final n = m.rating == v ? 0 : v;
    try {
      await db.rpc('rate_message', params: {'p_message': m.id, 'p_rating': n});
      if (mounted) setState(() => m.rating = n);
    } catch (e) {
      if (mounted) say(context, why(e, "That didn't save. Please try again."));
    }
  }

  Future<void> report(Msg m) async {
    var reason = '';
    final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: const Text('Report this answer'), content: Column(mainAxisSize: MainAxisSize.min, children: [const Text('What is wrong with it? The answer is sent to the Vedon AI team.'), TextField(maxLength: 500, maxLines: 3, minLines: 1, onChanged: (v) => reason = v)]), actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Send report'))]));
    if (ok != true) return;
    try {
      await db.rpc('report_message', params: {'p_message': m.id, 'p_reason': reason});
      if (mounted) setState(() => m.reported = true);
    } catch (e) {
      if (mounted) say(context, why(e, "The report didn't send. Please try again."));
    }
  }

  Widget bubble(Msg m) {
    final c = Theme.of(context).colorScheme;
    if (m.mine) return Align(alignment: Alignment.centerRight, child: Container(margin: const EdgeInsets.only(left: 40, bottom: 16), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), decoration: BoxDecoration(color: c.secondaryContainer, borderRadius: BorderRadius.circular(14)), child: SelectableText(m.text, style: TextStyle(color: c.onSecondaryContainer, fontSize: 16))));
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (m.text.isEmpty && m.note == null) Text('Thinking…', style: TextStyle(color: c.onSurfaceVariant)) else Answer(m.text),
        if (m.note != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(m.note!, style: TextStyle(color: c.error))),
        if (m.id != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(spacing: 8, children: [
              ChoiceChip(label: const Text('This worked'), selected: m.rating == 1, onSelected: (_) => rate(m, 1)),
              ChoiceChip(label: const Text("Didn't work"), selected: m.rating == -1, onSelected: (_) => rate(m, -1)),
              ActionChip(label: Text(m.reported ? 'Reported' : 'Report'), onPressed: m.reported ? null : () => report(m)),
            ]),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final name = (widget.profile['name'] as String?) ?? '';
    return Scaffold(
      appBar: AppBar(title: Text(title, overflow: TextOverflow.ellipsis), actions: [
        IconButton(tooltip: 'New chat', icon: const Icon(Icons.add_comment_outlined), onPressed: busy ? null : fresh),
        IconButton(
            tooltip: 'Your chats',
            icon: const Icon(Icons.history),
            onPressed: busy
                ? null
                : () async {
                    final r = await Navigator.push<Map<String, dynamic>>(context, MaterialPageRoute(builder: (_) => ChatsPage(gone: (id) => id == chat ? fresh() : null)));
                    if (r != null) open(r['id'] as String, r['title'] as String);
                  }),
        IconButton(tooltip: 'Settings', icon: const Icon(Icons.settings_outlined), onPressed: busy ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => SettingsPage(profile: widget.profile)))),
      ]),
      body: SafeArea(
        child: Column(children: [
          Expanded(child: list.isEmpty ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Hello${name.isEmpty ? '' : ' $name'}. What can I help with?', textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge))) : ListView(controller: scroll, padding: const EdgeInsets.all(16), children: list.map(bubble).toList())),
          Padding(
            padding: const EdgeInsets.all(10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(child: TextField(controller: input, minLines: 1, maxLines: 6, inputFormatters: [LengthLimitingTextInputFormatter(6000)], textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(hintText: 'Ask Vedon', border: OutlineInputBorder()))),
              const SizedBox(width: 8),
              IconButton.filled(tooltip: 'Send', iconSize: 28, onPressed: busy ? null : send, icon: const Icon(Icons.arrow_upward)),
            ]),
          ),
        ]),
      ),
    );
  }
}

class Answer extends StatelessWidget {
  const Answer(this.text, {super.key});
  final String text;

  List<InlineSpan> spans(String s) {
    final out = <InlineSpan>[];
    s.splitMapJoin(RegExp(r'\*\*[^*]+\*\*|`[^`]+`'), onMatch: (m) {
      final t = m[0]!;
      out.add(t.startsWith('**') ? TextSpan(text: t.substring(2, t.length - 2), style: const TextStyle(fontWeight: FontWeight.bold)) : TextSpan(text: t.substring(1, t.length - 1), style: const TextStyle(fontFamily: 'monospace')));
      return '';
    }, onNonMatch: (t) {
      out.add(TextSpan(text: t));
      return '';
    });
    return out;
  }

  Widget prose(String s) {
    final lines = s.trim().split('\n'), out = <InlineSpan>[];
    for (var i = 0; i < lines.length; i++) {
      if (i > 0) out.add(const TextSpan(text: '\n'));
      final h = RegExp(r'^#{1,4}\s+(.*)').firstMatch(lines[i]);
      if (h != null) {
        out.add(TextSpan(text: h[1], style: const TextStyle(fontWeight: FontWeight.bold)));
      } else {
        out.addAll(spans(lines[i].replaceFirstMapped(RegExp(r'^(\s*)[-*]\s+'), (m) => '${m[1]}• ')));
      }
    }
    return Padding(padding: const EdgeInsets.only(bottom: 8), child: SelectableText.rich(TextSpan(children: out), style: const TextStyle(fontSize: 16, height: 1.5)));
  }

  @override
  Widget build(BuildContext context) {
    final parts = <Widget>[], c = Theme.of(context).colorScheme;
    text.splitMapJoin(RegExp(r'```[^\n]*\n([\s\S]*?)(?:```|$)'), onMatch: (m) {
      final code = m[1]!.trimRight();
      parts.add(Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(color: c.surfaceContainerHighest, borderRadius: BorderRadius.circular(10)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SingleChildScrollView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.all(12), child: SelectableText(code, style: const TextStyle(fontFamily: 'monospace', fontSize: 14))),
          TextButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: code));
                if (context.mounted) say(context, 'Copied');
              },
              icon: const Icon(Icons.copy, size: 18),
              label: const Text('Copy code')),
        ]),
      ));
      return '';
    }, onNonMatch: (t) {
      if (t.trim().isNotEmpty) parts.add(prose(t));
      return '';
    });
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: parts);
  }
}

class ChatsPage extends StatefulWidget {
  const ChatsPage({super.key, required this.gone});
  final void Function(String id) gone;
  @override
  State<ChatsPage> createState() => _ChatsPageState();
}

class _ChatsPageState extends State<ChatsPage> {
  List<Map<String, dynamic>>? rows;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final r = await db.from('chats').select('id,title').order('updated_at', ascending: false).limit(100);
      if (mounted) {
        setState(() {
          rows = r;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = why(e, "Your chats couldn't be loaded."));
    }
  }

  Future<void> remove(Map<String, dynamic> c) async {
    if (!await sure(context, 'Delete this chat? This cannot be undone.', 'Delete chat')) return;
    try {
      await db.from('chats').delete().eq('id', c['id'] as String);
      widget.gone(c['id'] as String);
      load();
    } catch (e) {
      if (mounted) say(context, why(e, "That chat couldn't be deleted."));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Your chats')),
        body: error != null
            ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Text(error!), TextButton(onPressed: load, child: const Text('Try again'))]))
            : rows == null
                ? const Center(child: CircularProgressIndicator())
                : rows!.isEmpty
                    ? const Center(child: Text('No chats yet.'))
                    : ListView(children: [for (final c in rows!) ListTile(title: Text(c['title'] as String, maxLines: 2, overflow: TextOverflow.ellipsis), onTap: () => Navigator.pop(context, c), trailing: IconButton(tooltip: 'Delete chat', icon: const Icon(Icons.delete_outline), onPressed: () => remove(c)))]),
      );
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.profile});
  final Map<String, dynamic> profile;
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final memory = TextEditingController();
  List<Map<String, dynamic>> memories = [];
  int used = 0;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    memory.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final day = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30)).toIso8601String().substring(0, 10);
      final m = await db.from('memories').select('id,content').order('created_at', ascending: false);
      final u = await db.from('usage').select('n').eq('day', day).maybeSingle();
      if (!mounted) return;
      setState(() {
        memories = m;
        used = (u?['n'] as int?) ?? 0;
      });
    } catch (e) {
      if (mounted) say(context, why(e, "Your settings couldn't be loaded."));
    }
  }

  Future<void> act(Future<dynamic> Function() f, String fallback) async {
    try {
      await f();
      await load();
    } catch (e) {
      if (mounted) say(context, why(e, fallback));
    }
  }

  Future<void> add() async {
    final t = memory.text.trim();
    if (t.isEmpty) return;
    await act(() async {
      await db.from('memories').insert({'content': t});
      memory.clear();
    }, "That couldn't be saved. You may have reached the limit.");
  }

  Future<void> share(bool v) async {
    try {
      await db.from('profiles').update({'share_learning': v}).eq('id', db.auth.currentUser!.id);
      if (mounted) setState(() => widget.profile['share_learning'] = v);
    } catch (e) {
      if (mounted) say(context, why(e, "That didn't save. Please try again."));
    }
  }

  Future<void> leave() async {
    Navigator.of(context).popUntil((r) => r.isFirst);
    await db.auth.signOut(scope: SignOutScope.local);
  }

  Future<void> deleteAccount() async {
    if (!await sure(context, 'Delete your account, chats and memories? This cannot be undone.', 'Delete my account')) return;
    setState(() => busy = true);
    final client = http.Client();
    var ok = false;
    try {
      ok = (await callServer(client, {'action': 'delete_account'})).statusCode == 200;
    } catch (_) {
    } finally {
      client.close();
    }
    if (!mounted) return;
    setState(() => busy = false);
    ok ? leave() : say(context, 'The account could not be deleted. Please try again.');
  }

  @override
  Widget build(BuildContext context) {
    final head = Theme.of(context).textTheme.titleMedium;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Text('What Vedon remembers', style: head),
          const SizedBox(height: 10),
          TextField(controller: memory, maxLength: 300, onSubmitted: (_) => add(), decoration: InputDecoration(hintText: 'For example: I use Flutter and Supabase', border: const OutlineInputBorder(), suffixIcon: IconButton(tooltip: 'Add', icon: const Icon(Icons.add), onPressed: add))),
          for (final m in memories) ListTile(contentPadding: EdgeInsets.zero, title: Text(m['content'] as String), trailing: IconButton(tooltip: 'Remove', icon: const Icon(Icons.close), onPressed: () => act(() => db.from('memories').delete().eq('id', m['id'] as Object), "That couldn't be removed."))),
          Text('Messages used today: $used'),
          const Divider(height: 32),
          Text('Help Vedon improve', style: head),
          SwitchListTile(contentPadding: EdgeInsets.zero, value: widget.profile['share_learning'] == true, onChanged: share, title: const Text('When I press "This worked", save that question and answer so Vedon AI\'s team can review it. Turning this off deletes the ones already saved from me.')),
          const Divider(height: 32),
          Text('Account', style: head),
          const SizedBox(height: 6),
          Text('Signed in as ${db.auth.currentUser?.email ?? ''}'),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: busy ? null : leave, child: const Text('Sign out')),
          TextButton(onPressed: busy ? null : deleteAccount, style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error), child: const Text('Delete my account')),
        ]),
      ),
    );
  }
}
