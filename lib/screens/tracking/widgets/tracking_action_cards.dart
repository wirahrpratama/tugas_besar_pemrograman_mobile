import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/report_models.dart';
import '../../../services/report_repository.dart';
import '../../../services/report_service.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_icon_size.dart';
import '../../../theme/app_spacing.dart';
import '../../../utils/error_messages.dart';
import '../report_chat_screen.dart';

/// Kartu akses cepat menuju percakapan chat Admin/Pelapor.
class ReportConversationCard extends StatelessWidget {
  const ReportConversationCard({
    super.key,
    required this.report,
    required this.user,
  });

  final Report report;
  final AppUser user;

  void _openChat(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ReportChatScreen(report: report, user: user),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isAdmin = user.role == UserRole.admin;
    return Card(
      child: Padding(
        padding: AppSpacing.paddingAllLg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isAdmin ? 'Komunikasi dengan Pelapor' : 'Butuh informasi lanjut?',
              style: theme.textTheme.titleMedium?.copyWith(
                color: AppColors.ink,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              isAdmin
                  ? 'Buka percakapan tiket untuk menyampaikan tindak lanjut atau meminta detail tambahan ke pelapor.'
                  : 'Kirim pesan atau foto tambahan langsung kepada Admin terkait perkembangan tiket ini.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                onPressed: () => _openChat(context),
                icon: const Icon(Icons.chat_outlined),
                label: Text(isAdmin ? 'Chat Pelapor' : 'Chat Admin'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Kartu konfirmasi penyelesaian oleh pelapor asli setelah teknisi menandai resolved.
class ResolutionConfirmationCard extends StatefulWidget {
  const ResolutionConfirmationCard({
    super.key,
    required this.report,
    required this.user,
  });

  final Report report;
  final AppUser user;

  @override
  State<ResolutionConfirmationCard> createState() =>
      _ResolutionConfirmationCardState();
}

class _ResolutionConfirmationCardState
    extends State<ResolutionConfirmationCard> {
  static const _requestTimeout = Duration(seconds: 30);

  bool _submitting = false;
  bool _dialogOpen = false;

  Future<String?> _askRejectionReason() async {
    _dialogOpen = true;
    try {
      return await showDialog<String>(
        context: context,
        builder: (context) => const _RejectionReasonDialog(),
      );
    } finally {
      _dialogOpen = false;
    }
  }

  Future<void> _submitResolution({required bool accepted}) async {
    if (_submitting || _dialogOpen) return;
    final messenger = ScaffoldMessenger.of(context);
    final note = accepted ? null : await _askRejectionReason();
    if (!accepted && (note == null || note.trim().isEmpty)) return;
    if (!mounted) return;

    final service = context.read<ReportService>();
    setState(() => _submitting = true);
    try {
      await service
          .confirmResolution(
            widget.report.id,
            widget.user.uid,
            diterima: accepted,
            catatan: note,
          )
          .timeout(_requestTimeout);
      if (messenger.mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              accepted
                  ? 'Perbaikan berhasil dikonfirmasi.'
                  : 'Laporan dikembalikan untuk perbaikan lanjutan.',
            ),
          ),
        );
      }
    } catch (error) {
      if (messenger.mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Konfirmasi gagal disimpan: ${friendlyErrorMessage(error)}',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: AppSpacing.paddingAllLg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Apakah perbaikan sudah sesuai?',
              style: theme.textTheme.titleMedium?.copyWith(
                color: AppColors.ink,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Periksa bukti foto teknisi sebelum mengonfirmasi. Jika belum selesai, tuliskan alasannya agar teknisi dapat menindaklanjuti.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            FilledButton.icon(
              onPressed: _submitting
                  ? null
                  : () => _submitResolution(accepted: true),
              icon: _submitting
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.surface,
                      ),
                    )
                  : const Icon(Icons.check_circle_outline_rounded),
              label: const Text('Ya, perbaikan selesai'),
            ),
            const SizedBox(height: AppSpacing.xs),
            OutlinedButton.icon(
              onPressed: _submitting
                  ? null
                  : () => _submitResolution(accepted: false),
              icon: const Icon(Icons.report_gmailerrorred_outlined),
              label: const Text('Belum selesai'),
            ),
          ],
        ),
      ),
    );
  }
}

class _RejectionReasonDialog extends StatefulWidget {
  const _RejectionReasonDialog();

  @override
  State<_RejectionReasonDialog> createState() => _RejectionReasonDialogState();
}

