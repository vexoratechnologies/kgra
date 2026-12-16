import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../../core/routes/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_text_style.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/models/payment_config_model.dart';
import '../providers/payment_provider.dart';

/// Displays either a skippable Payment Warning page or a dead-end App Block page
/// based on real-time RTDB schedule dates and the member's yearly payment status.
class PaymentGateScreen extends StatelessWidget {
  final bool initialBlocked;

  const PaymentGateScreen({
    super.key,
    this.initialBlocked = false,
  });

  @override
  Widget build(BuildContext context) {
    final paymentProvider = context.watch<PaymentProvider>();
    final authProvider = context.watch<AuthProvider>();
    final user = authProvider.currentUser;
    final config = paymentProvider.config;

    final gateStatus = paymentProvider.evaluateGateStatusForUser(user);
    final bool isBlocked = gateStatus == PaymentGateStatus.blocked ||
        (gateStatus == PaymentGateStatus.none && initialBlocked && !(user?.hasPaidForYear(config.currentPaymentYear) ?? false));

    // If user has now paid (or gate was turned off remotely), allow proceeding to Home
    if (gateStatus == PaymentGateStatus.none && (user?.hasPaidForYear(config.currentPaymentYear) ?? false || !config.isPaymentGateEnabled)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) {
          context.go(AppRoutes.home);
        }
      });
    }

    final title = isBlocked ? config.paymentBlockTitle : config.paymentWarningTitle;
    final message = isBlocked ? config.paymentBlockMessage : config.paymentWarningMessage;
    final accentColor = isBlocked ? const Color(0xFFDC2626) : const Color(0xFFD97706);
    final isPendingApproval =
        user?.isPaymentPendingForYear(config.currentPaymentYear) ?? false;

    return PopScope(
      canPop: !isBlocked,
      child: Scaffold(
        backgroundColor: AppColors.brandBackground,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Container(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    border: Border.all(
                      color: accentColor.withValues(alpha: 0.25),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.06),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 72,
                          height: 72,
                          decoration: BoxDecoration(
                            color: accentColor.withValues(alpha: 0.1),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            isBlocked ? LucideIcons.lock : LucideIcons.alertTriangle,
                            size: 36,
                            color: accentColor,
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: AppTextStyle.headlineMd().copyWith(
                          fontWeight: FontWeight.bold,
                          color: AppColors.onSurface,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        message,
                        textAlign: TextAlign.center,
                        style: AppTextStyle.bodyMd(color: AppColors.secondary).copyWith(
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Container(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        decoration: BoxDecoration(
                          color: AppColors.brandBackground,
                          borderRadius: BorderRadius.circular(AppRadius.md),
                          border: Border.all(color: AppColors.outlineVariant),
                        ),
                        child: Column(
                          children: [
                            _InfoRow(
                              label: 'Membership Year',
                              value: config.currentPaymentYear,
                            ),
                            const SizedBox(height: 6),
                            _InfoRow(
                              label: 'Annual Fee',
                              value: '₹${config.annualMembershipAmount.toStringAsFixed(0)}',
                              valueColor: AppColors.primary,
                            ),
                            if (config.paymentDeadlineDate != null &&
                                config.paymentDeadlineDate!.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              _InfoRow(
                                label: isBlocked ? 'Deadline Passed' : 'Pay Before',
                                value: _formatDisplayDate(config.paymentDeadlineDate!),
                                valueColor: accentColor,
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      if (isPendingApproval) ...[
                        Container(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          decoration: BoxDecoration(
                            color: const Color(0xFFD97706).withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(AppRadius.md),
                            border: Border.all(
                              color: const Color(0xFFD97706).withValues(alpha: 0.35),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                LucideIcons.clock,
                                color: Color(0xFFD97706),
                                size: 22,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Your payment screenshot for ${config.currentPaymentYear} has been submitted and is pending admin approval.',
                                  style: AppTextStyle.bodySm(
                                    color: AppColors.onSurface,
                                  ).copyWith(fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () => authProvider.checkAuthStatus(),
                            icon: const Icon(LucideIcons.refreshCw, size: 18),
                            label: const Text(
                              'Refresh Approval Status',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.primary,
                              side: const BorderSide(color: AppColors.primary),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 14,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(AppRadius.md),
                              ),
                            ),
                          ),
                        ),
                      ] else
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: () {
                              context.push('${AppRoutes.payment}?fromGate=true');
                            },
                            icon: const Icon(LucideIcons.qrCode, color: Colors.white, size: 20),
                            label: const Text(
                              'Pay Now & Upload Screenshot',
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
                      if (!isBlocked) ...[
                        const SizedBox(height: AppSpacing.sm),
                        SizedBox(
                          height: 48,
                          child: TextButton(
                            onPressed: () => context.go(AppRoutes.home),
                            child: Text(
                              'Skip for Now',
                              style: AppTextStyle.bodyMd(color: AppColors.secondary).copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ] else ...[
                        const SizedBox(height: AppSpacing.md),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(LucideIcons.shieldAlert, size: 14, color: AppColors.secondary),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                'App access is restricted until annual payment proof is submitted.',
                                textAlign: TextAlign.center,
                                style: AppTextStyle.bodySm(color: AppColors.secondary).copyWith(
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
  String _formatDisplayDate(String rawDate) {
    final parsed = DateTime.tryParse(rawDate.trim());
    if (parsed == null) return rawDate;
    return DateFormat('dd-MM-yyyy').format(parsed);
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _InfoRow({
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: AppTextStyle.bodySm(color: AppColors.secondary),
        ),
        Text(
          value,
          style: AppTextStyle.bodySm(color: valueColor ?? AppColors.onSurface).copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }
}
