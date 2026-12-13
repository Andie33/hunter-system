import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_gate.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/system_panel.dart';
import '../data/profile_repository.dart';
import '../domain/profile.dart';

class ProfileSetupScreen extends ConsumerStatefulWidget {
  const ProfileSetupScreen({super.key});

  @override
  ConsumerState<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends ConsumerState<ProfileSetupScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  final _username = TextEditingController();
  String? _age;
  String? _gender;
  Area? _area;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final p = ref.read(appGateProvider).profile;
    _name = TextEditingController(text: p?.displayName ?? '');
    _username.text = p?.username ?? '';
    _age = p?.ageRange;
    _gender = p?.gender;
  }

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _error = null);
    if (!_form.currentState!.validate()) return;
    if (_age == null || _gender == null || _area == null) {
      setState(() => _error = 'Please answer every question.');
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(profileRepositoryProvider).saveBasics(
            username: _username.text.trim(),
            displayName: _name.text.trim(),
            ageRange: _age!,
            gender: _gender!,
            area: _area!,
          );
      await ref.read(appGateProvider).refresh();
      if (mounted && ref.read(appGateProvider).status == GateStatus.ready) context.go('/');
    } on UsernameTakenException {
      setState(() => _error = 'That username is taken. Try another.');
    } catch (_) {
      setState(() => _error = 'Could not save. Check your connection.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final areas = ref.watch(areasProvider);
    final saved = ref.watch(appGateProvider).profile;
    return Scaffold(
      appBar: AppBar(title: const Text('PLAYER REGISTRATION')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  const SystemPanel(
                    child: Text('Register your identity, Hunter. Apna naam aur ilaqa batayein.',
                        textAlign: TextAlign.center),
                  ),
                  const SizedBox(height: 24),
                  TextFormField(
                    controller: _name,
                    decoration: const InputDecoration(labelText: 'Display name'),
                    maxLength: 40,
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _username,
                    decoration: const InputDecoration(labelText: 'Username', prefixText: '@'),
                    maxLength: 20,
                    validator: (v) => RegExp(r'^[a-zA-Z0-9_]{3,20}$').hasMatch(v?.trim() ?? '')
                        ? null
                        : '3–20 letters, numbers or _',
                  ),
                  const _Label('Age range'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final a in ageRanges)
                        ChoiceChip(label: Text(a), selected: _age == a, onSelected: (_) => setState(() => _age = a)),
                    ],
                  ),
                  if (_age == '13-17')
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text('Under 18: your area stays hidden from other players.',
                          style: TextStyle(color: HsColors.textDim, fontSize: 12)),
                    ),
                  const _Label('Gender'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final g in genders.entries)
                        ChoiceChip(
                          label: Text(g.value),
                          selected: _gender == g.key,
                          onSelected: (_) => setState(() => _gender = g.key),
                        ),
                    ],
                  ),
                  const _Label('Your area in Islamabad'),
                  areas.when(
                    loading: () => const LinearProgressIndicator(),
                    error: (_, _) => TextButton(
                      onPressed: () => ref.invalidate(areasProvider),
                      child: const Text('Could not load areas. Tap to retry.'),
                    ),
                    data: (list) {
                      _area ??= list.where((a) => a.id == saved?.areaId).firstOrNull;
                      return DropdownButtonFormField<Area>(
                        initialValue: _area,
                        items: [for (final a in list) DropdownMenuItem(value: a, child: Text(a.name))],
                        onChanged: (a) => setState(() => _area = a),
                        decoration: const InputDecoration(hintText: 'Choose area / sector'),
                      );
                    },
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    Text(_error!, style: const TextStyle(color: HsColors.danger)),
                  ],
                  const SizedBox(height: 28),
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('CONFIRM'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 10),
        child: Text(text.toUpperCase(),
            style: const TextStyle(color: HsColors.textDim, letterSpacing: 1.5, fontSize: 12)),
      );
}
