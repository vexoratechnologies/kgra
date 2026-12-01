import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../../core/routes/app_routes.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_text_style.dart';
import '../../../../core/utils/app_snack_bar.dart';
import '../../../../core/widgets/compact_app_bar.dart';
import '../../../../injection.dart';
import '../../../auth/data/models/user_model.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../providers/payment_provider.dart';

/// Page 2 of the QR payment flow: Upload payment confirmation screenshot & UTR.
class PaymentProofUploadScreen extends StatefulWidget {
  final bool fromGate;

  const PaymentProofUploadScreen({
    super.key,
    this.fromGate = false,
  });

  @override
  State<PaymentProofUploadScreen> createState() =>
      _PaymentProofUploadScreenState();
}

class _PaymentProofUploadScreenState extends State<PaymentProofUploadScreen> {
  final ImagePicker _picker = ImagePicker();
  final TextEditingController _utrController = TextEditingController();

  Uint8List? _selectedScreenshotBytes;
  String? _selectedScreenshotName;
  bool _isUploading = false;

  @override
  void dispose() {
    _utrController.dispose();
    super.dispose();
  }

  Future<void> _pickScreenshot() async {
    try {
      final XFile? picked = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 1600,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() {
        _selectedScreenshotBytes = bytes;
        _selectedScreenshotName = picked.name;
      });
    } catch (e) {
      if (mounted) {
        AppSnackBar.showError(context, 'Could not pick image: $e');
      }
    }
  }

  Future<void> _submitPaymentProof(
    PaymentProvider paymentProvider,
    AuthProvider authProvider,
    UserModel user,
  ) async {
    if (_selectedScreenshotBytes == null) {
      AppSnackBar.showError(
        context,
        'Please select your payment confirmation screenshot first.',
      );
      return;
    }

    final config = paymentProvider.config;
    final year = config.currentPaymentYear;
    final amount = config.annualMembershipAmount;

    setState(() => _isUploading = true);

    try {
      final storageService = locator<StorageService>();
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final screenshotUrl = await storageService.uploadImage(
        folderName: 'payment_proofs/$year/${user.uid}',
        docId: 'proof_$timestamp',
        fileName: _selectedScreenshotName ?? 'proof_$timestamp.jpg',
        fileBytes: _selectedScreenshotBytes!,
      );

      final tx = await paymentProvider.submitManualPaymentProof(
        user: user,
        amount: amount,
        paymentYear: year,
        screenshotUrl: screenshotUrl,
        transactionRef: _utrController.text,
      );

      if (tx == null) {
        if (mounted) {
          AppSnackBar.showError(
            context,
            paymentProvider.errorMessage ?? 'Failed to submit payment proof.',
          );
        }
        return;
      }

      await authProvider.checkAuthStatus();

      if (!mounted) return;
      AppSnackBar.showSuccess(
        context,
        'Payment screenshot submitted for $year! Your membership is active.',
      );

      if (widget.fromGate) {
        context.go(AppRoutes.home);
      } else {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        AppSnackBar.showError(context, 'Upload failed: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _isUploading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final paymentProvider = context.watch<PaymentProvider>();
    final authProvider = context.watch<AuthProvider>();
    final user = authProvider.currentUser;
    final config = paymentProvider.config;

    return Scaffold(
      backgroundColor: AppColors.brandBackground,
      appBar: CompactAppBar(
        title: 'Upload Payment Proof',
        subtitle: 'Year ${config.currentPaymentYear} • ₹${config.annualMembershipAmount.toStringAsFixed(0)}',
        onBackTap: () => Navigator.of(context).pop(false),
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: AppColors.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Upload Payment Screenshot',
                style: AppTextStyle.headlineMd().copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.onSurface,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Attach the UPI payment confirmation screenshot and enter the UTR / Transaction Reference number if available.',
                style: AppTextStyle.bodySm(color: AppColors.secondary)
                    .copyWith(height: 1.4),
              ),
              const SizedBox(height: AppSpacing.lg),
              InkWell(
                onTap: _isUploading ? null : _pickScreenshot,
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: Container(
                  height: _selectedScreenshotBytes != null ? 260 : 150,
                  decoration: BoxDecoration(
                    color: AppColors.brandBackground,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(
                      color: _selectedScreenshotBytes != null
                          ? AppColors.primary
                          : AppColors.outlineVariant,
                      width: _selectedScreenshotBytes != null ? 1.5 : 1,
                    ),
                  ),
                  child: _selectedScreenshotBytes != null
                      ? Stack(
                          fit: StackFit.expand,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(AppRadius.md),
                              child: Image.memory(
                                _selectedScreenshotBytes!,
                                fit: BoxFit.contain,
                              ),
                            ),
                            Positioned(
                              top: 8,
                              right: 8,
                              child: CircleAvatar(
                                radius: 16,
                                backgroundColor: Colors.black54,
                                child: IconButton(
                                  padding: EdgeInsets.zero,
                                  icon: const Icon(LucideIcons.x,
                                      size: 16, color: Colors.white),
                                  onPressed: () {
                                    setState(() {
                                      _selectedScreenshotBytes = null;
                                      _selectedScreenshotName = null;
                                    });
                                  },
                                ),
                              ),
                            ),
                          ],
                        )
                      : Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(LucideIcons.imagePlus,
                                size: 36, color: AppColors.primary),
                            const SizedBox(height: 10),
                            Text(
                              'Tap to select payment screenshot',
                              style: AppTextStyle.bodyMd(color: AppColors.primary)
                                  .copyWith(fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              TextField(
                controller: _utrController,
                decoration: InputDecoration(
                  labelText: 'UTR / Transaction Reference (Optional)',
                  hintText: 'e.g. 412345678901',
                  prefixIcon: const Icon(LucideIcons.hash, size: 18),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: (_isUploading ||
                          paymentProvider.isLoading ||
                          user == null)
                      ? null
                      : () => _submitPaymentProof(
                            paymentProvider,
                            authProvider,
                            user,
                          ),
                  icon: (_isUploading || paymentProvider.isLoading)
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(LucideIcons.upload,
                          color: Colors.white, size: 20),
                  label: Text(
                    _isUploading ? 'Submitting...' : 'Submit Payment Proof',
                    style: const TextStyle(
                      fontSize: 16,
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
      ),
    );
  }
}
