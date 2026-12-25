import 'package:flutter/material.dart';
import 'package:ui_kit/ui_kit.dart';

import '../data/message_file_store.dart';
import '../data/progress_controller.dart';
import '../data/progress_models.dart';
import '../l10n/app_language.dart';

/// Local transmission library: save, reuse, export and import `.txt` files.
class MessageLibraryScreen extends StatefulWidget {
  /// Creates the library screen.
  const MessageLibraryScreen({
    super.key,
    required this.controller,
    this.initialText = '',
    this.onUse,
    this.onUseMessage,
    this.fileStore,
  });

  /// Local learner profile that owns the library.
  final ProgressController controller;

  /// Current composer text offered for saving.
  final String initialText;

  /// Called when the learner uses a saved item for free reception practice.
  ///
  /// Only the text is passed, because practice does not use the test setup.
  final ValueChanged<String>? onUse;

  /// Called when the learner uses a saved item as a timed self-test.
  ///
  /// The full item is passed so the caller can restore the saved setup when it
  /// exists and still accept plain transmissions.
  final ValueChanged<SavedMessage>? onUseMessage;

  /// Injectable file store for tests.
  final MessageFileStore? fileStore;

  @override
  State<MessageLibraryScreen> createState() => _MessageLibraryScreenState();
}

class _MessageLibraryScreenState extends State<MessageLibraryScreen> {
  late final MessageFileStore _files = widget.fileStore ?? MessageFileStore();
  late final TextEditingController _name = TextEditingController(
    text: _defaultName(),
  );
  bool _busy = false;

  String _defaultName() {
    final now = DateTime.now();
    final stamp =
        '${now.year}${now.month.toString().padLeft(2, '0')}'
        '${now.day.toString().padLeft(2, '0')}-'
        '${now.hour.toString().padLeft(2, '0')}'
        '${now.minute.toString().padLeft(2, '0')}';
    return '${context.tr('Bản điện', 'Transmission')} $stamp';
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final text = widget.initialText.trim();
    if (text.isEmpty) {
      _toast(
        context.tr(
          'Chưa có bản điện để lưu. Hãy soạn hoặc tạo bài ngẫu nhiên trước.',
          'There is no transmission to save. Compose or generate one first.',
        ),
      );
      return;
    }
    final stamp = DateTime.now();
    await widget.controller.saveMessage(
      SavedMessage(
        id: 'msg-${stamp.microsecondsSinceEpoch}',
        name: _name.text.trim().isEmpty ? _defaultName() : _name.text.trim(),
        text: text,
        createdAt: stamp,
      ),
    );
    if (!mounted) return;
    _name.text = _defaultName();
    _toast(context.tr('Đã lưu vào thư viện.', 'Saved to the library.'));
  }

  Future<void> _editMessage(SavedMessage? message) async {
    final result = await showDialog<({String name, String text})>(
      context: context,
      builder: (dialogContext) =>
          _MessageEditorDialog(message: message, defaultName: _defaultName()),
    );
    if (result == null) return;
    final name = result.name.isEmpty ? _defaultName() : result.name;
    if (message == null) {
      final stamp = DateTime.now();
      await widget.controller.saveMessage(
        SavedMessage(
          id: 'msg-${stamp.microsecondsSinceEpoch}',
          name: name,
          text: result.text,
          createdAt: stamp,
        ),
      );
    } else {
      await widget.controller.saveMessage(
        message.copyWith(name: name, text: result.text),
      );
    }
    if (!mounted) return;
    _toast(
      message == null
          ? context.tr('Đã thêm bản điện.', 'Added transmission.')
          : context.tr('Đã cập nhật bản điện.', 'Updated transmission.'),
    );
  }

  Future<void> _export(SavedMessage message) async {
    await _run(() async {
      final path = await _files.exportMessage(message);
      if (!mounted) return;
      _toast(context.tr('Đã xuất: $path', 'Exported: $path'));
    });
  }

  Future<void> _exportAll() async {
    final messages = widget.controller.data.messages;
    if (messages.isEmpty) {
      _toast(context.tr('Thư viện đang trống.', 'The library is empty.'));
      return;
    }
    await _run(() async {
      final paths = await _files.exportAll(messages);
      if (!mounted) return;
      final folder = paths.isEmpty ? '' : paths.first;
      _toast(
        context.tr(
          'Đã xuất ${paths.length} file vào $folder',
          'Exported ${paths.length} files to $folder',
        ),
      );
    });
  }

