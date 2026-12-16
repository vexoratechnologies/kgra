import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../../core/routes/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_text_style.dart';
import '../../../../core/utils/app_snack_bar.dart';
import '../../../../core/utils/file_download_helper.dart';
import '../../../../core/widgets/compact_app_bar.dart';
import '../../../auth/data/models/user_model.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/models/payment_model.dart';
import '../providers/payment_provider.dart';
import 'payment_proof_upload_screen.dart';

class PaymentScreen extends StatefulWidget {
  final bool fromGate;

  const PaymentScreen({super.key, this.fromGate = false});

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isDownloadingQr = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _downloadQrImage(String qrUrl) async {
    if (qrUrl.trim().isEmpty) return;
    setState(() => _isDownloadingQr = true);
    try {
      final response = await http
          .get(Uri.parse(qrUrl))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        throw Exception('HTTP ${response.statusCode}');
      }
      final saved = await downloadFile(
        bytes: response.bodyBytes,
        fileName: 'KGRA_Payment_QR.jpg',
        mimeType: 'image/jpeg',
      );
      if (mounted && saved != null) {
        AppSnackBar.showSuccess(context, 'QR code ready to save/share.');
      }
    } catch (e) {
      if (mounted) {
        AppSnackBar.showError(context, 'Failed to download QR code: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _isDownloadingQr = false);
      }
    }
  }

