import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../config/api.dart';
import '../../widgets/glass_card.dart';

class ConsentScreen extends StatefulWidget {
  const ConsentScreen({super.key});
  @override State<ConsentScreen> createState() => _ConsentScreenState();
}

class _ConsentScreenState extends State<ConsentScreen> {
  final _scrollCtrl = ScrollController();
  double _progress = 0.0;

  // 5 inline acknowledgement checkboxes
  bool _ackDataCollection   = false;
  bool _ackConfidentiality  = false;
  bool _ackFinancialInfo    = false;
  bool _ackActivityLogs     = false;
  bool _ackResponsibilities = false;
  bool _finalConsent        = false;

  bool _submitting = false;
  String? _error;

  bool get _allAcked =>
      _ackDataCollection &&
      _ackConfidentiality &&
      _ackFinancialInfo &&
      _ackActivityLogs &&
      _ackResponsibilities;

  bool get _canSubmit => _allAcked && _finalConsent && !_submitting;

  int get _ackedCount => [
        _ackDataCollection,
        _ackConfidentiality,
        _ackFinancialInfo,
        _ackActivityLogs,
        _ackResponsibilities,
        _finalConsent,
      ].where((v) => v).length;

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_onScroll);
  }

  void _onScroll() {
    final max = _scrollCtrl.position.maxScrollExtent;
    if (max <= 0) return;
    setState(() => _progress = (_scrollCtrl.offset / max).clamp(0.0, 1.0));
  }

  @override
  void dispose() {
    _scrollCtrl.removeListener(_onScroll);
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_canSubmit) return;
    setState(() { _submitting = true; _error = null; });
    try {
      await ApiService.instance.post(
        ApiConfig.consentAccept,
        body: {
          'acknowledgements': {
            'ack_data_collection':   _ackDataCollection,
            'ack_confidentiality':   _ackConfidentiality,
            'ack_financial_info':    _ackFinancialInfo,
            'ack_activity_logs':     _ackActivityLogs,
            'ack_responsibilities':  _ackResponsibilities,
          },
          'final_consent': _finalConsent,
        },
      );
      if (!mounted) return;
      Navigator.pushReplacementNamed(context, '/home');
    } on ApiException catch (e) {
      setState(() { _error = e.message; });
    } catch (e) {
      setState(() { _error = e.toString(); });
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            _buildProgressBar(),
            Expanded(
              child: SingleChildScrollView(
                controller: _scrollCtrl,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildDocHeader(),
                    _divider(),
                    _section('1. Introduction and Purpose',
                      'Dishaan Hi-tech (India) Pvt. Ltd. ("the Company") operates an Enterprise Resource Planning (ERP) system to manage its business processes, resources, communication, and project activities. This Employee Terms & Conditions and Data Privacy Agreement ("Agreement") governs the access and use of the ERP system by all employees, contractors, and authorised users of the Company.\n\nBy accepting this Agreement, you acknowledge that you have read, understood, and agree to be bound by the terms described herein. This Agreement is a condition of your continued employment and access to Company systems.'),
                    _divider(),
                    _section('2. Employee Responsibilities',
                      'As an authorised user of the Company ERP system, you are responsible for:\n\n• Using the system solely for legitimate business purposes authorised by the Company.\n• Maintaining the confidentiality of your login credentials and not sharing them with any other person.\n• Reporting any suspected security breach, unauthorised access, or system misuse to your reporting manager or the IT administrator promptly.\n• Complying with all applicable Company policies, procedures, and applicable laws while using the system.\n• Ensuring that any information entered into the system is accurate and complete to the best of your knowledge.'),
                    _divider(),
                    _section('3. ERP System Usage Policy',
                      'The ERP system is provided exclusively for work-related activities of the Company. Use of the system for personal, unauthorised commercial, or any illegal activity is strictly prohibited.\n\nAccess to specific modules within the ERP system is governed by your assigned role and project permissions. You may not attempt to access modules or data outside the scope of your assigned role.\n\nThe Company reserves the right to modify, suspend, or revoke access to the system at any time for operational, security, or disciplinary reasons, without prior notice.'),
                    _divider(),
                    _section('4. Employee Account and Authentication Security',
                      'Each user account in the ERP system is personal and non-transferable. You must:\n\n• Choose a strong password and not reuse passwords across systems.\n• Log out of the system when leaving your workstation or device unattended.\n• Immediately notify the IT administrator if you suspect that your credentials have been compromised.\n• Not attempt to access the accounts or data of other employees.\n\nThe Company may enforce session timeouts, password expiry policies, and multi-factor authentication at its discretion.'),
                    _divider(),
                    _section('5. Employee Personal Data Collection',
                      'As part of your employment and your use of the ERP system, the Company may collect and process personal information about you, including but not limited to:\n\n• Full name, employee code, designation, and department.\n• Contact details: email address and mobile number.\n• Profile photograph and digital signature (where provided).\n• Login credentials in encrypted form.\n• Assigned roles, permissions, and project associations.\n• Activity data generated through your use of the ERP system.\n\nThis information is collected and processed for legitimate employment, operational, and legal purposes as described further in this Agreement.'),
                    _ackBox(
                      key: 'ack_data_collection',
                      label: 'I acknowledge that the Company may collect and process relevant personal information for legitimate employment and operational purposes as described in this Agreement.',
                      value: _ackDataCollection,
                      onChanged: (v) => setState(() => _ackDataCollection = v ?? false),
                    ),
                    _divider(),
                    _section('6. Purpose of Data Collection and Processing',
                      'The personal and operational information collected through the ERP system is used for the following purposes:\n\n• Administration of your employment, payroll, attendance, and performance records.\n• Management of project assignments, tasks, and workflows.\n• Communication and collaboration among employees and project teams.\n• Generation of reports for internal management and statutory compliance.\n• Audit trails and system security monitoring.\n• Compliance with applicable laws, regulations, and contractual obligations.\n\nThe Company does not use your personal information for purposes incompatible with those described above without obtaining separate informed consent.'),
                    _divider(),
                    _section('7. Employee Data Access and Authorisation',
                      'Access to employee personal data within the ERP system is restricted on a strict need-to-know basis. Access is granted based on:\n\n• Your assigned organisational role (e.g., user, manager, administrator).\n• Your assigned project scope and project-specific permissions.\n\nSystem administrators may access employee data for system administration, support, and security purposes. Authorised management personnel may access data relevant to their supervisory responsibilities. No employee may access data outside the scope of their assigned role and permissions.'),
                    _divider(),
                    _section('8. Data Confidentiality',
                      'All information that you access, process, or generate through the ERP system is confidential and proprietary to the Company. You must:\n\n• Not disclose, copy, transfer, or publish any confidential information obtained through the ERP system to unauthorised persons, inside or outside the Company.\n• Not retain confidential information beyond the period of your employment unless specifically authorised.\n• Return or destroy all confidential information in your possession upon termination of your employment, as directed by the Company.\n\nThis obligation of confidentiality continues after the termination of your employment.'),
                    _ackBox(
                      key: 'ack_confidentiality',
                      label: 'I understand my responsibility to maintain the confidentiality of Company information and employee data accessed through the ERP system.',
                      value: _ackConfidentiality,
                      onChanged: (v) => setState(() => _ackConfidentiality = v ?? false),
                    ),
                    _divider(),
                    _section('9. Business and Financial Information Protection',
                      'The ERP system contains sensitive business and financial information, including but not limited to project budgets, financial transactions, vendor information, billing records, and contractual details.\n\nYou are strictly prohibited from:\n\n• Disclosing, copying, transmitting, or distributing any business or financial information from the ERP system to unauthorised persons.\n• Using business or financial information accessed through the ERP system for personal benefit or competitive purposes.\n• Modifying or deleting financial or business records without proper authorisation.\n\nAny breach of this obligation may result in disciplinary action and legal proceedings.'),
                    _ackBox(
                      key: 'ack_financial_info',
                      label: 'I understand that unauthorised disclosure, copying, modification, or distribution of Company financial and business information is prohibited.',
                      value: _ackFinancialInfo,
                      onChanged: (v) => setState(() => _ackFinancialInfo = v ?? false),
                    ),
                    _divider(),
                    _section('10. Activity Logs and Audit Trails',
                      'The ERP system records activity logs and audit trails for security, operational, and compliance purposes. This may include:\n\n• Login and logout timestamps associated with your user account.\n• The IP address and device information from which you access the system.\n• Module access events and actions performed within the system.\n• Data entries, modifications, and approvals made by your user account.\n\nThese records are maintained for internal security monitoring, operational auditing, and regulatory compliance. They are accessible to authorised system administrators and management personnel on a need-to-know basis.'),
                    _ackBox(
                      key: 'ack_activity_logs',
                      label: 'I acknowledge that my ERP account activities may be recorded for security, operational, and audit purposes, as described in this Agreement.',
                      value: _ackActivityLogs,
                      onChanged: (v) => setState(() => _ackActivityLogs = v ?? false),
                    ),
                    _divider(),
                    _section('11. Device and Application Security',
                      'You are responsible for maintaining the security of the device on which you access the ERP system. This includes:\n\n• Ensuring that your device has up-to-date operating system and application software.\n• Not installing untrusted applications on the device used to access the ERP system.\n• Enabling device-level security controls such as screen lock and device encryption where available.\n• Not accessing the ERP system over unsecured or public Wi-Fi networks without appropriate precautions.\n\nThe Company is not responsible for data breaches or security incidents arising from inadequate device security measures within your control.'),
                    _divider(),
                    _section('12. Data Retention and Storage',
                      'Employee personal data and ERP records are retained for the period necessary to fulfil the purposes for which they were collected, and as required by applicable laws and regulations.\n\n[Note for Company Review: Specific retention periods for each category of data should be defined and inserted here in consultation with legal counsel, in accordance with applicable Indian employment, tax, and regulatory requirements.]\n\nUpon expiry of the applicable retention period, personal data will be securely deleted or anonymised in accordance with the Company\'s data retention policy.'),
                    _divider(),
                    _section('13. Third-Party Services and Infrastructure',
                      'The ERP system may use third-party services and infrastructure for hosting, storage, file management, communication, and other operational purposes. The Company selects third-party service providers with appropriate security standards and contractual obligations.\n\n[Note for Company Review: Please identify and list specific third-party service providers used (e.g., cloud hosting, storage services, communication tools) and confirm the data processing arrangements in place with each.]\n\nThe Company does not sell or license your personal data to third parties for commercial purposes.'),
                    _divider(),
                    _section('14. Data Sharing and Disclosure',
                      'Your personal and operational information may be shared with:\n\n• Authorised employees and management within the Company who have a legitimate need for such information.\n• Third-party service providers engaged by the Company who process data on its behalf, under appropriate contractual protections.\n• Regulatory authorities, government agencies, or courts, where required by applicable law.\n\nPersonal data will not be disclosed to external parties outside of the circumstances described above without your prior consent, except where required by law.'),
                    _divider(),
                    _section('15. Employee Responsibilities During Employment',
                      'During your employment, you must:\n\n• Access only those modules and data that you are authorised to use by your assigned role and project scope.\n• Report immediately any breach, vulnerability, or suspected misuse of the ERP system to your manager or the IT administrator.\n• Follow all Company policies related to information security, data protection, and acceptable use of IT systems.\n• Not attempt to bypass, circumvent, or interfere with any security control or access restriction in the ERP system.\n• Keep your login credentials confidential and change them regularly.\n• Cooperate fully with any internal investigation related to ERP system usage or data security.'),
                    _ackBox(
                      key: 'ack_responsibilities',
                      label: 'I agree to follow the Company\'s information security, data protection, and ERP usage policies during my employment.',
                      value: _ackResponsibilities,
                      onChanged: (v) => setState(() => _ackResponsibilities = v ?? false),
                    ),
                    _divider(),
                    _section('16. Unauthorised Access and Misuse',
                      'Unauthorised access to the ERP system or misuse of its features is strictly prohibited and may constitute a violation of applicable law, including but not limited to the Information Technology Act, 2000 (India) and its amendments.\n\nProhibited activities include but are not limited to:\n\n• Attempting to gain access to modules or data beyond your authorised scope.\n• Sharing or misusing another user\'s login credentials.\n• Attempting to extract, copy, or transfer confidential data for unauthorised purposes.\n• Introducing malware, viruses, or any other harmful software into the system.\n\nViolation of this policy may result in immediate suspension of access, disciplinary action, and/or legal proceedings.'),
                    _divider(),
                    _section('17. Data Breach and Security Incident Reporting',
                      'If you become aware of or suspect a data breach, security incident, or any unauthorised access to the ERP system, you must:\n\n• Report it immediately to your reporting manager and the IT administrator.\n• Not attempt to investigate, correct, or conceal the incident independently without authorisation.\n• Cooperate fully with the Company\'s incident response procedures.\n\nPrompt reporting of suspected incidents is critical to minimising harm and meeting any applicable legal notification obligations.'),
                    _divider(),
                    _section('18. Employee Rights and Data-Related Queries',
                      'Subject to applicable law, you may have rights in relation to your personal data held by the Company, including the right to request access to, correction of, or deletion of your personal data.\n\n[Note for Company Review: This section should be reviewed and updated in accordance with the Digital Personal Data Protection Act, 2023 (India) and other applicable data protection regulations, once specific compliance guidance is available.]\n\nTo exercise any data-related right or to raise a privacy concern, please contact the Company at the details provided in Section 22 of this Agreement.'),
                    _divider(),
                    _section('19. Policy Updates and Amendments',
                      'The Company reserves the right to amend or update this Agreement at any time. Where a material change is made, the Company will:\n\n• Publish the updated Agreement with a new version number and effective date.\n• Require employees to accept the updated Agreement before continuing to access the ERP system.\n\nContinued use of the ERP system after acceptance of an updated Agreement constitutes your agreement to the revised terms.'),
                    _divider(),
                    _section('20. Limitation of Liability',
                      'The Company makes reasonable efforts to maintain the security and availability of the ERP system but does not warrant that the system will be error-free, uninterrupted, or entirely secure.\n\nThe Company shall not be liable for:\n\n• Any loss of data arising from circumstances beyond its reasonable control.\n• Any indirect, consequential, or incidental loss arising from your use of or inability to use the ERP system.\n\nThe Company\'s total liability for any claim arising under this Agreement shall be limited to the extent permitted by applicable law.'),
                    _divider(),
                    _section('21. Governing Law and Jurisdiction',
                      'This Agreement is governed by and construed in accordance with the laws of India. Any dispute arising out of or in connection with this Agreement shall be subject to the exclusive jurisdiction of the courts located in the State of West Bengal, India.\n\n[Note for Company Review: Please confirm the preferred governing jurisdiction with legal counsel before production deployment.]'),
                    _divider(),
                    _section('22. Company Contact Information',
                      'For any queries, concerns, or requests relating to this Agreement or to the Company\'s data privacy practices, please contact:'),
                    _buildCompanyContact(),
                    const SizedBox(height: 24),
                    _buildFinalConsentSection(),
                    const SizedBox(height: 32),
                  ],
                ),
              ),
            ),
            _buildBottomBar(),
          ],
        ),
      ),
    );
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(color: AppColors.bgCard, boxShadow: [
        BoxShadow(color: AppColors.accentDark.withValues(alpha: 0.08), blurRadius: 8, offset: const Offset(0, 2)),
      ]),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Dishaan Hi-tech (India) Pvt. Ltd.',
                    style: GoogleFonts.playfairDisplay(
                        color: AppColors.accent, fontSize: 15, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text('Employee Terms & Conditions and Data Privacy Agreement',
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProgressBar() {
    final remaining = 6 - _ackedCount;
    return Column(
      children: [
        ClipRRect(
          child: LinearProgressIndicator(
            value: _progress,
            backgroundColor: AppColors.inputFill,
            color: AppColors.accent,
            minHeight: 3,
          ),
        ),
        Container(
          color: AppColors.inputFill,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Reading progress: ${(_progress * 100).toInt()}%',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 11)),
              Text(
                remaining > 0 ? '$remaining acknowledgement${remaining == 1 ? '' : 's'} remaining' : 'All acknowledged ✓',
                style: TextStyle(
                    color: remaining > 0 ? AppColors.accent4 : AppColors.accent2,
                    fontSize: 11,
                    fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDocHeader() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Employee Terms & Conditions\n& Data Privacy Agreement',
              style: GoogleFonts.playfairDisplay(
                  color: AppColors.textPrimary, fontSize: 20, fontWeight: FontWeight.w800, height: 1.3)),
          const SizedBox(height: 10),
          _infoRow(Icons.verified_outlined, 'Version 1.0'),
          _infoRow(Icons.calendar_today_outlined, 'Effective Date: 15 November 2025'),
          _infoRow(Icons.business_outlined, 'Dishaan Hi-tech (India) Pvt. Ltd.'),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.accent.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.accent.withValues(alpha: 0.2)),
            ),
            child: Text(
              'This Agreement sets out the terms and conditions governing your use of the PRAX ERP system and the Company\'s data privacy practices. Please read it carefully and complete all required acknowledgements before proceeding.',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoRow(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(children: [
        Icon(icon, size: 15, color: AppColors.textMuted),
        const SizedBox(width: 6),
        Text(text, style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
      ]),
    );
  }

  Widget _section(String title, String body) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: GoogleFonts.playfairDisplay(
                  color: AppColors.accent, fontSize: 15, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text(body, style: TextStyle(color: AppColors.textSecondary, fontSize: 13.5, height: 1.6)),
        ],
      ),
    );
  }

  Widget _ackBox({
    required String key,
    required String label,
    required bool value,
    ValueChanged<bool?>? onChanged,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: value ? AppColors.accent2.withValues(alpha: 0.08) : AppColors.inputFill,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: value ? AppColors.accent2.withValues(alpha: 0.5) : AppColors.textMuted.withValues(alpha: 0.3),
          width: 1.2,
        ),
      ),
      child: CheckboxListTile(
        value: value,
        onChanged: onChanged,
        title: Text(label,
            style: TextStyle(color: AppColors.textPrimary, fontSize: 13, height: 1.5)),
        controlAffinity: ListTileControlAffinity.leading,
        activeColor: AppColors.accent2,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  Widget _divider() => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Divider(color: AppColors.textMuted.withValues(alpha: 0.2), height: 1),
  );

  Widget _buildCompanyContact() {
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Dishaan Hi-tech (India) Pvt. Ltd.',
              style: TextStyle(color: AppColors.textPrimary, fontSize: 14, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          _contactRow(Icons.location_on_outlined,
              'Narayan Pakuria Uttarpara, Kolaghat,\nPurba Medinipur, West Bengal – 721151, India.'),
          _contactRow(Icons.receipt_long_outlined, 'GSTIN: 19AAGCD1136P1ZC'),
          _contactRow(Icons.person_outline, 'Contact Person: Biswajit Dinda'),
          _contactRow(Icons.phone_outlined, 'Mobile: 9007011223'),
          _contactRow(Icons.email_outlined, 'Email: dishaan.hitech@gmail.com'),
        ],
      ),
    );
  }

  Widget _contactRow(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 15, color: AppColors.textMuted),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: TextStyle(color: AppColors.textSecondary, fontSize: 13, height: 1.5))),
        ],
      ),
    );
  }

  Widget _buildFinalConsentSection() {
    return GlassCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.gavel_rounded, color: AppColors.accent, size: 20),
            const SizedBox(width: 10),
            Text('Final Agreement', style: GoogleFonts.playfairDisplay(
                color: AppColors.accent, fontSize: 16, fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 14),
          Text(
            'I confirm that I have read and understood the Employee Terms & Conditions and Data Privacy Agreement of Dishaan Hi-tech (India) Pvt. Ltd. I acknowledge the responsibilities described in this document and agree to comply with the applicable Company policies.',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 13.5, height: 1.6, fontStyle: FontStyle.italic),
          ),
          const SizedBox(height: 16),
          if (_error != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.accent3.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.accent3.withValues(alpha: 0.3)),
              ),
              child: Row(children: [
                Icon(Icons.error_outline_rounded, color: AppColors.accent3, size: 16),
                const SizedBox(width: 8),
                Expanded(child: Text(_error!, style: TextStyle(color: AppColors.accent3, fontSize: 12))),
              ]),
            ),
            const SizedBox(height: 12),
          ],
          if (!_allAcked) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.accent4.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.accent4.withValues(alpha: 0.3)),
              ),
              child: Row(children: [
                Icon(Icons.info_outline_rounded, color: AppColors.accent4, size: 16),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Please scroll up and complete all ${5 - [_ackDataCollection, _ackConfidentiality, _ackFinancialInfo, _ackActivityLogs, _ackResponsibilities].where((v) => v).length} remaining acknowledgement${(5 - [_ackDataCollection, _ackConfidentiality, _ackFinancialInfo, _ackActivityLogs, _ackResponsibilities].where((v) => v).length) == 1 ? '' : 's'} before proceeding.',
                    style: TextStyle(color: AppColors.accent4, fontSize: 12),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 12),
          ],
          _ackBox(
            key: 'final_consent',
            label: 'I have read, understood, and voluntarily agree to the Employee Terms & Conditions and Data Privacy Agreement.',
            value: _finalConsent,
            onChanged: _allAcked ? (v) => setState(() => _finalConsent = v ?? false) : null,
          ),
        ],
      ),
    );
  }

  Widget _buildBottomBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      decoration: BoxDecoration(
        color: AppColors.bgCard,
        boxShadow: [BoxShadow(color: AppColors.accentDark.withValues(alpha: 0.1), blurRadius: 12, offset: const Offset(0, -3))],
      ),
      child: _SubmitButton(
        enabled: _canSubmit,
        loading: _submitting,
        onTap: _canSubmit ? _submit : null,
      ),
    );
  }
}