  Future<void> _importFromFolder() async {
    await _run(() async {
      final imported = await _files.importDirectory();
      if (!mounted) return;
      if (imported.isEmpty) {
        _toast(
          context.tr(
            'Không tìm thấy file .txt trong thư mục bản điện.',
            'No .txt files were found in the transmissions folder.',
          ),
        );
        return;
      }
      var added = 0;
      final existing = {
        for (final message in widget.controller.data.messages) message.text,
      };
      for (final message in imported) {
        if (existing.contains(message.text)) continue;
        await widget.controller.saveMessage(message);
        existing.add(message.text);
        added++;
      }
      if (!mounted) return;
      _toast(
        context.tr(
          'Đã nhập thêm $added bản điện.',
          'Imported $added transmissions.',
        ),
      );
    });
  }

  Future<void> _importPaste() async {
    final controller = TextEditingController();
    final content = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('Dán nội dung .txt', 'Paste .txt content')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.tr(
                'Dán toàn bộ nội dung file .txt. Dòng bắt đầu bằng # được '
                    'coi là chú thích, dòng "name:" là tên bản điện.',
                'Paste the whole .txt file. Lines starting with # are treated '
                    'as comments and "name:" sets the label.',
              ),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('messageImportPaste'),
              controller: controller,
              minLines: 5,
              maxLines: 10,
              style: const TextStyle(
                fontFamily: AppTheme.monoFamily,
                fontSize: 14,
              ),
              decoration: InputDecoration(
                hintText: context.tr('Nội dung file .txt…', '.txt content…'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.tr('Hủy', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: Text(context.tr('Nhập', 'Import')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (content == null || content.trim().isEmpty) return;
    final message = _files.parse(content);
    if (message.text.isEmpty) {
      if (mounted) {
        _toast(
          context.tr('Không có nội dung hợp lệ.', 'No valid content found.'),
        );
      }
      return;
    }
    await widget.controller.saveMessage(message);
    if (!mounted) return;
    _toast(context.tr('Đã nhập 1 bản điện.', 'Imported 1 transmission.'));
  }

  Future<void> _delete(SavedMessage message) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('Xóa bản điện?', 'Delete transmission?')),
        content: Text(
          context.tr(
            '“${message.name}” sẽ bị xóa khỏi thư viện trên thiết bị.',
            '“${message.name}” will be removed from the local library.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('Hủy', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('Xóa', 'Delete')),
          ),
        ],
      ),
    );
    if (confirmed == true) await widget.controller.deleteMessage(message.id);
  }