  Future<void> _openProofUploadPage() async {
    final submitted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PaymentProofUploadScreen(fromGate: widget.fromGate),
      ),
    );
    if (submitted == true && mounted) {
      _tabController.animateTo(1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final paymentProvider = context.watch<PaymentProvider>();
    final authProvider = context.watch<AuthProvider>();
    final user = authProvider.currentUser;

    final isConfigLoaded = paymentProvider.isConfigLoaded;
    final isPaymentAllowed = paymentProvider.isPaymentAllowed;
    final currentYear = paymentProvider.config.currentPaymentYear;
    final hasPaid = user?.hasPaidForYear(currentYear) ?? false;
    final isPendingApproval = user?.isPaymentPendingForYear(currentYear) ?? false;
    final showStickyUploadBar = isConfigLoaded &&
        (isPaymentAllowed || widget.fromGate) &&
        !hasPaid &&
        !isPendingApproval &&
        _tabController.index == 0;

    return Scaffold(
      backgroundColor: AppColors.brandBackground,
      appBar: CompactAppBar(
        title: 'Membership & Fees',
        subtitle: 'Kerala Govt Radiographers Association',
        onBackTap: () {
          if (context.canPop()) {
            context.pop();
          } else {
            context.go(AppRoutes.home);
          }
        },
      ),
      bottomNavigationBar: showStickyUploadBar
          ? SafeArea(
              top: false,
              child: Container(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.2),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.12),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          LucideIcons.info,
                          size: 14,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Paid via QR? Upload screenshot to update & confirm payment',
                            textAlign: TextAlign.center,
                            style: AppTextStyle.bodySm(
                              color: AppColors.onSurface,
                            ).copyWith(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _openProofUploadPage,
                        icon: const Icon(
                          LucideIcons.upload,
                          color: Colors.white,
                          size: 18,
                        ),
                        label: const Text(
                          'Upload Payment Screenshot',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                            height: 1.2,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(AppRadius.md),
                          ),
                          elevation: 0,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : null,
      body: !isConfigLoaded
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            )
          : (!isPaymentAllowed && !widget.fromGate)
          ? _buildReviewSafeView()
          : hasPaid
          ? Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.lg,
                    AppSpacing.lg,
                    0,
                  ),
                  child: _StatusBanner(
                    color: const Color(0xFF10B981),
                    icon: LucideIcons.checkCircle2,
                    title: 'Membership Paid for $currentYear',
                    subtitle:
                        'Your annual membership payment has been approved. No further payment is needed for $currentYear.',
                  ),
                ),
                Expanded(
                  child: _buildPaymentHistory(paymentProvider, user?.uid ?? ''),
                ),
              ],
            )
          : Column(
              children: [
                Container(
                  color: Colors.white,
                  child: TabBar(
                    controller: _tabController,
                    labelColor: AppColors.primary,
                    unselectedLabelColor: AppColors.secondary,
                    indicatorColor: AppColors.primary,
                    indicatorWeight: 3,
                    labelStyle: AppTextStyle.labelMd().copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    tabs: const [
                      Tab(
                        text: 'Pay via QR',
                        icon: Icon(LucideIcons.qrCode, size: 18),
                      ),
                      Tab(
                        text: 'Payment History',
                        icon: Icon(LucideIcons.history, size: 18),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _buildQrPaymentStep(paymentProvider, user),
                      _buildPaymentHistory(paymentProvider, user?.uid ?? ''),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildReviewSafeView() {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.xl),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: AppColors.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                LucideIcons.shieldCheck,
                size: 32,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'KGRA Membership Desk',
              style: AppTextStyle.headlineMd().copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.onSurface,
              ),
            ),
            const Divider(height: 32),
            Text(
              'Membership verification, renewals, and official state association records are managed through your designated District Committee executives or the state headquarters.',
              textAlign: TextAlign.center,
              style: AppTextStyle.bodyMd(
                color: AppColors.onSurface,
              ).copyWith(height: 1.5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQrPaymentStep(PaymentProvider provider, UserModel? user) {
    final config = provider.config;
    final currentYear = config.currentPaymentYear;
    final hasPaid = user?.hasPaidForYear(currentYear) ?? false;
    final isPendingApproval = user?.isPaymentPendingForYear(currentYear) ?? false;
    final yearMap = user?.yearlyPayments[currentYear];
    final yearStatus = (yearMap is Map)
        ? yearMap['status']?.toString().toUpperCase()
        : null;
    final rejectionReason = (yearMap is Map)
        ? yearMap['rejectionReason']?.toString()
        : null;

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Member Profile Summary Card
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppColors.primary,
                  AppColors.primary.withValues(alpha: 0.85),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: Colors.white.withValues(alpha: 0.2),
                  child: const Icon(
                    LucideIcons.user,
                    color: Colors.white,
                    size: 26,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user?.name ?? 'Association Member',
                        style: AppTextStyle.bodyMd().copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Member ID: ${user?.membershipId ?? 'KGRA-MEM'}',
                        style: AppTextStyle.bodySm(color: Colors.white70),
                      ),
                      Text(
                        'Year: $currentYear • Fee: ₹${config.annualMembershipAmount.toStringAsFixed(0)}',
                        style: AppTextStyle.bodySm(color: Colors.white70),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // Yearly Status Banner
          if (hasPaid)
            _StatusBanner(
              color: const Color(0xFF10B981),
              icon: LucideIcons.checkCircle2,
              title: 'Paid for $currentYear (${yearStatus ?? "APPROVED"})',
              subtitle:
                  'Your annual membership payment has been approved by the admin.',
            )
          else if (isPendingApproval)
            const _StatusBanner(
              color: Color(0xFFD97706),
              icon: LucideIcons.clock,
              title: 'Payment Pending Admin Approval',
              subtitle:
                  'Your payment screenshot has been uploaded and is waiting for admin approval.',
            )
          else if (yearStatus == 'REJECTED')
            _StatusBanner(
              color: const Color(0xFFDC2626),
              icon: LucideIcons.xCircle,
              title: 'Previous Submission Rejected',
              subtitle: (rejectionReason != null && rejectionReason.isNotEmpty)
                  ? 'Reason: $rejectionReason. Please upload a valid payment screenshot.'
                  : 'Please upload a valid payment screenshot for $currentYear.',
            ),

          if (hasPaid || isPendingApproval || yearStatus == 'REJECTED')
            const SizedBox(height: AppSpacing.md),

          // QR Code Card from Firestore PAYMENT_QR
          StreamBuilder<PaymentQrConfigModel?>(
            stream: provider.watchActiveQrConfig(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                );
              }

              final qr = snapshot.data;
              if (qr == null || !qr.isActive || qr.qrImageUrl.isEmpty) {
                return Container(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    border: Border.all(color: AppColors.outlineVariant),
                  ),
                  child: Column(
                    children: [
                      const Icon(
                        LucideIcons.qrCode,
                        size: 48,
                        color: AppColors.secondary,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        'Payment QR Code Not Configured',
                        style: AppTextStyle.bodyMd().copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Please contact the state admin to configure the association QR code.',
                        textAlign: TextAlign.center,
                        style: AppTextStyle.bodySm(color: AppColors.secondary),
                      ),
                    ],
                  ),
                );
              }

              return Container(
                padding: const EdgeInsets.all(AppSpacing.lg),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  border: Border.all(color: AppColors.outlineVariant),
                ),
                child: Column(
                  children: [
                    Text(
                      'Scan & Pay ₹${config.annualMembershipAmount.toStringAsFixed(0)}',
                      style: AppTextStyle.headlineMd().copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.primary,
                      ),
                    ),
                    if (qr.accountName.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        qr.accountName,
                        textAlign: TextAlign.center,
                        style: AppTextStyle.bodySm(color: AppColors.secondary),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.md),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      child: Image.network(
                        qr.qrImageUrl,
                        height: 260,
                        width: 260,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => Container(
                          height: 180,
                          width: 180,
                          color: AppColors.brandBackground,
                          child: const Icon(LucideIcons.imageOff, size: 40),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      alignment: WrapAlignment.center,
                      children: [
                        if (qr.upiId.isNotEmpty)
                          InkWell(
                            onTap: () {
                              Clipboard.setData(ClipboardData(text: qr.upiId));
                              AppSnackBar.showSuccess(
                                context,
                                'UPI ID copied: ${qr.upiId}',
                              );
                            },
                            borderRadius: BorderRadius.circular(AppRadius.md),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.brandBackground,
                                borderRadius: BorderRadius.circular(
                                  AppRadius.md,
                                ),
                                border: Border.all(
                                  color: AppColors.outlineVariant,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    qr.upiId,
                                    style: AppTextStyle.bodySm().copyWith(
                                      fontWeight: FontWeight.bold,
                                      fontFamily: 'monospace',
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  const Icon(
                                    LucideIcons.copy,
                                    size: 16,
                                    color: AppColors.primary,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        OutlinedButton.icon(
                          onPressed: _isDownloadingQr
                              ? null
                              : () => _downloadQrImage(qr.qrImageUrl),
                          icon: _isDownloadingQr
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(LucideIcons.download, size: 16),
                          label: Text(
                            _isDownloadingQr ? 'Downloading...' : 'Download QR',
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.primary,
                            side: const BorderSide(color: AppColors.primary),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(AppRadius.md),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (qr.instructions.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        qr.instructions,
                        textAlign: TextAlign.center,
                        style: AppTextStyle.bodySm(
                          color: AppColors.secondary,
                        ).copyWith(height: 1.4),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  /// Payment History View from PAYMENTS collection
  Widget _buildPaymentHistory(PaymentProvider provider, String userId) {
    if (userId.isEmpty) {
      return Center(
        child: Text(
          'Please log in to view payment history.',
          style: AppTextStyle.bodyMd(),
        ),
      );
    }

    return StreamBuilder<List<PaymentTransactionModel>>(
      stream: provider.watchUserPayments(userId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final payments = snapshot.data ?? [];

        if (payments.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  LucideIcons.receipt,
                  size: 48,
                  color: AppColors.secondary.withValues(alpha: 0.5),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'No payment records yet',
                  style: AppTextStyle.bodyMd().copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Your submitted payments will appear here.',
                  style: AppTextStyle.bodySm(color: AppColors.secondary),
                ),
              ],
            ),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.all(AppSpacing.lg),
          itemCount: payments.length,
          separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.sm),
          itemBuilder: (context, index) {
            final payment = payments[index];
            final statusUpper = payment.status.toUpperCase();
            final isRejected = statusUpper == 'REJECTED';
            final isVerified = statusUpper == 'APPROVED' ||
                statusUpper == 'VERIFIED' ||
                statusUpper == 'SUCCESS';
            final statusColor = isRejected
                ? const Color(0xFFDC2626)
                : isVerified
                ? const Color(0xFF10B981)
                : const Color(0xFFD97706);

            final dateStr = payment.paidAt != null
                ? DateFormat('dd MMM yyyy, hh:mm a').format(payment.paidAt!)
                : 'Recent';

            return Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(color: AppColors.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          isRejected
                              ? LucideIcons.xCircle
                              : isVerified
                              ? LucideIcons.checkCircle2
                              : LucideIcons.clock,
                          color: statusColor,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              payment.purposeLabel ??
                                  'Annual Membership (${payment.paymentYear ?? payment.financialYear ?? ""})',
                              style: AppTextStyle.bodySm().copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Status: $statusUpper • $dateStr',
                              style: AppTextStyle.bodySm(color: statusColor)
                                  .copyWith(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                            if (payment.transactionRef != null &&
                                payment.transactionRef!.isNotEmpty)
                              Text(
                                'Ref: ${payment.transactionRef}',
                                style: AppTextStyle.bodySm(
                                  color: AppColors.secondary,
                                ).copyWith(fontSize: 11),
                              ),
                          ],
                        ),
                      ),
                      Text(
                        '₹${payment.amount.toStringAsFixed(0)}',
                        style: AppTextStyle.bodyMd().copyWith(
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                  if (isRejected &&
                      payment.rejectionReason != null &&
                      payment.rejectionReason!.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Rejection Reason: ${payment.rejectionReason}',
                      style: AppTextStyle.bodySm(
                        color: const Color(0xFFDC2626),
                      ).copyWith(fontSize: 12),
                    ),
                  ],
                  if (payment.screenshotUrl != null &&
                      payment.screenshotUrl!.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () => _showScreenshotPreview(
                          context,
                          payment.screenshotUrl!,
                        ),
                        icon: const Icon(LucideIcons.image, size: 16),
                        label: const Text('View Screenshot'),
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showScreenshotPreview(BuildContext context, String url) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppBar(
              title: const Text('Payment Screenshot'),
              automaticallyImplyLeading: false,
              actions: [
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ],
            ),
            InteractiveViewer(
              child: Image.network(url, fit: BoxFit.contain, height: 400),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  final Color color;
  final IconData icon;
  final String title;
  final String subtitle;

  const _StatusBanner({
    required this.color,
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTextStyle.bodySm(
                    color: color,
                  ).copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: AppTextStyle.bodySm(
                    color: AppColors.onSurface,
                  ).copyWith(fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