class _RejectionReasonDialogState extends State<_RejectionReasonDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Jelaskan perbaikan yang belum selesai'),
      content: SingleChildScrollView(
        child: TextField(
          controller: _controller,
          autofocus: true,
          minLines: 2,
          maxLines: 4,
          maxLength: 500,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'Alasan',
            hintText: 'Contoh: fasilitas masih belum dapat digunakan.',
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _controller.text.trim().isEmpty
              ? null
              : () => Navigator.of(context).pop(_controller.text.trim()),
          child: const Text('Kirim alasan'),
        ),
      ],
    );
  }
}

/// Kartu pembatalan laporan sebelum diverifikasi (hanya pelapor asli tanpa pendukung).
class ReporterCancellationCard extends StatefulWidget {
  const ReporterCancellationCard({
    super.key,
    required this.report,
    required this.user,
  });

  final Report report;
  final AppUser user;

  @override
  State<ReporterCancellationCard> createState() =>
      _ReporterCancellationCardState();
}

class _ReporterCancellationCardState extends State<ReporterCancellationCard> {
  static const _requestTimeout = Duration(seconds: 30);

  bool _submitting = false;
  bool _dialogOpen = false;

  Future<void> _cancelReport() async {
    if (_submitting || _dialogOpen) return;
    final messenger = ScaffoldMessenger.of(context);
    var reasonText = '';
    _dialogOpen = true;
    bool? confirmed;
    try {
      confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Batalkan laporan?'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Tiket hanya dapat dibatalkan sebelum diverifikasi. '
                  'Pembatalan tidak dapat dibatalkan kembali.',
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  maxLength: 500,
                  maxLines: 3,
                  onChanged: (value) => reasonText = value,
                  decoration: const InputDecoration(
                    labelText: 'Alasan (opsional)',
                    hintText: 'Contoh: laporan terkirim pada lokasi yang salah',
                    alignLabelWithHint: true,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Kembali'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.danger,
                foregroundColor: AppColors.surface,
              ),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Batalkan tiket'),
            ),
          ],
        ),
      );
    } finally {
      _dialogOpen = false;
    }
    if (confirmed != true || !mounted) return;

    final service = context.read<ReportService>();
    setState(() => _submitting = true);
    try {
      await service
          .cancelUnverifiedReport(
            reportId: widget.report.id,
            reporterUid: widget.user.uid,
            reason: reasonText.trim(),
          )
          .timeout(_requestTimeout);
      if (messenger.mounted) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Laporan berhasil dibatalkan.')),
        );
      }
    } catch (error) {
      if (messenger.mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Laporan gagal dibatalkan: ${friendlyErrorMessage(error)}',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _openAdminChat() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            ReportChatScreen(report: widget.report, user: widget.user),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canCancel = ReportService.canReporterCancel(
      status: widget.report.status,
      reporterUid: widget.report.reporterUid,
      actorUid: widget.user.uid,
      supporterUids: widget.report.supporterUids,
      upvotesCount: widget.report.upvotesCount,
    );
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: AppSpacing.paddingAllLg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Perlu koreksi?',
              style: theme.textTheme.titleMedium?.copyWith(
                color: AppColors.ink,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              canCancel
                  ? 'Laporan yang belum diverifikasi dapat dibatalkan langsung.'
                  : 'Laporan sudah memiliki pendukung. Hubungi Admin untuk meminta koreksi atau pembatalan.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            if (canCancel)
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _submitting ? null : _cancelReport,
                  icon: _submitting
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.cancel_outlined),
                  label: Text(
                    _submitting ? 'Membatalkan…' : 'Batalkan laporan',
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.dangerOnContainer,
                    side: const BorderSide(color: AppColors.danger),
                  ),
                ),
              ),
            if (!canCancel)
              SizedBox(
                width: double.infinity,
                child: FilledButton.tonalIcon(
                  onPressed: _openAdminChat,
                  icon: const Icon(Icons.chat_outlined),
                  label: const Text('Hubungi Admin'),
                ),
              )
            else
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _openAdminChat,
                  icon: const Icon(Icons.chat_outlined),
                  label: const Text('Hubungi Admin untuk koreksi'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Kartu rating & komentar satu kali setelah pelapor mengonfirmasi penyelesaian.
class ReporterFeedbackCard extends StatefulWidget {
  const ReporterFeedbackCard({
    super.key,
    required this.report,
    required this.user,
    required this.repository,
  });

  final Report report;
  final AppUser user;
  final ReportRepository repository;

  @override
  State<ReporterFeedbackCard> createState() => _ReporterFeedbackCardState();
}

class _ReporterFeedbackCardState extends State<ReporterFeedbackCard> {
  static const _requestTimeout = Duration(seconds: 30);

  final _commentController = TextEditingController();
  late Stream<ReportFeedback?> _feedbackStream;
  int _rating = 0;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _feedbackStream = widget.repository.watchReportFeedback(
      widget.report.id,
      widget.user.uid,
    );
  }

  @override
  void didUpdateWidget(covariant ReporterFeedbackCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.repository, widget.repository) ||
        oldWidget.report.id != widget.report.id ||
        oldWidget.user.uid != widget.user.uid) {
      _feedbackStream = widget.repository.watchReportFeedback(
        widget.report.id,
        widget.user.uid,
      );
    }
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _submitFeedback() async {
    if (_submitting) return;
    final messenger = ScaffoldMessenger.of(context);
    if (_rating == 0) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Pilih rating 1 sampai 5 bintang.')),
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      await widget.repository
          .submitReportFeedback(
            reportId: widget.report.id,
            reporterUid: widget.user.uid,
            rating: _rating,
            comment: _commentController.text.trim(),
          )
          .timeout(_requestTimeout);
      if (messenger.mounted) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Penilaian berhasil dikirim. Terima kasih!'),
          ),
        );
      }
    } catch (error) {
      if (messenger.mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Umpan balik gagal dikirim: ${friendlyErrorMessage(error)}',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<ReportFeedback?>(
      stream: _feedbackStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Card(
            child: Padding(
              padding: AppSpacing.paddingAllLg,
              child: Text('Umpan balik gagal dimuat. Periksa koneksi Anda.'),
            ),
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Card(
            child: Padding(
              padding: AppSpacing.paddingAllLg,
              child: LinearProgressIndicator(),
            ),
          );
        }

        final feedback = snapshot.data;
        if (feedback != null) {
          return _SubmittedFeedbackCard(feedback: feedback);
        }
        return _FeedbackFormCard(
          rating: _rating,
          submitting: _submitting,
          commentController: _commentController,
          onRatingChanged: (value) => setState(() => _rating = value),
          onSubmit: _submitFeedback,
        );
      },
    );
  }
}

