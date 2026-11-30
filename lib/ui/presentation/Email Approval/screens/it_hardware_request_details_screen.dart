import 'package:el_race/core/utils/responsive_breakpoints.dart';
import 'package:el_race/ui/presentation/Email%20Approval/data/it_hardware_approval_api.dart';
import 'package:el_race/ui/presentation/Email%20Approval/data/it_hardware_request_repository.dart';
import 'package:el_race/ui/presentation/Email%20Approval/models/it_hardware_approval.dart';
import 'package:el_race/ui/presentation/Email%20Approval/theme/approvals_overview_theme.dart';
import 'package:el_race/ui/presentation/Email%20Approval/utils/approval_display_helpers.dart';
import 'package:el_race/ui/widgets/contextual_glass_chrome_header.dart';
import 'package:el_race/utils/safe_insets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

/// Details of one IT Hardware approval, loaded by record id.
///
/// Shows only fields confirmed by the API. Approve / Reject are offered
/// according to the detail's permission flags, and the comment dialogs follow
/// `approve_comment_required` / `reject_reason_required`. A successful action
/// pops with `true` so the Waiting list refreshes as for other categories.
class ItHardwareRequestDetailsScreen extends StatefulWidget {
  const ItHardwareRequestDetailsScreen({
    super.key,
    required this.requestId,
    required this.repository,
    this.chromeBuilder,
  });

  final int requestId;
  final ItHardwareApprovalRepository repository;

  /// Replaces the shared glass header. Tests use it because that header needs
  /// Firebase; production leaves it null.
  final Widget Function(BuildContext context, String title)? chromeBuilder;

  @override
  State<ItHardwareRequestDetailsScreen> createState() =>
      _ItHardwareRequestDetailsScreenState();
}

