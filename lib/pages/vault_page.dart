import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../providers.dart';
import '../theme.dart';
import '../widgets.dart';

const _maxBytes = 20 * 1024 * 1024;
const _imageExt = {'png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp'};

String _ext(String name) => name.contains('.') ? name.split('.').last.toLowerCase() : '';

String _mime(String ext) => switch (ext) {
      'pdf' => 'application/pdf',
      'png' => 'image/png',
      'jpg' || 'jpeg' => 'image/jpeg',
      'gif' => 'image/gif',
      'webp' => 'image/webp',
      'bmp' => 'image/bmp',
      'txt' => 'text/plain',
      'csv' => 'text/csv',
      'doc' => 'application/msword',
      'docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'xls' => 'application/vnd.ms-excel',
      'xlsx' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'ppt' => 'application/vnd.ms-powerpoint',
      'pptx' => 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      _ => 'application/octet-stream',
    };

IconData _icon(String ext) {
  if (_imageExt.contains(ext)) return Icons.image_outlined;
  return switch (ext) {
    'pdf' => Icons.picture_as_pdf_outlined,
    'doc' || 'docx' || 'txt' => Icons.description_outlined,
    'xls' || 'xlsx' || 'csv' => Icons.table_chart_outlined,
    'ppt' || 'pptx' => Icons.slideshow_outlined,
    _ => Icons.insert_drive_file_outlined,
  };
}

String _size(int? b) {
  if (b == null) return '';
  if (b < 1024) return '$b B';
  if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(0)} KB';
  return '${(b / 1024 / 1024).toStringAsFixed(1)} MB';
}

class VaultPage extends ConsumerStatefulWidget {
  const VaultPage({super.key});
  @override
  ConsumerState<VaultPage> createState() => _VaultState();
}

class _VaultState extends ConsumerState<VaultPage> {
  int _tab = 0; // 0 notes, 1 files
  String _q = '';
  bool _uploading = false;