class _SubmitButton extends StatelessWidget {
  final bool enabled;
  final bool loading;
  final VoidCallback? onTap;
  const _SubmitButton({required this.enabled, required this.loading, this.onTap});

  @override
  Widget build(BuildContext context) {
    const radius = 14.0;
    return Opacity(
      opacity: enabled ? 1.0 : 0.55,
      child: Container(
        height: 54,
        width: double.infinity,
        decoration: AppTheme.glossyBrown(radius: radius).copyWith(
          boxShadow: enabled
              ? [BoxShadow(color: AppColors.accentDark.withValues(alpha: 0.3), blurRadius: 14, offset: const Offset(0, 6))]
              : const [],
        ),
        child: Stack(
          children: [
            if (enabled) Positioned(
              top: 1, left: 1, right: 1, height: 26,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(radius - 1)),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter, end: Alignment.bottomCenter,
                    colors: [Colors.white.withValues(alpha: 0.3), Colors.white.withValues(alpha: 0.02)],
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(radius),
                  onTap: onTap,
                  child: Center(
                    child: loading
                        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Color(0xFFFFF4E6)))
                        : Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.check_circle_outline_rounded, color: Color(0xFFFFF4E6), size: 20),
                              const SizedBox(width: 8),
                              Text(
                                enabled ? 'Agree & Continue' : 'Complete All Acknowledgements',
                                style: const TextStyle(color: Color(0xFFFFF4E6), fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: 0.5),
                              ),
                            ],
                          ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