  Future<void> _rename(SavedMessage message) async {
    final editor = TextEditingController(text: message.name);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('Đổi tên bản điện', 'Rename transmission')),
        content: TextField(
          controller: editor,
          autofocus: true,
          decoration: InputDecoration(labelText: context.tr('Tên', 'Name')),
          onSubmitted: (value) => Navigator.pop(context, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.tr('Hủy', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, editor.text),
            child: Text(context.tr('Lưu', 'Save')),
          ),
        ],
      ),
    );
    editor.dispose();
    if (name == null || name.trim().isEmpty) return;
    await widget.controller.renameMessage(message.id, name.trim());
  }

  void _useForPractice(SavedMessage message) {
    final onUse = widget.onUse;
    if (onUse == null) return;
    // Pop the library first: callbacks such as opening a self-test would
    // otherwise be popped by this navigation call.
    Navigator.of(context).pop();
    onUse(message.text);
  }

  void _useForTest(SavedMessage message) {
    final onUseMessage = widget.onUseMessage;
    if (onUseMessage == null) return;
    // See [_useForPractice]: the host may push a new screen from the callback.
    Navigator.of(context).pop();
    onUseMessage(message);
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } on Object catch (error) {
      if (mounted) {
        _toast(
          context.tr(
            'Không truy cập được file: $error',
            'Could not access files: $error',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Thư viện bản điện', 'Transmission library')),
        actions: [
          IconButton(
            key: const Key('messageLibraryImport'),
            tooltip: context.tr('Nhập .txt', 'Import .txt'),
            onPressed: _busy ? null : _openImportMenu,
            icon: const Icon(Icons.file_open_outlined),
          ),
          IconButton(
            key: const Key('messageLibraryExportAll'),
            tooltip: context.tr('Xuất tất cả', 'Export all'),
            onPressed: _busy ? null : _exportAll,
            icon: const Icon(Icons.ios_share),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: AmbientBackdrop(
        intensity: 0.5,
        child: SafeArea(
          child: ListenableBuilder(
            listenable: widget.controller,
            builder: (context, _) {
              final messages = widget.controller.data.messages;
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 900),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _SaveCard(
                          name: _name,
                          text: widget.initialText,
                          busy: _busy,
                          onSave: _save,
                          onAdd: () => _editMessage(null),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Icon(
                              Icons.inventory_2_outlined,
                              color: theme.colorScheme.primary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                context.tr('Đã lưu', 'Saved'),
                                style: theme.textTheme.titleLarge,
                              ),
                            ),
                            Text(
                              '${messages.length}',
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (messages.isEmpty)
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                children: [
                                  Icon(
                                    Icons.library_music_outlined,
                                    size: 42,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    context.tr(
                                      'Chưa có bản điện nào. Tạo bài ngẫu '
                                          'nhiên ở màn luyện rồi lưu lại.',
                                      'Nothing saved yet. Generate a random '
                                          'transmission and save it here.',
                                    ),
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        else
                          for (final message in messages) ...[
                            _MessageTile(
                              message: message,
                              onPractice: widget.onUse == null
                                  ? null
                                  : () => _useForPractice(message),
                              onTest: widget.onUseMessage == null
                                  ? null
                                  : () => _useForTest(message),
                              onExport: () => _export(message),
                              onEdit: () => _editMessage(message),
                              onRename: () => _rename(message),
                              onDelete: () => _delete(message),
                            ),
                            const SizedBox(height: 10),
                          ],
                        const SizedBox(height: 8),
                        Text(
                          context.tr(
                            'File .txt được lưu trong '
                                'Documents/sangmorse/messages và có thể mở '
                                'bằng bất kỳ trình soạn thảo nào.',
                            '.txt files live in Documents/sangmorse/messages '
                                'and open in any text editor.',
                          ),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _openImportMenu() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.folder_open_outlined),
              title: Text(
                context.tr('Nhập từ thư mục bản điện', 'Import from folder'),
              ),
              subtitle: Text('Documents/sangmorse/messages'),
              onTap: () => Navigator.pop(context, 'folder'),
            ),
            ListTile(
              leading: const Icon(Icons.content_paste),
              title: Text(
                context.tr('Dán nội dung .txt', 'Paste .txt content'),
              ),
              onTap: () => Navigator.pop(context, 'paste'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'folder') {
      await _importFromFolder();
    } else {
      await _importPaste();
    }
  }
}

class _SaveCard extends StatelessWidget {
  const _SaveCard({
    required this.name,
    required this.text,
    required this.busy,
    required this.onSave,
    required this.onAdd,
  });

  final TextEditingController name;
  final String text;
  final bool busy;
  final VoidCallback onSave;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasText = text.trim().isNotEmpty;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.save_outlined, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  context.tr(
                    'Lưu bản điện hiện tại',
                    'Save current transmission',
                  ),
                  style: theme.textTheme.titleLarge,
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('messageLibraryName'),
              controller: name,
              decoration: InputDecoration(
                labelText: context.tr('Tên bản điện', 'Transmission name'),
                prefixIcon: const Icon(Icons.label_outline),
              ),
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(AppRadii.control),
                border: Border.all(color: theme.colorScheme.outlineVariant),
              ),
              child: SelectableText(
                hasText
                    ? text
                    : context.tr(
                        'Chưa có bản điện trong khung soạn.',
                        'The composer is empty.',
                      ),
                style: TextStyle(
                  fontFamily: AppTheme.monoFamily,
                  fontSize: 14,
                  letterSpacing: 0.8,
                  color: hasText
                      ? theme.colorScheme.onSurface
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: const Key('messageLibraryAdd'),
                  onPressed: busy ? null : onAdd,
                  icon: const Icon(Icons.note_add_outlined),
                  label: Text(context.tr('Thêm mới', 'Add new')),
                ),
                FilledButton.icon(
                  key: const Key('messageLibrarySave'),
                  onPressed: hasText && !busy ? onSave : null,
                  icon: const Icon(Icons.add),
                  label: Text(context.tr('Lưu', 'Save')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageTile extends StatelessWidget {
  const _MessageTile({
    required this.message,
    required this.onPractice,
    required this.onTest,
    required this.onExport,
    required this.onEdit,
    required this.onRename,
    required this.onDelete,
  });

  final SavedMessage message;
  final VoidCallback? onPractice;
  final VoidCallback? onTest;
  final VoidCallback onExport;
  final VoidCallback onEdit;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final local = message.createdAt.toLocal();
    final date =
        '${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}/'
        '${local.year}';
    final preset = message.selfTest;
    final canUse = onPractice != null || onTest != null;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              message.name,
                              style: theme.textTheme.titleMedium,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (preset != null) ...[
                            const SizedBox(width: 8),
                            Container(
                              key: ValueKey('messageSelfTest-${message.id}'),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.secondaryContainer,
                                borderRadius: BorderRadius.circular(
                                  AppRadii.chip,
                                ),
                              ),
                              child: Text(
                                context.tr('Tự kiểm tra', 'Self-test'),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSecondaryContainer,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        message.text,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AppTheme.monoFamily,
                          fontSize: 13,
                          letterSpacing: 0.8,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        preset == null
                            ? '$date · ${message.text.split(' ').length} '
                                  '${context.tr('nhóm', 'groups')}'
                            : '$date · ${preset.groups} '
                                  '${context.tr('nhóm', 'groups')} · '
                                  '${preset.timeLimitMinutes} '
                                  '${context.tr('phút', 'min')} · '
                                  '${preset.replays} '
                                  '${context.tr('lần nghe lại', 'replays')}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                PopupMenuButton<String>(
                  tooltip: context.tr('Tùy chọn', 'Options'),
                  onSelected: (value) {
                    switch (value) {
                      case 'export':
                        onExport();
                      case 'edit':
                        onEdit();
                      case 'rename':
                        onRename();
                      case 'delete':
                        onDelete();
                    }
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: 'export',
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.ios_share),
                        title: Text(context.tr('Xuất .txt', 'Export .txt')),
                      ),
                    ),
                    PopupMenuItem(
                      key: ValueKey('messageEdit-${message.id}'),
                      value: 'edit',
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.edit_note_outlined),
                        title: Text(context.tr('Sửa nội dung', 'Edit content')),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'rename',
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.edit_outlined),
                        title: Text(context.tr('Đổi tên', 'Rename')),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.delete_outline),
                        title: Text(context.tr('Xóa', 'Delete')),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            if (canUse) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (onPractice != null)
                    FilledButton.tonalIcon(
                      key: ValueKey('messagePractice-${message.id}'),
                      onPressed: onPractice,
                      icon: const Icon(Icons.headphones, size: 18),
                      label: Text(context.tr('Luyện nghe', 'Practice')),
                    ),
                  if (onTest != null)
                    FilledButton.tonalIcon(
                      key: ValueKey('messageTest-${message.id}'),
                      onPressed: onTest,
                      icon: const Icon(
                        Icons.assignment_turned_in_outlined,
                        size: 18,
                      ),
                      label: Text(context.tr('Tự kiểm tra', 'Self-test')),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MessageEditorDialog extends StatefulWidget {
  const _MessageEditorDialog({this.message, required this.defaultName});

  final SavedMessage? message;
  final String defaultName;

  @override
  State<_MessageEditorDialog> createState() => _MessageEditorDialogState();
}

class _MessageEditorDialogState extends State<_MessageEditorDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.message?.name ?? widget.defaultName,
  );
  late final TextEditingController _text = TextEditingController(
    text: widget.message?.text ?? '',
  );

  @override
  void dispose() {
    _name.dispose();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isNew = widget.message == null;
    final canSave = _text.text.trim().isNotEmpty;
    return AlertDialog(
      title: Text(
        isNew
            ? context.tr('Thêm bản điện', 'Add transmission')
            : context.tr('Sửa bản điện', 'Edit transmission'),
      ),
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('messageEditorName'),
              controller: _name,
              decoration: InputDecoration(
                labelText: context.tr('Tên bản điện', 'Transmission name'),
                prefixIcon: const Icon(Icons.label_outline),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('messageEditorText'),
              controller: _text,
              autofocus: isNew,
              minLines: 4,
              maxLines: 8,
              maxLength: 2000,
              textCapitalization: TextCapitalization.characters,
              style: TextStyle(
                fontFamily: AppTheme.monoFamily,
                fontSize: 14,
                letterSpacing: 1,
              ),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: context.tr('Nội dung', 'Content'),
                hintText: context.tr(
                  'Ví dụ: PARIS PARIS',
                  'Example: PARIS PARIS',
                ),
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.tr('Hủy', 'Cancel')),
        ),
        FilledButton(
          key: const Key('messageEditorSave'),
          onPressed: canSave
              ? () => Navigator.pop(context, (
                  name: _name.text.trim(),
                  text: _text.text.trim(),
                ))
              : null,
          child: Text(context.tr('Lưu', 'Save')),
        ),
      ],
    );
  }
}
