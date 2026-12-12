import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../models/report_models.dart';
import '../../services/auth_service.dart';
import '../../services/photo_store.dart';
import '../../services/report_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import '../../utils/date_formatting.dart';
import '../../utils/error_messages.dart';
import '../../widgets/app_top_bar.dart';
import '../../widgets/report_photo.dart';
import 'photo_preview_dialog.dart';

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
  ReportRepository? _repository;
  AuthService? _authService;
  StreamSubscription<AppUser?>? _userSub;
  AppUser? _liveUser;
  Stream<List<ReportChatMessage>>? _messages;
  String? _reportId;
  XFile? _pendingPhoto;
  String? _uploadedPhotoRef;
  bool _sending = false;
  bool _pickingPhoto = false;
  String? _lastReadMessageId;

  String get _resolvedReportId => widget.report?.id ?? widget.reportId!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncConversation();
  }

  @override
  void didUpdateWidget(covariant ReportChatScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user.uid != widget.user.uid) {
      _liveUser = null;
      _subscribeLiveUser(force: true);
    }
    _syncConversation();
  }

  void _subscribeLiveUser({bool force = false}) {
    AuthService? auth;
    try {
      auth = context.read<AuthService?>();
    } catch (_) {
      auth = null;
    }
    if (!force && identical(auth, _authService)) return;
    _authService = auth;
    _userSub?.cancel();
    _userSub = null;
    if (auth == null) return;
    try {
      _userSub = auth.watchAppUser(widget.user.uid).listen((user) {
        if (!mounted || user == null) return;
        setState(() => _liveUser = user);
      }, onError: (_) {});
    } catch (_) {}
  }

  void _syncConversation() {
    _subscribeLiveUser();
    final repo = context.read<ReportRepository>();
    final id = _resolvedReportId;
    if (!identical(repo, _repository) || id != _reportId) {
      _repository = repo;
      _reportId = id;
      _messages = repo.watchChatMessages(id);
      _lastReadMessageId = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_markChatRead());
      });
    }
  }

  @override
  void dispose() {
    _userSub?.cancel();
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    final photo = _pendingPhoto;
    final repo = _repository;
    final reportId = _reportId;
    if ((text.isEmpty && photo == null) ||
        _sending ||
        repo == null ||
        reportId == null) {
      return;
    }

    setState(() => _sending = true);
    try {
      String? photoRef = _uploadedPhotoRef;
      if (photo != null && (photoRef == null || photoRef.isEmpty)) {
        photoRef = await context
            .read<PhotoStore>()
            .uploadPhoto(File(photo.path), scope: 'chat', reportId: reportId)
            .timeout(const Duration(seconds: 30));
        _uploadedPhotoRef = photoRef;
      }
      await repo
          .sendChatMessage(
            reportId: reportId,
            sender: _liveUser ?? widget.user,
            text: text,
            photoRef: photoRef,
          )
          .timeout(const Duration(seconds: 30));
      if (mounted) {
        _messageController.clear();
        setState(() {
          _pendingPhoto = null;
          _uploadedPhotoRef = null;
        });
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Pesan gagal dikirim: ${friendlyErrorMessage(error)}',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _markChatRead() async {
    final repo = _repository;
    final reportId = _reportId;
    if (repo == null || reportId == null) return;
    try {
      await repo.markChatRead(reportId: reportId, readerUid: widget.user.uid);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Status baca chat gagal diperbarui: ${friendlyErrorMessage(error)}',
            ),
          ),
        );
      }
    }
  }

  Future<void> _pickPhoto() async {
    if (_sending || _pickingPhoto) return;
    setState(() => _pickingPhoto = true);
    try {
      final photo = widget.pickPhoto == null
          ? await _picker.pickImage(
              source: ImageSource.gallery,
              requestFullMetadata: false,
            )
          : await widget.pickPhoto!();
      if (photo != null && mounted) {
        setState(() {
          _pendingPhoto = photo;
          _uploadedPhotoRef = null;
        });
      }
    } on PlatformException catch (e) {
      if (e.code == 'already_active' || e.code == 'multiple_request') {
        return;
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Galeri foto tidak dapat dibuka.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Foto gagal dipilih. Coba lagi.')),
        );
      }
    } finally {
      if (mounted) setState(() => _pickingPhoto = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = widget.user.role == UserRole.admin;
    final report = widget.report;
    final reportId = _reportId ?? _resolvedReportId;
    final ticketNumber =
        widget.ticketNumber ??
        (report == null || report.ticketNumber.isEmpty
            ? reportId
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
            const AppBackHeader(),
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
                    return const Center(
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

                  final messages =
                      List<ReportChatMessage>.of(
                        snapshot.data ?? const <ReportChatMessage>[],
                      )..sort((a, b) {
                        final ta = a.createdAt;
                        final tb = b.createdAt;
                        if (ta == null && tb == null) return 0;
                        if (ta == null) return 1;
                        if (tb == null) return -1;
                        return ta.compareTo(tb);
                      });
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
                              child: kIsWeb
                                  ? Image.network(
                                      photo.path,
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
                                    )
                                  : Image(
                                      image: ResizeImage(
                                        FileImage(File(photo.path)),
                                        width: 168,
                                      ),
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
                                  : () => setState(() {
                                      _pendingPhoto = null;
                                      _uploadedPhotoRef = null;
                                    }),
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
                          onPressed: (_sending || _pickingPhoto)
                              ? null
                              : _pickPhoto,
                          icon: const Icon(Icons.attach_file_rounded),
                        ),
                        Expanded(
                          child: TextField(
                            controller: _messageController,
                            enabled: !_sending,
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
                                    color: AppColors.surface,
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

  void _showPhotoPreview(BuildContext context, String photoRef) {
    showTrackingPhotoPreview(context, title: 'Lampiran foto', ref: photoRef);
  }

  @override
  Widget build(BuildContext context) {
    final alignment = isMine ? Alignment.centerRight : Alignment.centerLeft;
    final background = isMine ? AppColors.primaryContainer : AppColors.surface;
    final senderLabel = isMine
        ? 'Anda'
        : message.senderRole == UserRole.admin
        ? 'Admin'
        : message.senderName.trim().isEmpty
        ? 'Pelapor'
        : message.senderName.trim();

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
              if (message.photoRef case final photoRef?
                  when photoRef.trim().isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xs),
                InkWell(
                  onTap: () => _showPhotoPreview(context, photoRef.trim()),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  child: ReportPhoto(
                    ref: photoRef.trim(),
                    width: 240,
                    height: 180,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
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
                    formatDateTimeShort(message.createdAt),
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
}
