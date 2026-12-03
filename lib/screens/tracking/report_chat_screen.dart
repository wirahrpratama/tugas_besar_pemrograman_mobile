import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../models/report_models.dart';
import '../../services/photo_store.dart';
import '../../services/report_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_top_bar.dart';
import '../../widgets/report_photo.dart';

class ReportChatScreen extends StatefulWidget {
  const ReportChatScreen({
    super.key,
    this.report,
    this.reportId,
    this.ticketNumber,
    this.pickPhoto,
    required this.user,
  }) : assert(report != null || reportId != null);

  final Report? report;
  final String? reportId;
  final String? ticketNumber;
  final Future<XFile?> Function()? pickPhoto;
  final AppUser user;

  @override
  State<ReportChatScreen> createState() => _ReportChatScreenState();
}

class _ReportChatScreenState extends State<ReportChatScreen> {
  final _messageController = TextEditingController();
  final _picker = ImagePicker();
  late final ReportRepository _repository;
  late final Stream<List<ReportChatMessage>> _messages;
  late final String _reportId;
  XFile? _pendingPhoto;
  bool _sending = false;
  String? _lastReadMessageId;

  @override
  void initState() {
    super.initState();
    _repository = context.read<ReportRepository>();
    _reportId = widget.report?.id ?? widget.reportId!;
    _messages = _repository.watchChatMessages(_reportId);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_markChatRead());
    });
  }

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    final photo = _pendingPhoto;
    if ((text.isEmpty && photo == null) || _sending) return;

    setState(() => _sending = true);
    try {
      String? photoRef;
      if (photo != null) {
        photoRef = await context.read<PhotoStore>().uploadPhoto(
          File(photo.path),
        );
      }
      await _repository.sendChatMessage(
        reportId: _reportId,
        sender: widget.user,
        text: text,
        photoRef: photoRef,
      );
      if (mounted) {
        _messageController.clear();
        setState(() => _pendingPhoto = null);
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Pesan gagal dikirim: $error')));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _markChatRead() async {
    try {
      await _repository.markChatRead(
        reportId: _reportId,
        readerUid: widget.user.uid,
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Status baca chat gagal diperbarui: $error')),
        );
      }
    }
  }

  Future<void> _pickPhoto() async {
    if (_sending) return;
    try {
      final photo = widget.pickPhoto == null
          ? await _picker.pickImage(
              source: ImageSource.gallery,
              requestFullMetadata: false,
            )
          : await widget.pickPhoto!();
      if (photo != null && mounted) {
        setState(() => _pendingPhoto = photo);
      }
    } on PlatformException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Galeri foto tidak dapat dibuka.')),
        );
      }
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Foto gagal dipilih. Coba lagi.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = widget.user.role == UserRole.admin;
    final report = widget.report;
    final ticketNumber =
        widget.ticketNumber ??
        (report == null || report.ticketNumber.isEmpty
            ? _reportId
            : report.ticketNumber);

    return Scaffold(
      backgroundColor: AppColors.surfaceVariant,
      appBar: AppTopBar(
        title: isAdmin ? 'Chat Pelapor' : 'Chat Admin',
        profileUid: widget.user.uid,
        userName: widget.user.nama,
        photoUrl: widget.user.photoUrl,
      ),
      body: SafeArea(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.md,
                0,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: AppBackButton(),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.xs,
                AppSpacing.lg,
                AppSpacing.sm,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '#$ticketNumber',
                  style: Theme.of(
                    context,
                  ).textTheme.labelSmall?.copyWith(color: AppColors.muted),
                ),
              ),
            ),
            Expanded(
              child: StreamBuilder<List<ReportChatMessage>>(
                stream: _messages,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(
                      child: Padding(
                        padding: AppSpacing.paddingAllXl,
                        child: Text(
                          'Percakapan gagal dimuat. Periksa koneksi lalu coba lagi.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    );
                  }
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final messages = snapshot.data ?? const <ReportChatMessage>[];
                  if (messages.isNotEmpty &&
                      messages.last.senderUid != widget.user.uid &&
                      messages.last.id != _lastReadMessageId) {
                    _lastReadMessageId = messages.last.id;
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) unawaited(_markChatRead());
                    });
                  }
                  if (messages.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: AppSpacing.paddingAllXl,
                        child: Text(
                          'Belum ada pesan. Sampaikan informasi tambahan tentang laporan ini.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: AppColors.muted),
                        ),
                      ),
                    );
                  }

                  return ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    itemCount: messages.length,
                    itemBuilder: (context, index) {
                      final message = messages[messages.length - 1 - index];
                      return _ChatMessageBubble(
                        message: message,
                        isMine: message.senderUid == widget.user.uid,
                      );
                    },
                  );
                },
              ),
            ),
            SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.md,
                  AppSpacing.sm,
                ),
                decoration: const BoxDecoration(
                  color: AppColors.surface,
                  border: Border(top: BorderSide(color: AppColors.border)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_pendingPhoto case final photo?)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(AppRadius.sm),
                              child: Image.file(
                                File(photo.path),
                                width: 56,
                                height: 56,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Container(
                                  width: 56,
                                  height: 56,
                                  color: AppColors.surfaceVariant,
                                  alignment: Alignment.center,
                                  child: const Icon(
                                    Icons.image_outlined,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            const Expanded(child: Text('Foto siap dikirim')),
                            IconButton(
                              tooltip: 'Hapus lampiran',
                              onPressed: _sending
                                  ? null
                                  : () => setState(() => _pendingPhoto = null),
                              icon: const Icon(Icons.close_rounded),
                            ),
                          ],
                        ),
                      ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        IconButton(
                          tooltip: 'Lampirkan foto',
                          onPressed: _sending ? null : _pickPhoto,
                          icon: const Icon(Icons.attach_file_rounded),
                        ),
                        Expanded(
                          child: TextField(
                            controller: _messageController,
                            minLines: 1,
                            maxLines: 4,
                            maxLength: 2000,
                            textCapitalization: TextCapitalization.sentences,
                            onSubmitted: (_) => _sendMessage(),
                            decoration: const InputDecoration(
                              hintText: 'Tulis pesan...',
                              counterText: '',
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        IconButton.filled(
                          tooltip: 'Kirim pesan',
                          onPressed: _sending ? null : _sendMessage,
                          icon: _sending
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.send_rounded),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChatMessageBubble extends StatelessWidget {
  const _ChatMessageBubble({required this.message, required this.isMine});

  final ReportChatMessage message;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final alignment = isMine ? Alignment.centerRight : Alignment.centerLeft;
    final background = isMine ? AppColors.primaryContainer : AppColors.surface;
    final senderLabel = isMine
        ? 'Anda'
        : message.senderRole == UserRole.admin
        ? 'Admin'
        : message.senderName;

    return Align(
      alignment: alignment,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.8,
        ),
        child: Container(
          margin: const EdgeInsets.only(bottom: AppSpacing.sm),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(AppRadius.xl),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                senderLabel,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.primaryDark,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (message.photoRef case final photoRef?) ...[
                const SizedBox(height: AppSpacing.xs),
                ReportPhoto(
                  ref: photoRef,
                  width: 240,
                  height: 180,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
              ],
              if (message.text.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  message.text,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
              if (message.createdAt != null) ...[
                const SizedBox(height: AppSpacing.xs),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    _formatTime(message.createdAt!),
                    style: Theme.of(
                      context,
                    ).textTheme.labelSmall?.copyWith(color: AppColors.muted),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _formatTime(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    return '$day/$month/${date.year} $hour:$minute';
  }
}