class _SubmittedFeedbackCard extends StatelessWidget {
  const _SubmittedFeedbackCard({required this.feedback});

  final ReportFeedback feedback;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: AppSpacing.paddingAllLg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Terima kasih atas penilaian Anda',
              style: theme.textTheme.titleMedium?.copyWith(
                color: AppColors.ink,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            _FeedbackStars(rating: feedback.rating),
            if (feedback.comment.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(feedback.comment, style: theme.textTheme.bodyMedium),
            ],
          ],
        ),
      ),
    );
  }
}

class _FeedbackFormCard extends StatelessWidget {
  const _FeedbackFormCard({
    required this.rating,
    required this.submitting,
    required this.commentController,
    required this.onRatingChanged,
    required this.onSubmit,
  });

  final int rating;
  final bool submitting;
  final TextEditingController commentController;
  final ValueChanged<int> onRatingChanged;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: AppSpacing.paddingAllLg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Bagaimana hasil perbaikannya?',
              style: theme.textTheme.titleMedium?.copyWith(
                color: AppColors.ink,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Beri rating untuk layanan fasilitas ini. Penilaian hanya dapat dikirim sekali.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: List<Widget>.generate(5, (index) {
                final value = index + 1;
                return IconButton(
                  tooltip: '$value bintang',
                  onPressed: submitting ? null : () => onRatingChanged(value),
                  icon: Icon(
                    value <= rating
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                    color: AppColors.warning,
                  ),
                );
              }),
            ),
            TextField(
              controller: commentController,
              maxLength: 500,
              maxLines: 3,
              enabled: !submitting,
              decoration: const InputDecoration(
                labelText: 'Komentar (opsional)',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: submitting ? null : onSubmit,
                child: submitting
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.surface,
                        ),
                      )
                    : const Text('Kirim penilaian'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FeedbackStars extends StatelessWidget {
  const _FeedbackStars({required this.rating});

  final int rating;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: List<Widget>.generate(
        5,
        (index) => Icon(
          index < rating ? Icons.star_rounded : Icons.star_outline_rounded,
          color: AppColors.warning,
          size: AppIconSize.md,
        ),
      ),
    );
  }
}
