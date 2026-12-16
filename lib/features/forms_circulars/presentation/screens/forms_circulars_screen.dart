import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_text_style.dart';
import '../../../../core/utils/file_download_helper.dart';
import '../../../../core/widgets/app_pdf_viewer_screen.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../../core/widgets/compact_app_bar.dart';
import '../../../../core/utils/app_date_formatter.dart';
import '../../data/models/form_circular_model.dart';
import '../providers/forms_circulars_provider.dart';

class FormsCircularsScreen extends StatefulWidget {
  const FormsCircularsScreen({super.key});

  @override
  State<FormsCircularsScreen> createState() => _FormsCircularsScreenState();
}

class _FormsCircularsScreenState extends State<FormsCircularsScreen> {
  static const int _pageSize = 20;

  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  String _searchQuery = '';
  int _visibleCount = _pageSize;
  int _totalFilteredCount = 0;
  final Set<String> _downloadingIds = {};

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<FormsCircularsProvider>().fetchAllForms();
    });
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    if (_scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 200 &&
        _visibleCount < _totalFilteredCount) {
      setState(() {
        _visibleCount = (_visibleCount + _pageSize).clamp(0, _totalFilteredCount);
      });
    }
  }

  void _loadMore() {
    if (_visibleCount >= _totalFilteredCount) return;
    setState(() {
      _visibleCount = (_visibleCount + _pageSize).clamp(0, _totalFilteredCount);
    });
  }

  String _resolvePdfFileName(FormCircularModel form) {
    final raw = form.pdfName.trim();
    if (raw.isNotEmpty) {
      return raw.toLowerCase().endsWith('.pdf') ? raw : '$raw.pdf';
    }
    final sanitized = form.title
        .replaceAll(RegExp(r'[^\w\s-]'), '')
        .trim()
        .replaceAll(RegExp(r'\s+'), '_');
    return '${sanitized.isEmpty ? 'form_circular' : sanitized}.pdf';
  }

  Future<void> _downloadForm(FormCircularModel form) async {
    if (_downloadingIds.contains(form.id)) return;

    final pdfUrl = form.pdfUrl.trim();
    final externalUrl = form.externalUrl?.trim() ?? '';

    if (pdfUrl.isEmpty && externalUrl.isNotEmpty) {
      final uri = Uri.parse(externalUrl);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open $externalUrl')),
        );
      }
      return;
    }

    if (pdfUrl.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No document available to download')),
        );
      }
      return;
    }

    setState(() => _downloadingIds.add(form.id));
    try {
      Uint8List? bytes =
          await context.read<FormsCircularsProvider>().downloadPdf(form);

      if (bytes == null && !pdfUrl.startsWith('mock://')) {
        final response = await http
            .get(Uri.parse(pdfUrl))
            .timeout(const Duration(seconds: 30));
        if (response.statusCode == 200) {
          bytes = response.bodyBytes;
        }
      }

      if (bytes == null || bytes.isEmpty) {
        throw Exception('Unable to download PDF bytes');
      }

      final fileName = _resolvePdfFileName(form);
      final saved = await downloadFile(
        bytes: bytes,
        fileName: fileName,
        mimeType: 'application/pdf',
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              saved != null
                  ? 'Downloaded $fileName'
                  : 'Download cancelled or failed',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to download PDF: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _downloadingIds.remove(form.id));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FormsCircularsProvider>();
    final forms = provider.forms;
    final filteredForms = forms.where((f) {
      return f.title.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          (f.circularNumber?.toLowerCase().contains(_searchQuery.toLowerCase()) ?? false);
    }).toList();
    _totalFilteredCount = filteredForms.length;
    final visibleForms = filteredForms.take(_visibleCount).toList();
    final hasMore = visibleForms.length < filteredForms.length;

    return Scaffold(
      backgroundColor: AppColors.brandBackground,
      appBar: CompactAppBar(
        title: 'Forms & Circulars',
        subtitle: 'Submit required forms',
        rightIcon: Icons.description_outlined,
        onBackTap: () {
          if (context.canPop()) {
            context.pop();
          } else {
            context.go(AppRoutes.home);
          }
        },
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Search Bar
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              color: Colors.white,
              child: TextField(
                controller: _searchController,
                onChanged: (v) => setState(() {
                  _searchQuery = v;
                  _visibleCount = _pageSize;
                }),
                decoration: InputDecoration(
                  hintText: 'Search forms or circulars by title or number...',
                  prefixIcon: const Icon(Icons.search),
                  filled: true,
                  fillColor: AppColors.brandSecondary.withValues(alpha: 0.03),
                  border: OutlineInputBorder(
                    borderRadius: AppRadius.borderMd,
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            Expanded(
              child: provider.isLoading
                  ? const Center(child: CircularProgressIndicator(color: AppColors.brandPrimary))
                  : provider.error != null
                      ? Center(child: Text(provider.error!, style: const TextStyle(color: AppColors.error)))
                      : filteredForms.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.file_copy_outlined, size: 64, color: Colors.grey.shade400),
                                  const SizedBox(height: 16),
                                  Text(
                                    _searchQuery.isNotEmpty ? 'No forms or circulars match search' : 'No forms or circulars found',
                                    style: const TextStyle(color: Colors.grey, fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                            )
                          : ListView.builder(
                              controller: _scrollController,
                              padding: const EdgeInsets.all(AppSpacing.md),
                              itemCount: visibleForms.length + (hasMore ? 1 : 0),
                              itemBuilder: (context, index) {
                                if (index == visibleForms.length) {
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                                    child: Center(
                                      child: OutlinedButton.icon(
                                        onPressed: _loadMore,
                                        icon: const Icon(Icons.expand_more),
                                        label: Text(
                                          'Load More (${filteredForms.length - visibleForms.length} remaining)',
                                        ),
                                      ),
                                    ),
                                  );
                                }
                                final f = visibleForms[index];
                                final isDownloading = _downloadingIds.contains(f.id);
                                return Container(
                                  margin: const EdgeInsets.only(bottom: AppSpacing.md),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: AppRadius.borderLg,
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(alpha: 0.02),
                                        blurRadius: 10,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                    border: Border.all(color: Colors.grey.shade100),
                                  ),
                                  child: ListTile(
                                    contentPadding: const EdgeInsets.all(AppSpacing.md),
                                    leading: Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: Colors.blue.shade50,
                                        borderRadius: AppRadius.borderMd,
                                      ),
                                      child: const Icon(Icons.file_copy, color: Colors.blue, size: 24),
                                    ),
                                    title: Text(
                                      f.title,
                                      style: AppTextStyle.bodyLg(color: AppColors.brandSecondary).copyWith(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    subtitle: Padding(
                                      padding: const EdgeInsets.only(top: 4.0),
                                      child: Text(
                                        'Circular No: ${f.circularNumber ?? "N/A"} | Date: ${AppDateFormatter.formatToDateMonthYear(f.date)}',
                                        style: const TextStyle(fontSize: 12, color: Colors.grey),
                                      ),
                                    ),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          tooltip: 'Download',
                                          onPressed: isDownloading
                                              ? null
                                              : () => _downloadForm(f),
                                          icon: isDownloading
                                              ? const SizedBox(
                                                  width: 18,
                                                  height: 18,
                                                  child: CircularProgressIndicator(
                                                    strokeWidth: 2,
                                                    color: AppColors.brandPrimary,
                                                  ),
                                                )
                                              : const Icon(
                                                  Icons.download_outlined,
                                                  color: AppColors.brandPrimary,
                                                ),
                                        ),
                                        const Icon(Icons.chevron_right),
                                      ],
                                    ),
                                    onTap: () async {
                                      if (f.externalUrl != null && f.externalUrl!.trim().isNotEmpty) {
                                        final uri = Uri.parse(f.externalUrl!.trim());
                                        if (await canLaunchUrl(uri)) {
                                          await launchUrl(uri, mode: LaunchMode.externalApplication);
                                        } else {
                                          if (context.mounted) {
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(content: Text('Could not launch ${f.externalUrl}')),
                                            );
                                          }
                                        }
                                      } else {
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (context) => AppPdfViewerScreen(
                                              title: f.title,
                                              pdfUrl: f.pdfUrl,
                                              folderName: 'forms_circulars',
                                              docId: f.id,
                                            ),
                                          ),
                                        );
                                      }
                                    },
                                  ),
                                );
                              },
                            ),
            ),
          ],
        ),
      ),
    );
  }
}