class _ItHardwareRequestDetailsScreenState
    extends State<ItHardwareRequestDetailsScreen> {
  late Future<ItHardwareApprovalDetail> _detailFuture;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _detailFuture = widget.repository.fetchDetail(widget.requestId);
  }

  void _retry() {
    setState(() {
      _detailFuture = widget.repository.fetchDetail(widget.requestId);
    });
  }

  Widget _chrome(String title) {
    final builder = widget.chromeBuilder;
    if (builder != null) return builder(context, title);
    return ContextualGlassChromeHeader(
      title: title,
      showBack: true,
      onLightSurface: true,
      transparentGlassBar: false,
      scrimTopOpacity: 0,
    );
  }

  String _errorText(Object? error) {
    if (error is ItHardwareApprovalException) return error.message;
    return 'Something went wrong. Please try again.';
  }

  /// Returns the trimmed comment (possibly empty when not [required]), or
  /// null when the dialog was cancelled.
  Future<String?> _requestComment({
    required String title,
    required String hint,
    required String confirmLabel,
    required bool required,
  }) async {
    return showDialog<String>(
      context: context,
      builder: (_) => _CommentDialog(
        title: title,
        hint: hint,
        confirmLabel: confirmLabel,
        required: required,
      ),
    );
  }

  Future<void> _runAction(
    ItHardwareApprovalDetail detail, {
    required bool approve,
  }) async {
    if (_submitting) return;

    String? comment;
    if (approve) {
      // One tap unless the server requires a comment.
      if (detail.approveCommentRequired) {
        comment = await _requestComment(
          title: 'Approval Comment',
          hint: 'Enter your approval comment...',
          confirmLabel: 'Approve',
          required: true,
        );
        if (comment == null) return;
      }
    } else {
      comment = await _requestComment(
        title: 'Reject Comment',
        hint: 'Enter the reason for rejection...',
        confirmLabel: 'Reject',
        required: detail.rejectReasonRequired,
      );
      if (comment == null) return;
    }
    if (!mounted) return;

    setState(() => _submitting = true);
    try {
      if (approve) {
        await widget.repository.approve(
          detail.recordId,
          comment: comment,
          commentRequired: detail.approveCommentRequired,
        );
      } else {
        await widget.repository.reject(
          detail.recordId,
          comment: comment ?? '',
          reasonRequired: detail.rejectReasonRequired,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_errorText(error))),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ItHardwareApprovalDetail>(
      future: _detailFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return _buildShell(
            title: 'IT Hardware Request',
            child: const Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.hasError || !snapshot.hasData) {
          return _buildShell(
            title: 'IT Hardware Request',
            child: _LoadError(
              message: snapshot.hasError
                  ? _errorText(snapshot.error)
                  : 'Unable to load the IT hardware request.',
              onRetry: _retry,
            ),
          );
        }

        return _buildDetail(snapshot.requireData);
      },
    );
  }

  Widget _buildShell({required String title, required Widget child}) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: ApprovalsOverviewTheme.overlay,
      child: Scaffold(
        backgroundColor: ApprovalsOverviewTheme.screenBase,
        body: Stack(
          fit: StackFit.expand,
          children: [
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: ApprovalsOverviewTheme.screenGradient,
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _chrome(title),
                Expanded(child: child),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetail(ItHardwareApprovalDetail detail) {
    final header = detail.header;
    final hasActions = detail.canApprove || detail.canReject;
    final requestType = detail.requestType ?? header.type ?? '';

    final employeeInformation = [
      _ItDetailItem('Employee', header.empName ?? ''),
      _ItDetailItem('Employee ID', header.empId ?? ''),
    ];
    final requestInformation = [
      _ItDetailItem('Reference', header.name ?? ''),
      _ItDetailItem('Status', header.displayState),
      _ItDetailItem('Request Date', header.date ?? ''),
      _ItDetailItem('Request Type', requestType),
      _ItDetailItem('Project', detail.project ?? ''),
    ];

    return PopScope(
      // While an approve / reject is in flight the user cannot leave (system
      // back, swipe gesture or the header back button, which uses maybePop).
      // The explicit pop(true) after success is not affected.
      canPop: !_submitting,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: ApprovalsOverviewTheme.overlay,
        child: Scaffold(
          backgroundColor: ApprovalsOverviewTheme.screenBase,
          body: Stack(
            fit: StackFit.expand,
            children: [
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: ApprovalsOverviewTheme.screenGradient,
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _chrome(
                    (header.name ?? '').isNotEmpty
                        ? header.name!
                        : 'IT Hardware Request',
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      physics: const ClampingScrollPhysics(),
                      padding: EdgeInsets.fromLTRB(
                        16.tw,
                        4.th,
                        16.tw,
                        (hasActions ? 82.th : 16.th) +
                            context.systemBottomInset,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _RequestHeader(
                            name: header.empName ?? '',
                            stateLabel: header.displayState,
                            imageUrl: header.employeeImage ?? '',
                          ),
                          SizedBox(height: 8.th),
                          _ItDetailsSection(
                            title: 'Employee Information',
                            items: employeeInformation,
                          ),
                          SizedBox(height: 8.th),
                          _ItDetailsSection(
                            title: 'Request Information',
                            items: requestInformation,
                            note: detail.notes,
                          ),
                          SizedBox(height: 8.th),
                          _ApprovalStepsSection(steps: detail.approvals),
                          SizedBox(height: 8.th),
                          _HardwareLinesSection(lines: detail.lines),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              if (hasActions)
                Positioned(
                  left: 16.tw,
                  right: 16.tw,
                  bottom: context.systemBottomInset + 8.th,
                  child: _DecisionBar(
                    submitting: _submitting,
                    onReject: detail.canReject
                        ? () => _runAction(detail, approve: false)
                        : null,
                    onApprove: detail.canApprove
                        ? () => _runAction(detail, approve: true)
                        : null,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Comment prompt. It owns its controller so the controller is disposed only
/// after the dialog (including its closing animation) is gone.
class _CommentDialog extends StatefulWidget {
  const _CommentDialog({
    required this.title,
    required this.hint,
    required this.confirmLabel,
    required this.required,
  });

  final String title;
  final String hint;
  final String confirmLabel;
  final bool required;

  @override
  State<_CommentDialog> createState() => _CommentDialogState();
}

class _CommentDialogState extends State<_CommentDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final value = _controller.text.trim();
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 50,
        minLines: 3,
        maxLines: 4,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          hintText: widget.hint,
          border: const OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: widget.required && value.isEmpty
              ? null
              : () => Navigator.of(context).pop(value),
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(24.tw),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline_rounded,
              size: 40.tsp,
              color: ApprovalsOverviewTheme.itRequest,
            ),
            SizedBox(height: 12.th),
            Text(
              message,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 12.tsp,
                color: ApprovalsOverviewTheme.textSoft,
              ),
            ),
            SizedBox(height: 14.th),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

class _RequestHeader extends StatelessWidget {
  const _RequestHeader({
    required this.name,
    required this.stateLabel,
    required this.imageUrl,
  });

  final String name;
  final String stateLabel;
  final String imageUrl;

  @override
  Widget build(BuildContext context) {
    return OverviewGlassPanel(
      fillAlpha: 0.88,
      blurSigma: 10,
      radius: 16,
      padding: EdgeInsets.symmetric(horizontal: 10.tw, vertical: 8.th),
      child: Row(
        children: [
          ApprovalDisplayHelpers.buildCircleAvatar(
            imageData: imageUrl,
            size: 62.tw,
            initials: name,
          ),
          SizedBox(width: 12.tw),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.isEmpty ? 'Employee' : name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 15.tsp,
                    fontWeight: FontWeight.w700,
                    color: ApprovalsOverviewTheme.textDark,
                    height: 1.2,
                  ),
                ),
                if (stateLabel.isNotEmpty) ...[
                  SizedBox(height: 6.th),
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: 10.tw,
                      vertical: 5.th,
                    ),
                    decoration: BoxDecoration(
                      color: ApprovalsOverviewTheme.itRequest,
                      borderRadius: BorderRadius.circular(16.tr),
                    ),
                    child: Text(
                      stateLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        fontSize: 10.tsp,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ItDetailsSection extends StatelessWidget {
  const _ItDetailsSection({
    required this.title,
    required this.items,
    this.note,
  });

  final String title;
  final List<_ItDetailItem> items;

  /// Free-text notes, shown full width below the cells when present.
  final String? note;

  @override
  Widget build(BuildContext context) {
    final visible = items
        .where((item) => item.value.trim().isNotEmpty)
        .toList(growable: false);
    final noteText = (note ?? '').trim();
    if (visible.isEmpty && noteText.isEmpty) return const SizedBox.shrink();

    return OverviewGlassPanel(
      fillAlpha: 0.9,
      blurSigma: 8,
      radius: 16,
      padding: EdgeInsets.fromLTRB(14.tw, 12.th, 14.tw, 12.th),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionTitle(title),
          SizedBox(height: 10.th),
          LayoutBuilder(
            builder: (context, constraints) {
              final gap = 8.tw;
              final cellWidth = (constraints.maxWidth - gap) / 2;
              return Wrap(
                spacing: gap,
                runSpacing: 8.th,
                children: [
                  for (final item in visible)
                    SizedBox(
                      width: cellWidth,
                      child: _ItDetailCell(item: item),
                    ),
                  if (noteText.isNotEmpty)
                    SizedBox(
                      width: constraints.maxWidth,
                      child: _ItDetailCell(
                        item: _ItDetailItem('Notes', noteText),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ApprovalStepsSection extends StatelessWidget {
  const _ApprovalStepsSection({required this.steps});

  final List<ItHardwareApprovalStep> steps;

  @override
  Widget build(BuildContext context) {
    if (steps.isEmpty) return const SizedBox.shrink();

    return OverviewGlassPanel(
      fillAlpha: 0.9,
      blurSigma: 8,
      radius: 16,
      padding: EdgeInsets.fromLTRB(14.tw, 12.th, 14.tw, 12.th),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionTitle('Approvals'),
          SizedBox(height: 10.th),
          for (var index = 0; index < steps.length; index++) ...[
            _ApprovalStepCard(step: steps[index], position: index + 1),
            if (index != steps.length - 1) SizedBox(height: 8.th),
          ],
        ],
      ),
    );
  }
}

class _ApprovalStepCard extends StatelessWidget {
  const _ApprovalStepCard({required this.step, required this.position});

  final ItHardwareApprovalStep step;
  final int position;

  String get _status {
    if (step.approved) return 'Approved';
    if (step.skipped) return 'Skipped';
    if ((step.rejectReason ?? '').isNotEmpty) return 'Rejected';
    return 'Pending';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(10.tw),
      decoration: BoxDecoration(
        color: ApprovalsOverviewTheme.screenTintLight.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(12.tr),
        border: Border.all(color: Colors.white.withValues(alpha: 0.85)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Step ${step.sequence ?? position}',
            style: GoogleFonts.poppins(
              fontSize: 9.tsp,
              fontWeight: FontWeight.w700,
              color: ApprovalsOverviewTheme.itRequest,
            ),
          ),
          SizedBox(height: 8.th),
          _LineValue(label: 'Description', value: step.description ?? ''),
          _LineValue(label: 'Approver', value: step.approverName ?? ''),
          if ((step.delegatedTo ?? '').isNotEmpty)
            _LineValue(label: 'Delegated to', value: step.delegatedTo!),
          _LineValue(label: 'Status', value: _status),
          if ((step.approveTime ?? '').isNotEmpty)
            _LineValue(label: 'Time', value: step.approveTime!),
          if ((step.comments ?? '').isNotEmpty)
            _LineValue(label: 'Comments', value: step.comments!),
          if ((step.rejectReason ?? '').isNotEmpty)
            _LineValue(
              label: 'Reject reason',
              value: step.rejectReason!,
              last: true,
            ),
        ],
      ),
    );
  }
}

class _HardwareLinesSection extends StatelessWidget {
  const _HardwareLinesSection({required this.lines});

  final List<ItHardwareLine> lines;

  @override
  Widget build(BuildContext context) {
    return OverviewGlassPanel(
      fillAlpha: 0.9,
      blurSigma: 8,
      radius: 16,
      padding: EdgeInsets.fromLTRB(14.tw, 12.th, 14.tw, 12.th),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionTitle('Requested Hardware Items'),
          SizedBox(height: 10.th),
          if (lines.isEmpty)
            Text(
              'No requested hardware items.',
              style: GoogleFonts.poppins(
                fontSize: 11.tsp,
                color: ApprovalsOverviewTheme.textSoft,
              ),
            )
          else
            for (var index = 0; index < lines.length; index++) ...[
              _HardwareLineCard(index: index + 1, line: lines[index]),
              if (index != lines.length - 1) SizedBox(height: 8.th),
            ],
        ],
      ),
    );
  }
}

class _HardwareLineCard extends StatelessWidget {
  const _HardwareLineCard({required this.index, required this.line});

  final int index;
  final ItHardwareLine line;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(10.tw),
      decoration: BoxDecoration(
        color: ApprovalsOverviewTheme.screenTintLight.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(12.tr),
        border: Border.all(color: Colors.white.withValues(alpha: 0.85)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Item $index',
            style: GoogleFonts.poppins(
              fontSize: 9.tsp,
              fontWeight: FontWeight.w700,
              color: ApprovalsOverviewTheme.itRequest,
            ),
          ),
          SizedBox(height: 8.th),
          _LineValue(
            label: 'Hardware Type',
            value: line.hardwareType ?? '',
            last: true,
          ),
        ],
      ),
    );
  }
}

class _LineValue extends StatelessWidget {
  const _LineValue({
    required this.label,
    required this.value,
    this.last = false,
  });

  final String label;
  final String value;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 6.th),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 92.tw,
            child: Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 9.tsp,
                fontWeight: FontWeight.w500,
                color: ApprovalsOverviewTheme.textSoft,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value.trim().isEmpty ? '-' : value,
              style: GoogleFonts.poppins(
                fontSize: 10.tsp,
                fontWeight: FontWeight.w600,
                color: ApprovalsOverviewTheme.textDark,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title.toUpperCase(),
      style: GoogleFonts.poppins(
        fontSize: 10.tsp,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.7,
        color: ApprovalsOverviewTheme.screenDeep,
      ),
    );
  }
}

class _ItDetailCell extends StatelessWidget {
  const _ItDetailCell({required this.item});

  final _ItDetailItem item;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(minHeight: 68.th),
      padding: EdgeInsets.symmetric(horizontal: 10.tw, vertical: 10.th),
      decoration: BoxDecoration(
        color: ApprovalsOverviewTheme.screenTintLight.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(12.tr),
        border: Border.all(color: Colors.white.withValues(alpha: 0.85)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            item.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(
              fontSize: 9.tsp,
              fontWeight: FontWeight.w500,
              color: ApprovalsOverviewTheme.textSoft,
            ),
          ),
          SizedBox(height: 4.th),
          Text(
            item.value,
            maxLines: 6,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(
              fontSize: 12.tsp,
              fontWeight: FontWeight.w700,
              height: 1.2,
              color: ApprovalsOverviewTheme.textDark,
            ),
          ),
        ],
      ),
    );
  }
}

class _DecisionBar extends StatelessWidget {
  const _DecisionBar({
    required this.submitting,
    required this.onReject,
    required this.onApprove,
  });

  final bool submitting;

  /// Null hides the button (action not permitted).
  final VoidCallback? onReject;
  final VoidCallback? onApprove;

  @override
  Widget build(BuildContext context) {
    return OverviewGlassPanel(
      fillAlpha: 0.82,
      blurSigma: 14,
      radius: 20,
      padding: EdgeInsets.symmetric(horizontal: 8.tw, vertical: 6.th),
      child: Row(
        children: [
          if (onReject != null)
            Expanded(
              child: _DecisionButton(
                label: 'Reject',
                icon: Icons.close_rounded,
                foreground: const Color(0xFFC62828),
                background: const Color(0xFFF7D6D8),
                onTap: submitting ? null : onReject,
              ),
            ),
          if (onReject != null && onApprove != null) SizedBox(width: 8.tw),
          if (onApprove != null)
            Expanded(
              child: _DecisionButton(
                label: 'Approve',
                icon: Icons.check_rounded,
                foreground: const Color(0xFF168A50),
                background: const Color(0xFFD7EFE2),
                onTap: submitting ? null : onApprove,
              ),
            ),
        ],
      ),
    );
  }
}

class _DecisionButton extends StatelessWidget {
  const _DecisionButton({
    required this.label,
    required this.icon,
    required this.foreground,
    required this.background,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color foreground;
  final Color background;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(14.tr),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14.tr),
        child: SizedBox(
          height: 48.th,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 28.tw,
                height: 28.tw,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: foreground.withValues(alpha: 0.4)),
                ),
                child: Icon(icon, size: 17.tsp, color: foreground),
              ),
              SizedBox(width: 8.tw),
              Text(
                label,
                style: GoogleFonts.poppins(
                  fontSize: 13.tsp,
                  fontWeight: FontWeight.w700,
                  color: foreground,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ItDetailItem {
  const _ItDetailItem(this.label, this.value);

  final String label;
  final String value;
}