  // ---------- Notes ----------
  Future<void> _noteSheet([Map<String, dynamic>? n]) {
    final title = TextEditingController(text: n?['title']);
    final body = TextEditingController(text: n?['body']);
    bool pinned = n?['pinned'] == true;
    String? err;
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(c).bottom + 20),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(n == null ? 'NEW NOTE' : 'EDIT NOTE', style: appFont(16, color: Pal.accent))),
                IconButton(
                  tooltip: pinned ? 'Unpin' : 'Pin to top',
                  icon: Icon(pinned ? Icons.push_pin : Icons.push_pin_outlined, color: pinned ? Pal.accent : Pal.text2),
                  onPressed: () => set(() => pinned = !pinned),
                ),
              ]),
              const SizedBox(height: 8),
              TextField(controller: title, autofocus: n == null, decoration: const InputDecoration(labelText: 'TITLE')),
              const SizedBox(height: 12),
              TextField(
                controller: body,
                minLines: 6,
                maxLines: 14,
                decoration: const InputDecoration(labelText: 'WRITE IT DOWN SO YOU DO NOT FORGET', alignLabelWithHint: true),
              ),
              if (err != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(err!, style: appFont(10, color: Pal.danger))),
              const SizedBox(height: 16),
              Row(children: [
                if (n != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: OutlinedButton(
                      onPressed: () async {
                        if (await confirm(c, 'Delete this note?') && c.mounted) {
                          await guard(c, () async {
                            await sb.from('notes').delete().eq('id', n['id']);
                            ref.invalidate(notesProvider);
                          });
                          if (c.mounted) Navigator.pop(c);
                        }
                      },
                      child: const Icon(Icons.delete_outline),
                    ),
                  ),
                Expanded(
                  child: FilledButton(
                    onPressed: () async {
                      if (title.text.trim().isEmpty && body.text.trim().isEmpty) return set(() => err = 'Write something first.');
                      final data = {'title': title.text.trim(), 'body': body.text.trim(), 'pinned': pinned};
                      try {
                        if (n == null) {
                          await sb.from('notes').insert(data);
                        } else {
                          await sb.from('notes').update(data).eq('id', n['id']);
                        }
                        ref.invalidate(notesProvider);
                        if (c.mounted) Navigator.pop(c);
                      } catch (e) {
                        set(() => err = 'Could not save: $e');
                      }
                    },
                    child: const Text('SAVE'),
                  ),
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _notes() {
    final async = ref.watch(notesProvider);
    return async.when(
      loading: () => const Skeleton(),
      error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(notesProvider)),
      data: (rows) {
        final list = rows.where((n) => '${n['title']} ${n['body']}'.toLowerCase().contains(_q)).toList();
        if (list.isEmpty) {
          return EmptyView(rows.isEmpty ? 'No notes yet' : 'No matches', 'Save things you might forget: ideas, formulas, passwords hints, phone numbers…',
              icon: Icons.sticky_note_2_outlined, action: rows.isEmpty ? 'New note' : null, onAction: () => _noteSheet());
        }
        return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 100), children: [
          for (final n in list)
            Panel(
              onTap: () => _noteSheet(n),
              glow: n['pinned'] == true,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  if (n['pinned'] == true) const Padding(padding: EdgeInsets.only(right: 8), child: Icon(Icons.push_pin, size: 16, color: Pal.accent)),
                  Expanded(
                    child: Text((n['title'] as String).isEmpty ? 'UNTITLED' : (n['title'] as String).toUpperCase(),
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: appFont(12, w: FontWeight.w800)),
                  ),
                ]),
                if ((n['body'] as String).isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(n['body'], maxLines: 4, overflow: TextOverflow.ellipsis, style: appFont(10, w: FontWeight.w400, color: Pal.text2).copyWith(height: 1.5)),
                ],
                const SizedBox(height: 8),
                Text(ymd(DateTime.parse(n['updated_at']).toLocal()), style: appFont(8, w: FontWeight.w400, color: Pal.text2)),
              ]),
            ),
        ]);
      },
    );
  }

  // ---------- Files ----------
  Future<void> _upload() async {
    final res = await FilePicker.platform.pickFiles(allowMultiple: true, withData: true);
    if (res == null || !mounted) return;
    setState(() => _uploading = true);
    final uid = sb.auth.currentUser!.id;
    final msgs = <String>[];
    var ok = 0;
    for (final f in res.files) {
      final bytes = f.bytes;
      if (bytes == null) {
        msgs.add('${f.name}: could not read file');
        continue;
      }
      if (bytes.length > _maxBytes) {
        msgs.add('${f.name}: larger than 20 MB');
        continue;
      }
      final safe = f.name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      final path = '$uid/${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(99999)}_$safe';
      try {
        await sb.storage.from('vault').uploadBinary(path, bytes, fileOptions: FileOptions(contentType: _mime(_ext(f.name))));
        try {
          await sb.from('files').insert({'name': f.name, 'path': path, 'mime': _mime(_ext(f.name)), 'size_bytes': bytes.length});
          ok++;
        } catch (e) {
          await sb.storage.from('vault').remove([path]); // keep storage and table in sync
          msgs.add('${f.name}: $e');
        }
      } catch (e) {
        msgs.add('${f.name}: $e');
      }
    }
    ref.invalidate(filesProvider);
    if (!mounted) return;
    setState(() => _uploading = false);
    final text = [if (ok > 0) 'Uploaded $ok file${ok == 1 ? '' : 's'}.', ...msgs].join('\n');
    if (text.isNotEmpty) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _open(Map<String, dynamic> f) async {
    await guard(context, () async {
      final url = await sb.storage.from('vault').createSignedUrl(f['path'], 3600);
      if (!mounted) return;
      if (_imageExt.contains(_ext(f['name']))) {
        await showDialog<void>(
          context: context,
          builder: (d) => Dialog(
            backgroundColor: Pal.bg,
            insetPadding: const EdgeInsets.all(12),
            child: Stack(children: [
              InteractiveViewer(
                child: Image.network(url,
                    loadingBuilder: (_, w, p) => p == null ? w : const SizedBox(height: 200, child: Center(child: CircularProgressIndicator())),
                    errorBuilder: (_, __, ___) => const Padding(padding: EdgeInsets.all(40), child: Text('Could not display this image.'))),
              ),
              Positioned(top: 4, right: 4, child: IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(d))),
            ]),
          ),
        );
      } else if (!await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication)) {
        throw 'Could not open the file.';
      }
    });
  }

  Future<void> _editFileNote(Map<String, dynamic> f) async {
    final ctl = TextEditingController(text: f['note']);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('NOTE FOR THIS FILE', style: appFont(14)),
        content: TextField(controller: ctl, autofocus: true, maxLines: 3),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await guard(context, () async {
      await sb.from('files').update({'note': ctl.text.trim().isEmpty ? null : ctl.text.trim()}).eq('id', f['id']);
      ref.invalidate(filesProvider);
    });
  }

  Future<void> _deleteFile(Map<String, dynamic> f) async {
    if (!await confirm(context, 'Delete "${f['name']}"?') || !mounted) return;
    await guard(context, () async {
      await sb.storage.from('vault').remove([f['path']]);
      await sb.from('files').delete().eq('id', f['id']);
      ref.invalidate(filesProvider);
    });
  }

  Widget _files() {
    final async = ref.watch(filesProvider);
    return async.when(
      loading: () => const Skeleton(),
      error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(filesProvider)),
      data: (rows) {
        final list = rows.where((f) => '${f['name']} ${f['note'] ?? ''}'.toLowerCase().contains(_q)).toList();
        if (list.isEmpty) {
          return EmptyView(rows.isEmpty ? 'No files yet' : 'No matches', 'Upload PDFs, images, notes and documents (up to 20 MB each).',
              icon: Icons.folder_open_outlined, action: rows.isEmpty ? 'Upload' : null, onAction: _upload);
        }
        return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 100), children: [
          for (final f in list)
            Card(
              child: ListTile(
                onTap: () => _open(f),
                leading: Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(color: Pal.accent.withValues(alpha: .12), borderRadius: BorderRadius.circular(10)),
                  child: Icon(_icon(_ext(f['name'])), color: Pal.accent),
                ),
                title: Text(f['name'], maxLines: 1, overflow: TextOverflow.ellipsis, style: appFont(11)),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    [_size(f['size_bytes'] as int?), ymd(DateTime.parse(f['created_at']).toLocal()), if (f['note'] != null) f['note']].where((e) => e.toString().isNotEmpty).join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: appFont(8, w: FontWeight.w400, color: Pal.text2),
                  ),
                ),
                trailing: PopupMenuButton<String>(
                  onSelected: (v) => v == 'note' ? _editFileNote(f) : _deleteFile(f),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'note', child: Text('ADD / EDIT NOTE')),
                    PopupMenuItem(value: 'delete', child: Text('DELETE')),
                  ],
                ),
              ),
            ),
        ]);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _uploading ? null : (_tab == 0 ? () => _noteSheet() : _upload),
        icon: _uploading
            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
            : Icon(_tab == 0 ? Icons.edit_note : Icons.upload_file),
        label: Text(_tab == 0 ? 'NEW NOTE' : (_uploading ? 'UPLOADING…' : 'UPLOAD')),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('NOTES & FILES', style: appFont(20, w: FontWeight.w800)),
            const SizedBox(height: 10),
            SegmentedButton<int>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 0, icon: Icon(Icons.sticky_note_2_outlined, size: 18), label: Text('NOTES')),
                ButtonSegment(value: 1, icon: Icon(Icons.folder_outlined, size: 18), label: Text('FILES')),
              ],
              selected: {_tab},
              onSelectionChanged: (v) => setState(() { _tab = v.first; _q = ''; }),
              style: ButtonStyle(
                backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Pal.accent : Pal.elev),
                foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Pal.onAccent : Pal.text),
                textStyle: WidgetStatePropertyAll(appFont(11, w: FontWeight.w700)),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: ValueKey(_tab),
              decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: _tab == 0 ? 'SEARCH NOTES' : 'SEARCH FILES', isDense: true),
              onChanged: (v) => setState(() => _q = v.toLowerCase()),
            ),
          ]),
        ),
        Expanded(child: _tab == 0 ? _notes() : _files()),
      ]),
    );
  }
}
