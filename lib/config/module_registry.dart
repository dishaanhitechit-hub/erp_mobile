// ─────────────────────────────────────────────────────────────────────────────
//  MODULE REGISTRY — every screen of the app, grouped exactly like the web
//  frontend's sidebar (erp-frontend/src/config/sidebar.config.js).
//
//  To add a module: add an ErpModule to the right group. To change whether it
//  is view/edit/hidden, edit config/access_control.dart (not here).
//
//  Not on mobile on purpose: Event Themes, Historical Posting (system tools).
//  A module with no endpoint, tabs or screen shows as "Coming soon": Extra
//  Work, Vendor Liability, IT & Office Asset, Travel & Expense and Rental &
//  Utilization. The ERP itself has nothing behind them yet (the web pages are
//  empty or show sample rows).
// ─────────────────────────────────────────────────────────────────────────────
import 'package:flutter/material.dart';
import 'access_control.dart';

/// list: records with search, filters and load-as-you-scroll.
/// report: one answer shown as figures and tables. filtered: the same with
/// date / month / account filters. tabs: several of these side by side
/// ([ErpModule.views]). dpr / native: hand-built screens (module_router.dart).
enum ModuleKind { list, report, dpr, filtered, native, tabs }

/// Filter shown on top of a [ModuleKind.filtered] report.
///   range → from/to dates (defaults to this financial year, or today)
///   asOf  → one "as on" date (defaults to today)
///   month → a month (defaults to this month)
///   year  → a calendar year (defaults to this year)
enum ReportFilter { none, range, asOf, month, year }

/// "Pick a vendor / bank / cost centre first" for ledgers that need one.
class AccountPicker {
  /// What is being picked, e.g. "vendor" (used in "Choose vendor").
  final String label;
  /// List endpoint the choices come from (not project scoped).
  final String endpoint;
  /// Query param the chosen id is sent as.
  final String param;
  final String idKey;
  /// Sent together with the id (General Ledger: account_type=Vendor).
  final Map<String, String> extra;
  const AccountPicker({required this.label, required this.endpoint, required this.param, this.idKey = 'id', this.extra = const {}});
}

class ErpModule {
  /// Unique key — same as the web frontend's permissionKey.
  final String key;

  /// Web permissionKey when it differs from [key] (e.g. Service Order uses
  /// the shared "order" permission).
  final String? permissionKey;
  final String title;
  final IconData icon;

  /// List endpoint (or report endpoint). null → not available on mobile yet.
  final String? endpoint;

  /// Detail endpoint prefix; the record id is appended (`$detail/$id`).
  final String? detail;

  /// Approval history endpoint prefix (`$history/$id`), when the module has one.
  final String? history;

  /// Record field holding the id (defaults to `id`).
  final String idKey;

  final Map<String, String>? params;

  /// Whether the current projectCode is sent as a query parameter.
  final bool projectScoped;

  final ModuleKind kind;

  /// Fields of a list row. Left null, they are detected from the record.
  final String? titleKey, subtitleKey, amountKey, dateKey, statusKey;

  /// Extra short facts under the row, e.g. order number.
  final List<String> metaKeys;

  // ── filtered reports ──
  final ReportFilter filter;
  /// Param names for the dates (range: from/to · asOf and month: dateParam).
  /// A month is sent as YYYY-MM when dateParam is "month", else as the 1st.
  final String fromParam, toParam, dateParam;
  /// Range starts at today instead of the financial year (Day Book).
  final bool rangeDefaultsToday;
  /// The report's own project param ("project_code" for accounting). When
  /// set, the screen offers every project the user may open, and all together.
  final String? projectParam;
  final AccountPicker? picker;

  /// More kinds of account to choose from (General Ledger).
  final List<AccountPicker> morePickers;

  /// Shown to everyone signed in (own work, e.g. My To-Do) — no permission needed.
  final bool alwaysVisible;

  /// Tabs of a [ModuleKind.tabs] module. A tab follows the module's permission.
  final List<ErpModule> views;

  /// A report whose rows the server sends in pages: this many at a time, more
  /// while scrolling. null → everything comes in one answer.
  final int? pageSize;

  /// A tab that shows other people's records: only with the real permission,
  /// even inside an [alwaysVisible] module.
  final bool needsPermission;

  /// One line on index pages (Accounting Dashboard).
  final String? about;

  const ErpModule({
    required this.key,
    this.permissionKey,
    required this.title,
    this.icon = Icons.folder_outlined,
    this.endpoint,
    this.detail,
    this.history,
    this.idKey = 'id',
    this.params,
    this.projectScoped = true,
    this.kind = ModuleKind.list,
    this.titleKey,
    this.subtitleKey,
    this.amountKey,
    this.dateKey,
    this.statusKey,
    this.metaKeys = const [],
    this.filter = ReportFilter.none,
    this.fromParam = 'from_date',
    this.toParam = 'to_date',
    this.dateParam = 'as_of_date',
    this.rangeDefaultsToday = false,
    this.projectParam,
    this.picker,
    this.morePickers = const [],
    this.alwaysVisible = false,
    this.views = const [],
    this.pageSize,
    this.needsPermission = false,
    this.about,
  });

  bool get available => endpoint != null || kind == ModuleKind.native || views.isNotEmpty;

  /// Navbar section this module sits in (settings, master, resources…).
  String? get section => _sectionOf[key];

  AccessLevel get access {
    // shown to people who approve something, in any project
    if (key == 'my_approvals') return ApprovalAccess.inFlow ? AccessLevel.view : AccessLevel.hidden;
    final level = AccessControl.levelFor(key, permissionKey: permissionKey, section: section);
    if (alwaysVisible && level == AccessLevel.hidden && AccessControl.role != Roles.admin2) return AccessLevel.view;
    if (key == 'issue_tracker') return IssueAccess.visible ? AccessLevel.view : AccessLevel.hidden;
    return level;
  }

  /// The real permission, ignoring [alwaysVisible].
  bool get hasPermission => AccessControl.levelFor(key, permissionKey: permissionKey, section: section) != AccessLevel.hidden;

  bool get canView => access != AccessLevel.hidden;
  bool get canEdit => access == AccessLevel.edit;
  bool get canApprove => AccessControl.canApprove(permissionKey ?? key);

  /// Tabs this user may open.
  List<ErpModule> get visibleViews => [for (final v in views) if (!v.needsPermission || v.hasPermission) v];

  /// Every screen with its own endpoint: the module itself, or its tabs.
  List<ErpModule> get leaves => views.isEmpty ? [this] : visibleViews;
}

class ModuleGroup {
  final String title;
  final List<ErpModule> modules;
  const ModuleGroup(this.title, this.modules);
}

class ModuleSection {
  final String key;
  final String title;
  final String shortTitle;
  final IconData icon;
  final List<ModuleGroup> groups;
  const ModuleSection({
    required this.key,
    required this.title,
    required this.shortTitle,
    required this.icon,
    required this.groups,
  });

  List<ErpModule> get modules => [for (final g in groups) ...g.modules];
  List<ErpModule> get visibleModules => modules.where((m) => m.available && m.canView).toList();

  /// In the menu but not built yet.
  List<ErpModule> get comingSoon => modules.where((m) => !m.available && m.canView).toList();
}

// ── Sections ─────────────────────────────────────────────────────────────────

const _approvals = ModuleSection(
  key: 'approvals', title: 'Approvals', shortTitle: 'Approvals', icon: Icons.fact_check_outlined,
  groups: [
    ModuleGroup('Approvals', [
      ErpModule(key: 'my_approvals', title: 'My Approvals', icon: Icons.approval_outlined, kind: ModuleKind.native,
          projectScoped: false, alwaysVisible: true),
    ]),
  ],
);

const _settings = ModuleSection(
  key: 'settings', title: 'Settings', shortTitle: 'Settings', icon: Icons.settings_outlined,
  groups: [
    ModuleGroup('Settings', [
      ErpModule(key: 'company_details', title: 'Company Details', icon: Icons.apartment_outlined,
          endpoint: '/compny/my-companies', detail: '/compny/company', idKey: 'companyId', projectScoped: false,
          titleKey: 'companyName'),
      ErpModule(key: 'user_id_password', title: 'Users', icon: Icons.manage_accounts_outlined, endpoint: '/setting/users',
          detail: '/setting/user', projectScoped: false, titleKey: 'userName', subtitleKey: 'role',
          metaKeys: ['empCode', 'mobile']),
      ErpModule(key: 'project_code', title: 'Project Code', icon: Icons.business_center_outlined,
          endpoint: '/setting/project-list', detail: '/setting/project', projectScoped: false,
          titleKey: 'projectName', subtitleKey: 'clientName', metaKeys: ['projectCode', 'state'], statusKey: 'status'),
      ErpModule(key: 'roles_and_user_assignment', title: 'Roles & Users', icon: Icons.badge_outlined,
          kind: ModuleKind.native, projectScoped: false),
    ]),
  ],
);

const _master = ModuleSection(
  key: 'master', title: 'Master', shortTitle: 'Master', icon: Icons.storage_outlined,
  groups: [
    ModuleGroup('Codes', [
      ErpModule(key: 'ledger_code', title: 'Vendor Code', icon: Icons.storefront_outlined, endpoint: '/master/ledger/list',
          detail: '/master/ledger', idKey: 'ledgerId', projectScoped: false, titleKey: 'ledgerName',
          subtitleKey: 'gstin', metaKeys: ['ledgerCode', 'categoryName'], statusKey: 'status'),
      ErpModule(key: 'item_code', title: 'Item Code', icon: Icons.inventory_2_outlined, endpoint: '/master/item/list',
          detail: '/master/item', projectScoped: false, idKey: 'itemId', titleKey: 'itemName',
          subtitleKey: 'itemCategoryName', metaKeys: ['itemDisplayCode'], statusKey: 'status'),
      ErpModule(key: 'asset_code', title: 'Asset Code', icon: Icons.precision_manufacturing_outlined,
          endpoint: '/master/asset/list', detail: '/master/asset', projectScoped: false, idKey: 'assetId',
          titleKey: 'assetName', subtitleKey: 'assetCategoryName', metaKeys: ['assetDisplayCode'],
          statusKey: 'status'),
      ErpModule(key: 'unit', title: 'Unit', icon: Icons.straighten_outlined, endpoint: '/master/unit/list',
          detail: '/master/unit', projectScoped: false, idKey: 'unitId', titleKey: 'unitName',
          subtitleKey: 'categoryName', metaKeys: ['shortName'], statusKey: 'status'),
      ErpModule(key: 'cost_center_code', title: 'Cost Center', icon: Icons.account_tree_outlined,
          endpoint: '/master/cc-code/list', detail: '/master/cc-code', idKey: 'ccId', projectScoped: false,
          titleKey: 'ccName', subtitleKey: 'ccGroupName', metaKeys: ['ccCode', 'headUnder']),
      ErpModule(key: 'category_group', title: 'Category & Group', icon: Icons.category_outlined, projectScoped: false, kind: ModuleKind.tabs, views: [
          ErpModule(key: 'category_list', title: 'Categories', endpoint: '/master/category/list', idKey: 'categoryId',
          projectScoped: false, titleKey: 'categoryName', metaKeys: ['categoryCode'], statusKey: 'status'),
          ErpModule(key: 'group_list', title: 'Groups', endpoint: '/master/group/list', idKey: 'groupId', projectScoped: false,
          titleKey: 'groupName', subtitleKey: 'headUnder', metaKeys: ['plSection'], statusKey: 'status'),
          ErpModule(key: 'sub_group_list', title: 'Sub Groups', endpoint: '/master/sub-group/list', idKey: 'subGroupId',
          projectScoped: false, titleKey: 'subGroupName', subtitleKey: 'path',
          metaKeys: ['subGroupCode', 'levelLabel'], statusKey: 'status'),
        ]),
      ErpModule(key: 'terms_condition', title: 'Terms & Conditions', icon: Icons.gavel_outlined,
          endpoint: '/master/term/list', detail: '/master/term', idKey: 'termId', projectScoped: false,
          titleKey: 'termType', subtitleKey: 'subModule', metaKeys: ['module']),
      ErpModule(key: 'bank_cash', title: 'Bank & Cash', icon: Icons.account_balance_outlined,
          endpoint: '/master/bank-cash/list', detail: '/master/bank-cash', projectScoped: false,
          titleKey: 'bankName', subtitleKey: 'branchName', metaKeys: ['bankCode', 'type'], statusKey: 'status'),
      ErpModule(key: 'traceability_workbench', title: 'Traceability', icon: Icons.route_outlined, kind: ModuleKind.native,
          projectScoped: false),
    ]),
    ModuleGroup('Contact Diary', [
      ErpModule(key: 'master_contact_dairy_materials', title: 'Materials', icon: Icons.contacts_outlined,
          endpoint: '/master/supplier/list', detail: '/master/supplier', idKey: 'supplierId',
          params: {'supplierType': 'Materials'}, projectScoped: false, titleKey: 'supplierName',
          subtitleKey: 'contactPerson', metaKeys: ['supplierCode', 'mobileNumber'], statusKey: 'status'),
      ErpModule(key: 'master_contact_dairy_work_force', title: 'Work Force', icon: Icons.groups_outlined,
          endpoint: '/master/supplier/list', detail: '/master/supplier', idKey: 'supplierId',
          params: {'supplierType': 'Work_Force'}, projectScoped: false, titleKey: 'supplierName',
          subtitleKey: 'contactPerson', metaKeys: ['supplierCode', 'mobileNumber'], statusKey: 'status'),
      ErpModule(key: 'master_contact_dairy_plant_machinery', title: 'Plant & Machinery', icon: Icons.agriculture_outlined,
          endpoint: '/master/supplier/list', detail: '/master/supplier', idKey: 'supplierId',
          params: {'supplierType': 'Plant_Machinery'}, projectScoped: false, titleKey: 'supplierName',
          subtitleKey: 'contactPerson', metaKeys: ['supplierCode', 'mobileNumber'], statusKey: 'status'),
    ]),
  ],
);

const _resources = ModuleSection(
  key: 'resources', title: 'Resources Management', shortTitle: 'Resources', icon: Icons.inventory_outlined,
  groups: [
    ModuleGroup('Procurement', [
      ErpModule(key: 'indent', title: 'Indent', icon: Icons.list_alt_outlined, endpoint: '/resource/indent/list',
          detail: '/resource/indent', history: '/resource/indent/history', titleKey: 'indentNo',
          subtitleKey: 'indentCategoryName', dateKey: 'indentDate', statusKey: 'indentStatus',
          metaKeys: ['placedBy', 'priority']),
      ErpModule(key: 'enquiry', title: 'Enquiry', icon: Icons.help_center_outlined, endpoint: '/resource/enquiry/list',
          titleKey: 'enquiryNo', subtitleKey: 'enquiryTo', dateKey: 'enquiryDate', statusKey: 'enquiryStatus'),
      ErpModule(key: 'order', title: 'Material Order', icon: Icons.shopping_cart_outlined,
          endpoint: '/resource/order/list', detail: '/resource/order/details', history: '/resource/order/history',
          titleKey: 'orderNo', subtitleKey: 'partyName', amountKey: 'totalAmount', dateKey: 'orderDate',
          statusKey: 'status'),
      ErpModule(key: 'service_order', permissionKey: 'order', title: 'Service Order', icon: Icons.handyman_outlined,
          endpoint: '/resource/pw-order/list', detail: '/resource/pw-order/details',
          history: '/resource/pw-order/history', titleKey: 'orderNo', subtitleKey: 'partyName',
          amountKey: 'totalAmount', dateKey: 'orderDate', statusKey: 'status'),
    ]),
    ModuleGroup('Materials', [
      ErpModule(key: 'goods_received_note', title: 'GRN', icon: Icons.move_to_inbox_outlined,
          endpoint: '/resource/grn/list', detail: '/resource/grn/details', history: '/resource/grn/history',
          titleKey: 'grnNo', subtitleKey: 'partyName', dateKey: 'grnDate', statusKey: 'workflowStatus',
          metaKeys: ['orderNo', 'itemCategory']),
      ErpModule(key: 'goods_issue_note', title: 'GIN', icon: Icons.outbox_outlined, endpoint: '/resource/gin/list',
          detail: '/resource/gin/details', history: '/resource/gin/history', titleKey: 'ginNo',
          subtitleKey: 'partyName', dateKey: 'ginDate', statusKey: 'workflowStatus',
          metaKeys: ['orderNo', 'issueCategory']),
      ErpModule(key: 'stock_report', title: 'Inventory', icon: Icons.warehouse_outlined, kind: ModuleKind.native),
    ]),
    ModuleGroup('Manpower', [
      ErpModule(key: 'dlr', title: 'DLR', icon: Icons.assignment_ind_outlined, endpoint: '/resource/dlr/list',
          detail: '/resource/dlr/details', history: '/resource/dlr/history', titleKey: 'dlrNo',
          subtitleKey: 'supplierName', dateKey: 'dlrDate', statusKey: 'workflowStatus', metaKeys: ['reportBy']),
      ErpModule(key: 'labour_id', title: 'Labour ID', icon: Icons.badge_outlined, endpoint: '/resource/manpower/list',
          detail: '/resource/manpower', titleKey: 'fullName', subtitleKey: 'vendorName',
          metaKeys: ['manId', 'categoryDisplay'], statusKey: 'status'),
    ]),
    ModuleGroup('Plant & Machinery', [
      ErpModule(key: 'pm_inventory', title: 'P&M Inventory', icon: Icons.construction_outlined, kind: ModuleKind.tabs, views: [
          ErpModule(key: 'pm_machines', title: 'Machines', endpoint: '/resource/machinery/pm-id/list',
          detail: '/resource/machinery/pm-id', titleKey: 'machineName', subtitleKey: 'machineryType',
          metaKeys: ['machineId', 'registrationNumber']),
          ErpModule(key: 'pm_service_history', title: 'Service History', endpoint: '/resource/machinery/service-history/list',
          detail: '/resource/machinery/service-history', titleKey: 'pmName', subtitleKey: 'serviceType',
          amountKey: 'billAmount', dateKey: 'serviceDate', metaKeys: ['pmUid'], statusKey: 'status'),
          ErpModule(key: 'pm_service_schedule', title: 'Service Schedule',
          endpoint: '/resource/machinery/service-schedule/list', detail: '/resource/machinery/service-schedule',
          titleKey: 'pmName', subtitleKey: 'serviceType', amountKey: 'expectedExpenses', dateKey: 'serviceDate',
          metaKeys: ['pmUid', 'responsiblePerson'], statusKey: 'status'),
        ]),
      ErpModule(key: 'log_sheet', title: 'Log Sheet', icon: Icons.menu_book_outlined, kind: ModuleKind.tabs, views: [
          ErpModule(key: 'log_book', title: 'Log Book', endpoint: '/resource/machinery/log-book/list',
          detail: '/resource/machinery/log-book/details', history: '/resource/machinery/log-book/history',
          titleKey: 'logBookNo', subtitleKey: 'machineryName', dateKey: 'createDate', statusKey: 'workflowStatus',
          metaKeys: ['partyName']),
          ErpModule(key: 'log_entry', title: 'Log Entries', endpoint: '/resource/machinery/log-entry/list',
          detail: '/resource/machinery/log-entry/details', history: '/resource/machinery/log-entry/history',
          titleKey: 'logUid', subtitleKey: 'machineryName', dateKey: 'runningDate', statusKey: 'workflowStatus',
          metaKeys: ['runningStartTime', 'runningFinishTime']),
        ]),
      ErpModule(key: 'batching_plant', title: 'Batching Plant', icon: Icons.factory_outlined,
          endpoint: '/resource/batching/list', detail: '/resource/batching/details',
          history: '/resource/batching/history', titleKey: 'despatchNo', subtitleKey: 'vendorName',
          dateKey: 'productionDate', statusKey: 'workflowStatus', metaKeys: ['grade', 'volumeOfConcrete']),
    ]),
    ModuleGroup('Service', [
      ErpModule(key: 'service_received_note', title: 'SRN', icon: Icons.task_alt_outlined, endpoint: '/resource/srn/list',
          detail: '/resource/srn/details', history: '/resource/srn/history', titleKey: 'srnNo',
          subtitleKey: 'partyName', dateKey: 'srnDate', statusKey: 'workflowStatus',
          metaKeys: ['orderNo', 'itemCategory']),
    ]),
    ModuleGroup('Sub Contractor Billing', [
      ErpModule(key: 'bill_receive_register', title: 'Bill Receive Register', icon: Icons.receipt_long_outlined,
          endpoint: '/billing/brr/list', detail: '/billing/brr/details', history: '/billing/brr/history',
          titleKey: 'brrNo', subtitleKey: 'partyName', amountKey: 'totalAmount', dateKey: 'brrDate',
          statusKey: 'workflowStatus', metaKeys: ['orderNo']),
      ErpModule(key: 'payment_request', title: 'Payment Request', icon: Icons.request_quote_outlined,
          endpoint: '/billing/payment-request/list', detail: '/billing/payment-request/details',
          history: '/billing/payment-request/history', titleKey: 'prNo', subtitleKey: 'partyName',
          amountKey: 'requestedAmount', dateKey: 'prDate', statusKey: 'workflowStatus', metaKeys: ['sourceNo']),
    ]),
    ModuleGroup('Contact Diary', [
      ErpModule(key: 'contact_dairy_materials', title: 'Materials', icon: Icons.contacts_outlined,
          endpoint: '/master/supplier/list', detail: '/master/supplier', idKey: 'supplierId',
          params: {'supplierType': 'Materials'}, projectScoped: false, titleKey: 'supplierName',
          subtitleKey: 'contactPerson', metaKeys: ['supplierCode', 'mobileNumber'], statusKey: 'status'),
      ErpModule(key: 'contact_dairy_work_force', title: 'Work Force', icon: Icons.groups_outlined,
          endpoint: '/master/supplier/list', detail: '/master/supplier', idKey: 'supplierId',
          params: {'supplierType': 'Work_Force'}, projectScoped: false, titleKey: 'supplierName',
          subtitleKey: 'contactPerson', metaKeys: ['supplierCode', 'mobileNumber'], statusKey: 'status'),
      ErpModule(key: 'contact_dairy_plant_machinery', title: 'Plant & Machinery', icon: Icons.agriculture_outlined,
          endpoint: '/master/supplier/list', detail: '/master/supplier', idKey: 'supplierId',
          params: {'supplierType': 'Plant_Machinery'}, projectScoped: false, titleKey: 'supplierName',
          subtitleKey: 'contactPerson', metaKeys: ['supplierCode', 'mobileNumber'], statusKey: 'status'),
      ErpModule(key: 'hr_gang_tracker', title: 'Gang Tracker', icon: Icons.engineering_outlined, projectScoped: false, kind: ModuleKind.tabs, views: [
          ErpModule(key: 'gang_members', title: 'Members', endpoint: '/hr/gang-tracker', detail: '/hr/gang-tracker',
          projectScoped: false, titleKey: 'name', subtitleKey: 'skill', dateKey: 'followup', statusKey: 'status',
          metaKeys: ['site', 'mobile']),
          ErpModule(key: 'gang_mobilization', title: 'Mobilization', endpoint: '/hr/gang-tracker/mobilization',
          projectScoped: false, titleKey: 'gangLeader', subtitleKey: 'contractor', dateKey: 'plannedReportDate',
          statusKey: 'status', metaKeys: ['site', 'trade']),
          ErpModule(key: 'gang_gangs', title: 'Gangs', endpoint: '/hr/gang-tracker/gangs', projectScoped: false,
          titleKey: 'leaderName', subtitleKey: 'contractor', metaKeys: ['code', 'trade']),
        ]),
    ]),
  ],
);

const _project = ModuleSection(
  key: 'project', title: 'Project Management', shortTitle: 'Projects', icon: Icons.work_outline,
  groups: [
    ModuleGroup('Contracts', [
      ErpModule(key: 'sale_order', title: 'Sale Order', icon: Icons.description_outlined,
          endpoint: '/project-mgmt/og-sale-order/list', detail: '/project-mgmt/og-sale-order',
          history: '/project-mgmt/og-sale-order/history', titleKey: 'orderNo', subtitleKey: 'orderTitle',
          amountKey: 'totalAmount', dateKey: 'ogSaleOrderDate', statusKey: 'workflowStatus', metaKeys: ['debtorName']),
      ErpModule(key: 'budget_master', title: 'Budget Master', icon: Icons.savings_outlined,
          endpoint: '/project-mgmt/contract/budget/list', detail: '/project-mgmt/contract/budget',
          history: '/project-mgmt/contract/budget/history', titleKey: 'budgetNo', subtitleKey: 'saleOrderTitle',
          amountKey: 'grandTotal', dateKey: 'budgetDate', statusKey: 'workflowStatus', metaKeys: ['saleOrderNo']),
      ErpModule(key: 'extra_work', title: 'Extra Work', icon: Icons.add_task_outlined),
    ]),
    ModuleGroup('Planning', [
      ErpModule(key: 'l1_schedule', title: 'L1 Schedule', icon: Icons.calendar_month_outlined,
          endpoint: '/project-mgmt/planning/l1/list', detail: '/project-mgmt/planning/l1',
          history: '/project-mgmt/planning/l1/history', titleKey: 'l1No', subtitleKey: 'title', dateKey: 'startDate',
          statusKey: 'workflowStatus', metaKeys: ['saleOrderNo']),
      ErpModule(key: 'monthly_planning', title: 'Monthly Planning', icon: Icons.event_note_outlined,
          endpoint: '/project-mgmt/planning/monthly/list', detail: '/project-mgmt/planning/monthly',
          history: '/project-mgmt/planning/monthly/history', titleKey: 'monthlyNo', subtitleKey: 'monthLabel',
          statusKey: 'workflowStatus', metaKeys: ['createdBy']),
      ErpModule(key: 'micro_planning', title: 'Micro Planning', icon: Icons.view_timeline_outlined, kind: ModuleKind.native),
      ErpModule(key: 'promise_schedule', title: 'Promise Schedule', icon: Icons.handshake_outlined,
          endpoint: '/project-mgmt/planning/promise/list', detail: '/project-mgmt/planning/promise',
          titleKey: 'title', subtitleKey: 'milestoneNo', dateKey: 'promisedDate', statusKey: 'state'),
    ]),
    ModuleGroup('Progress', [
      ErpModule(key: 'daily_progress_report', title: 'Daily Progress', icon: Icons.photo_camera_outlined,
          endpoint: '/project-mgmt/dpr/list', kind: ModuleKind.dpr),
      ErpModule(key: 'job_achievement', title: 'Job Achievement', icon: Icons.emoji_events_outlined, kind: ModuleKind.native),
    ]),
    ModuleGroup('Register', [
      ErpModule(key: 'drawing_register', title: 'Drawing Register', icon: Icons.architecture_outlined,
          endpoint: '/project-mgmt/register/drawing-register/list',
          detail: '/project-mgmt/register/drawing-register/details',
          history: '/project-mgmt/register/drawing-register/history', titleKey: 'drawingNo',
          subtitleKey: 'drawingTitle', dateKey: 'receivedDate', statusKey: 'workflowStatus', metaKeys: ['revision']),
      ErpModule(key: 'bbs_register', title: 'BBS Register', icon: Icons.grid_on_outlined,
          endpoint: '/project-mgmt/register/bbs-register/list',
          detail: '/project-mgmt/register/bbs-register/details',
          history: '/project-mgmt/register/bbs-register/history', titleKey: 'bbsNo', subtitleKey: 'bbsTitle',
          dateKey: 'receivedDate', statusKey: 'workflowStatus', metaKeys: ['revision']),
      ErpModule(key: 'concrete_register', title: 'Concrete Register', icon: Icons.foundation_outlined,
          endpoint: '/project-mgmt/register/concrete-registry/list',
          history: '/project-mgmt/register/concrete-registry/history', titleKey: 'requisitionNo',
          subtitleKey: 'projectSubLocation', dateKey: 'pouringDate', statusKey: 'workflowStatus',
          metaKeys: ['gradeConcrete', 'concreteVolume']),
      ErpModule(key: 'hindrance_register', title: 'Hindrance Register', icon: Icons.report_problem_outlined,
          endpoint: '/project-mgmt/register/hindrance-register/list',
          detail: '/project-mgmt/register/hindrance-register/details',
          history: '/project-mgmt/register/hindrance-register/history', titleKey: 'hindranceNo',
          subtitleKey: 'titleOfHindrance', amountKey: 'totalEffectedAmount', dateKey: 'hindranceDate',
          statusKey: 'workflowStatus'),
    ]),
    ModuleGroup('Customer Billing', [
      ErpModule(key: 'sale_claim_bill', title: 'Sale Bill - Claim', icon: Icons.receipt_outlined,
          endpoint: '/project-mgmt/billing/list', detail: '/project-mgmt/billing',
          history: '/project-mgmt/billing/history', params: {'mode': 'sale_claim_bill'}, statusKey: 'workflowStatus',
          titleKey: 'billingNo', subtitleKey: 'ogSaleOrderNo', amountKey: 'thisBillClaim', dateKey: 'billingDate',
          metaKeys: ['jobLocation']),
      ErpModule(key: 'sale_certified_bill', title: 'Sale Bill - Certified', icon: Icons.verified_outlined,
          endpoint: '/project-mgmt/billing/list', detail: '/project-mgmt/billing',
          history: '/project-mgmt/billing/history', params: {'mode': 'sale_certified_bill'},
          statusKey: 'workflowStatus', titleKey: 'billingNo', subtitleKey: 'ogSaleOrderNo',
          amountKey: 'thisBillClaim', dateKey: 'billingDate', metaKeys: ['jobLocation']),
      ErpModule(key: 'uncertified_statement', title: 'Uncertified Statement', icon: Icons.pending_actions_outlined,
          endpoint: '/project-mgmt/uncertain-allocation/list', detail: '/project-mgmt/uncertain-allocation',
          history: '/project-mgmt/uncertain-allocation/history', titleKey: 'uaNo', subtitleKey: 'remarks',
          amountKey: 'totalDifference', dateKey: 'uaDate', statusKey: 'workflowStatus'),
    ]),
  ],
);

const _asset = ModuleSection(
  key: 'asset', title: 'Asset Management', shortTitle: 'Assets', icon: Icons.widgets_outlined,
  groups: [
    ModuleGroup('Overview', [
      ErpModule(key: 'am_dashboard', permissionKey: 'am_asset_register', title: 'Asset Dashboard',
          icon: Icons.space_dashboard_outlined, kind: ModuleKind.native),
      ErpModule(key: 'am_asset_reports_org', title: 'Company Assets', icon: Icons.domain_outlined, kind: ModuleKind.native,
          projectScoped: false),
      ErpModule(key: 'am_reports', permissionKey: 'am_asset_register', title: 'Asset Reports', icon: Icons.summarize_outlined, kind: ModuleKind.tabs, views: [
          ErpModule(key: 'am_rep_holdings', permissionKey: 'am_asset_register', title: 'Holdings',
          endpoint: '/asset-management/reports/holdings', kind: ModuleKind.filtered, filter: ReportFilter.asOf,
          dateParam: 'asOf'),
          ErpModule(key: 'am_rep_movements', permissionKey: 'am_asset_register', title: 'Movements',
          endpoint: '/asset-management/ledger', titleKey: 'txnLabel', subtitleKey: 'remarks', dateKey: 'txnDate',
          metaKeys: ['refNo', 'unitTag']),
          ErpModule(key: 'am_rep_outstanding', permissionKey: 'am_asset_register', title: 'Outstanding',
          endpoint: '/asset-management/reports/outstanding', kind: ModuleKind.report),
          ErpModule(key: 'am_rep_maintenance', permissionKey: 'am_asset_register', title: 'Maintenance',
          endpoint: '/asset-management/reports/maintenance', kind: ModuleKind.filtered, filter: ReportFilter.range,
          fromParam: 'from', toParam: 'to'),
          ErpModule(key: 'am_rep_disposals', permissionKey: 'am_asset_register', title: 'Disposals',
          endpoint: '/asset-management/reports/disposals', kind: ModuleKind.filtered, filter: ReportFilter.range,
          fromParam: 'from', toParam: 'to'),
        ]),
    ]),
    ModuleGroup('Register', [
      ErpModule(key: 'am_asset_register', title: 'Asset Register', icon: Icons.inventory_outlined, kind: ModuleKind.tabs, views: [
          ErpModule(key: 'am_reg_assets', title: 'Assets', endpoint: '/asset-management/register', idKey: 'assetCode',
          titleKey: 'assetName', subtitleKey: 'categoryName', metaKeys: ['assetDisplayCode', 'trackingMode']),
          ErpModule(key: 'am_reg_batches', title: 'Batches', endpoint: '/asset-management/batches',
          detail: '/asset-management/batches', titleKey: 'batchNo', subtitleKey: 'assetName', dateKey: 'receiptDate',
          metaKeys: ['sourceNo', 'vendorName']),
          ErpModule(key: 'am_reg_units', title: 'Units', endpoint: '/asset-management/units',
          detail: '/asset-management/units', titleKey: 'unitTag', subtitleKey: 'assetName',
          metaKeys: ['assetCode', 'serialNo', 'custodianName'], statusKey: 'condition'),
        ]),
      ErpModule(key: 'am_opening_registration', title: 'Opening Registration', icon: Icons.app_registration_outlined,
          endpoint: '/asset-management/opening/list', detail: '/asset-management/opening',
          history: '/asset-management/opening/history', titleKey: 'regNo', subtitleKey: 'remarks',
          dateKey: 'regDate', statusKey: 'workflowStatus', metaKeys: ['createdBy']),
      ErpModule(key: 'am_tag_units', title: 'Tag Units', icon: Icons.sell_outlined, kind: ModuleKind.tabs, views: [
          ErpModule(key: 'am_untagged', permissionKey: 'am_tag_units', title: 'To Tag', endpoint: '/asset-management/units',
          detail: '/asset-management/units', params: {'tagged': '0'}, titleKey: 'assetName', subtitleKey: 'batchNo',
          metaKeys: ['bucket']),
          ErpModule(key: 'am_tagged', permissionKey: 'am_tag_units', title: 'Tagged', endpoint: '/asset-management/units',
          detail: '/asset-management/units', params: {'tagged': '1'}, titleKey: 'unitTag', subtitleKey: 'assetName',
          metaKeys: ['assetCode', 'serialNo', 'custodianName']),
        ]),
    ]),
    ModuleGroup('Loans', [
      ErpModule(key: 'am_asset_loans', permissionKey: 'am_asset_receipt', title: 'Asset Loans', icon: Icons.swap_horizontal_circle_outlined, kind: ModuleKind.tabs, views: [
          ErpModule(key: 'am_loans_lent', permissionKey: 'am_asset_receipt', title: 'Lent Out',
          endpoint: '/asset-management/loans', detail: '/asset-management/loans', params: {'role': 'lender'},
          titleKey: 'loanNo', subtitleKey: 'borrowerProjectCode', dateKey: 'issueDate', statusKey: 'status',
          metaKeys: ['ginNo']),
          ErpModule(key: 'am_loans_borrowed', permissionKey: 'am_asset_receipt', title: 'Borrowed',
          endpoint: '/asset-management/loans', detail: '/asset-management/loans', params: {'role': 'borrower'},
          titleKey: 'loanNo', subtitleKey: 'lenderProjectCode', dateKey: 'issueDate', statusKey: 'status',
          metaKeys: ['ginNo']),
        ]),
      ErpModule(key: 'am_asset_receipt', title: 'Asset Receipts', icon: Icons.call_received_outlined,
          endpoint: '/asset-management/receipts/pending', idKey: 'docId', titleKey: 'docNo',
          subtitleKey: 'fromProject', dateKey: 'date', metaKeys: ['loanNo']),
      ErpModule(key: 'am_loan_return', title: 'Loan Returns', icon: Icons.assignment_return_outlined,
          endpoint: '/asset-management/loan-returns/list', detail: '/asset-management/loan-returns',
          history: '/asset-management/loan-returns/history', titleKey: 'returnNo', subtitleKey: 'loanNo',
          dateKey: 'returnDate', statusKey: 'workflowStatus', metaKeys: ['lenderProjectCode']),
      ErpModule(key: 'am_loan_incident', title: 'Loan Incidents', icon: Icons.report_outlined,
          endpoint: '/asset-management/loan-incidents/list', detail: '/asset-management/loan-incidents',
          history: '/asset-management/loan-incidents/history', titleKey: 'incidentNo', subtitleKey: 'assetName',
          dateKey: 'incidentDate', statusKey: 'workflowStatus', metaKeys: ['loanNo', 'kind']),
    ]),
    ModuleGroup('Usage & Upkeep', [
      ErpModule(key: 'am_daily_issue_return', title: 'Custody', icon: Icons.sync_alt_outlined,
          endpoint: '/asset-management/custody', detail: '/asset-management/custody', titleKey: 'custodyNo',
          subtitleKey: 'custodianName', dateKey: 'issueDate', statusKey: 'status', metaKeys: ['purpose']),
      ErpModule(key: 'am_maintenance_repair', title: 'Maintenance', icon: Icons.build_outlined,
          endpoint: '/asset-management/maintenance', detail: '/asset-management/maintenance', titleKey: 'maintNo',
          subtitleKey: 'assetName', amountKey: 'cost', dateKey: 'startDate', statusKey: 'status',
          metaKeys: ['maintType']),
      ErpModule(key: 'am_rental_utilization', title: 'Rental & Utilization', icon: Icons.timelapse_outlined),
      ErpModule(key: 'am_depreciation_disposal', title: 'Asset Disposal', icon: Icons.trending_down_outlined,
          endpoint: '/asset-management/disposals/list', detail: '/asset-management/disposals',
          history: '/asset-management/disposals/history', titleKey: 'disposalNo', subtitleKey: 'buyerName',
          amountKey: 'totalValue', dateKey: 'disposalDate', statusKey: 'workflowStatus', metaKeys: ['disposalType']),
    ]),
  ],
);

const _logistics = ModuleSection(
  key: 'logistics', title: 'Logistics', shortTitle: 'Logistics', icon: Icons.local_shipping_outlined,
  groups: [
    ModuleGroup('Logistics', [
      ErpModule(key: 'transit_request', title: 'Transit Request', icon: Icons.alt_route_outlined,
          endpoint: '/logistics/transit-request/list', detail: '/logistics/transit-request/detail',
          history: '/logistics/transit-request/history', titleKey: 'trNo', subtitleKey: 'destinationLocation',
          dateKey: 'requestDate', statusKey: 'workflowStatus', metaKeys: ['orderNo', 'priority']),
      ErpModule(key: 'delivery_challan', title: 'Delivery Challan', icon: Icons.local_shipping_outlined,
          endpoint: '/resource/dc/list', detail: '/resource/dc/detail', history: '/resource/dc/history',
          titleKey: 'dcNo', subtitleKey: 'consigneeName', dateKey: 'challanDate', statusKey: 'workflowStatus',
          metaKeys: ['orderNo', 'transitStatus']),
      ErpModule(key: 'logistics_bill_register', title: 'Bill Register', icon: Icons.receipt_long_outlined,
          endpoint: '/logistics/bill-register/list', detail: '/logistics/bill-register/detail',
          history: '/logistics/bill-register/history', titleKey: 'lbNo', subtitleKey: 'vendorName',
          amountKey: 'netPayable', dateKey: 'billDate', statusKey: 'workflowStatus',
          metaKeys: ['vendorInvoiceNo', 'paymentStatus']),
    ]),
  ],
);

const _finance = ModuleSection(
  key: 'finance', title: 'Finance Management', shortTitle: 'Finance', icon: Icons.account_balance_wallet_outlined,
  groups: [
    ModuleGroup('Accounts', [
      ErpModule(key: 'sale', title: 'Sale', icon: Icons.point_of_sale_outlined, endpoint: '/finance/sale-bill/list',
          detail: '/finance/sale-bill', history: '/finance/sale-bill/history', titleKey: 'saleBillNo',
          subtitleKey: 'saleOrderNo', amountKey: 'totalInvoiceAmount', dateKey: 'invoiceDate',
          statusKey: 'workflowStatus', metaKeys: ['certifiedBillNo']),
      ErpModule(key: 'purchases', title: 'Purchases', icon: Icons.shopping_bag_outlined,
          endpoint: '/finance/purchase-bill/list', detail: '/finance/purchase-bill',
          history: '/finance/purchase-bill/history', titleKey: 'purchaseBillNo', subtitleKey: 'vendorName',
          amountKey: 'totalInvoiceAmount', dateKey: 'processingDate', statusKey: 'workflowStatus',
          metaKeys: ['vendorBillNo']),
      ErpModule(key: 'receipt', title: 'Receipt', icon: Icons.call_received_outlined, kind: ModuleKind.tabs, views: [
          ErpModule(key: 'receipt_list', permissionKey: 'receipt', title: 'Receipts', endpoint: '/finance/sale-receipt/list',
          detail: '/finance/sale-receipt', titleKey: 'receiptNo', subtitleKey: 'paymentMode',
          amountKey: 'totalAmount', dateKey: 'entryDate', metaKeys: ['utrVoucherNo']),
          ErpModule(key: 'receipt_billing', permissionKey: 'receipt', title: 'Billing',
          endpoint: '/finance/sale-receipt-billing/list-by-project', detail: '/finance/sale-receipt-billing',
          history: '/finance/sale-receipt-billing/history', titleKey: 'srbNo', subtitleKey: 'certifiedBillNo',
          amountKey: 'totalInvoiceAmount', dateKey: 'createdAt', statusKey: 'workflowStatus'),
        ]),
      ErpModule(key: 'payment', title: 'Payment', icon: Icons.call_made_outlined, kind: ModuleKind.tabs, views: [
          ErpModule(key: 'payment_list', permissionKey: 'payment', title: 'Payments', endpoint: '/finance/bill-payment/list',
          detail: '/finance/bill-payment', history: '/finance/bill-payment/history', titleKey: 'receiptNo',
          subtitleKey: 'vendorName', amountKey: 'totalInvoiceAmount', dateKey: 'paymentDate',
          statusKey: 'workflowStatus', metaKeys: ['paymentMode', 'utrVoucherNo']),
          ErpModule(key: 'advance_register', permissionKey: 'payment', title: 'Advance Register',
          endpoint: '/finance/advance-adjustment/register', kind: ModuleKind.report),
        ]),
      ErpModule(key: 'contra', title: 'Contra', icon: Icons.swap_horiz_outlined, endpoint: '/finance/contra-entry/list',
          detail: '/finance/contra-entry', history: '/finance/contra-entry/history', titleKey: 'voucherNo',
          subtitleKey: 'creditTo', amountKey: 'amount', dateKey: 'entryDate', statusKey: 'workflowStatus'),
      ErpModule(key: 'debit_note', title: 'Debit Note', icon: Icons.remove_circle_outline_outlined,
          endpoint: '/finance/debit-note/list', detail: '/finance/debit-note',
          history: '/finance/debit-note/history', titleKey: 'debitNoteNo', subtitleKey: 'vendorName',
          amountKey: 'totalAmount', dateKey: 'entryDate', statusKey: 'workflowStatus', metaKeys: ['billNumber']),
      ErpModule(key: 'credit_note', title: 'Credit Note', icon: Icons.add_circle_outline_outlined,
          endpoint: '/finance/credit-note/list', detail: '/finance/credit-note',
          history: '/finance/credit-note/history', titleKey: 'creditNoteNo', subtitleKey: 'vendorName',
          amountKey: 'totalAmount', dateKey: 'entryDate', statusKey: 'workflowStatus', metaKeys: ['saleBillNo']),
      ErpModule(key: 'journal', title: 'Journal', icon: Icons.auto_stories_outlined, kind: ModuleKind.tabs, views: [
          ErpModule(key: 'journal_entry', permissionKey: 'journal', title: 'Journal', endpoint: '/finance/journal-entry/list',
          detail: '/finance/journal-entry', history: '/finance/journal-entry/history', titleKey: 'voucherNo',
          subtitleKey: 'crName', amountKey: 'totalDebit', dateKey: 'entryDate', statusKey: 'workflowStatus',
          metaKeys: ['entryMode']),
          ErpModule(key: 'journal_voucher', permissionKey: 'journal', title: 'Vouchering',
          endpoint: '/finance/journal-entry/journal-voucher/list', detail: '/finance/journal-entry/journal-voucher',
          history: '/finance/journal-entry/journal-voucher/history', titleKey: 'voucherNo',
          subtitleKey: 'fundSource', amountKey: 'totalAmount', dateKey: 'voucherDate', statusKey: 'workflowStatus'),
        ]),
      ErpModule(key: 'petty_cash', title: 'Petty Cash', icon: Icons.wallet_outlined, kind: ModuleKind.tabs, views: [
          ErpModule(key: 'petty_cash_ledger', permissionKey: 'petty_cash', title: 'Ledger',
          endpoint: '/finance/petty-cash/ledger/account-ledger', kind: ModuleKind.filtered,
          filter: ReportFilter.range, fromParam: 'fromDate', toParam: 'toDate', pageSize: 100),
          ErpModule(key: 'petty_cash_docket', permissionKey: 'petty_cash', title: 'Expense Dockets',
          endpoint: '/finance/petty-cash/docket-voucher/list', detail: '/finance/petty-cash/docket-voucher',
          history: '/finance/petty-cash/docket-voucher/history', titleKey: 'voucherNo', subtitleKey: 'ccNames',
          amountKey: 'totalAmount', dateKey: 'voucherDate', statusKey: 'workflowStatus', metaKeys: ['expensesBy']),
          ErpModule(key: 'petty_cash_budget', permissionKey: 'petty_cash', title: 'Budgets',
          endpoint: '/finance/petty-cash/budget/list', detail: '/finance/petty-cash/budget',
          history: '/finance/petty-cash/budget/history', titleKey: 'budgetNo', subtitleKey: 'budgetFrequency',
          amountKey: 'totalBudgetAmount', dateKey: 'budgetDate', statusKey: 'workflowStatus'),
        ]),
      ErpModule(key: 'bank_statement', title: 'Bank Statements', icon: Icons.account_balance_outlined,
          endpoint: '/finance/bank-statement/transactions', projectScoped: false, kind: ModuleKind.filtered,
          filter: ReportFilter.range, fromParam: 'fromDate', toParam: 'toDate', projectParam: 'site', pageSize: 100),
      ErpModule(key: 'bank_payout', title: 'Bank Payouts', icon: Icons.payments_outlined,
          endpoint: '/finance/bank-api/payouts', detail: '/finance/bank-api/payouts', projectScoped: false,
          titleKey: 'payeeName', subtitleKey: 'statusLabel', amountKey: 'amount', dateKey: 'releasedAt',
          statusKey: 'status', metaKeys: ['receiptNo', 'utr']),
      ErpModule(key: 'fund_head', title: 'Fund Heads', icon: Icons.savings_outlined, kind: ModuleKind.tabs, views: [
          ErpModule(key: 'fund_head_tree', permissionKey: 'fund_head', title: 'Balances', endpoint: '/finance/fund-head/tree',
          projectScoped: false, kind: ModuleKind.filtered, params: {'includeShared': 'true'},
          projectParam: 'projectCode',
          picker: AccountPicker(label: 'bank account', endpoint: '/master/bank-cash/list', param: 'bankCashId', idKey: 'id')),
          ErpModule(key: 'fund_head_transfer', permissionKey: 'fund_head', title: 'Transfers',
          endpoint: '/finance/fund-head/transfer/list', detail: '/finance/fund-head/transfer',
          titleKey: 'transferNo', subtitleKey: 'toHead', amountKey: 'amount', dateKey: 'transferDate',
          statusKey: 'workflowStatus', metaKeys: ['fromHead']),
        ]),
      ErpModule(key: 'cash_flow', title: 'Cash Flow', icon: Icons.waves_outlined, endpoint: '/finance/cash-flow',
          projectScoped: false, kind: ModuleKind.filtered, filter: ReportFilter.month, dateParam: 'month',
          projectParam: 'projectCode'),
      ErpModule(key: 'ledger_view', title: 'Ledger View', icon: Icons.menu_book_outlined, endpoint: '/finance/my-ledger',
          projectScoped: false, kind: ModuleKind.filtered, filter: ReportFilter.range, fromParam: 'fromDate',
          toParam: 'toDate', projectParam: 'projectCode'),
    ]),
    ModuleGroup('Finance', [
      ErpModule(key: 'profit_loss', title: 'Profit & Loss', icon: Icons.insights_outlined,
          endpoint: '/finance/profit-loss', projectScoped: false, kind: ModuleKind.filtered,
          filter: ReportFilter.range, fromParam: 'fromDate', toParam: 'toDate', projectParam: 'projectCode'),
      ErpModule(key: 'balance_sheet', title: 'Balance Sheet', icon: Icons.balance_outlined,
          endpoint: '/finance/balance-sheet', projectScoped: false, kind: ModuleKind.filtered,
          filter: ReportFilter.range, fromParam: 'fromDate', toParam: 'toDate', projectParam: 'projectCode'),
      ErpModule(key: 'gst_reconciliation', title: 'GST Reconciliation', icon: Icons.percent_outlined, projectScoped: false, kind: ModuleKind.tabs, views: [
          ErpModule(key: 'gst_input', permissionKey: 'gst_reconciliation', title: 'Input GST',
          endpoint: '$_acc/gst-reconciliation', projectScoped: false, kind: ModuleKind.filtered,
          filter: ReportFilter.range, projectParam: 'project_code', params: {'dr_cr': 'Dr'}),
          ErpModule(key: 'gst_output', permissionKey: 'gst_reconciliation', title: 'Output GST',
          endpoint: '$_acc/gst-reconciliation', projectScoped: false, kind: ModuleKind.filtered,
          filter: ReportFilter.range, projectParam: 'project_code', params: {'dr_cr': 'Cr'}),
        ]),
      ErpModule(key: 'vendor_liability', title: 'Vendor Liability', icon: Icons.assignment_late_outlined),
    ]),
    ModuleGroup('Central Accounting', [
      ErpModule(key: 'accounting_dashboard', title: 'Accounting Dashboard', icon: Icons.space_dashboard_outlined,
          kind: ModuleKind.native, projectScoped: false),
      ErpModule(key: 'accounting_ledger', title: 'General Ledger', icon: Icons.import_contacts_outlined,
          endpoint: '$_acc/ledger', projectScoped: false, kind: ModuleKind.filtered, projectParam: 'project_code',
          about: 'Account-wise ledger with running balance',
          picker: AccountPicker(label: 'cost centre', endpoint: '/master/cc-code/list', param: 'account_id', idKey: 'ccId', extra: {'account_type': 'CC'}),
          morePickers: [AccountPicker(label: 'vendor', endpoint: '/master/ledger/list', param: 'account_id', idKey: 'ledgerId', extra: {'account_type': 'Vendor'}), AccountPicker(label: 'bank / cash account', endpoint: '/master/bank-cash/list', param: 'account_id', idKey: 'id', extra: {'account_type': 'BankCash'})],
          filter: ReportFilter.range),
      ErpModule(key: 'accounting_trial_balance', title: 'Trial Balance', icon: Icons.balance_outlined,
          endpoint: '$_acc/trial-balance', projectScoped: false, kind: ModuleKind.filtered,
          projectParam: 'project_code', about: 'Debit and credit totals by account', filter: ReportFilter.range),
      ErpModule(key: 'accounting_profit_loss', title: 'P&L (Central)', icon: Icons.insights_outlined,
          endpoint: '$_acc/profit-loss', projectScoped: false, kind: ModuleKind.filtered,
          projectParam: 'project_code', about: 'Revenue against expenses', filter: ReportFilter.range),
      ErpModule(key: 'accounting_balance_sheet', title: 'Balance Sheet (Central)',
          icon: Icons.account_balance_wallet_outlined, endpoint: '$_acc/balance-sheet', projectScoped: false,
          kind: ModuleKind.filtered, projectParam: 'project_code', about: 'Assets, liabilities and equity',
          filter: ReportFilter.asOf),
      ErpModule(key: 'accounting_vendor_ledger', title: 'Vendor Ledger', icon: Icons.storefront_outlined,
          endpoint: '$_acc/vendor-ledger', projectScoped: false, kind: ModuleKind.filtered,
          projectParam: 'project_code', about: 'Creditor-wise transactions',
          picker: AccountPicker(label: 'vendor', endpoint: '/master/ledger/list', param: 'vendor_id', idKey: 'ledgerId'),
          filter: ReportFilter.range),
      ErpModule(key: 'accounting_customer_ledger', title: 'Customer Ledger', icon: Icons.person_pin_outlined,
          endpoint: '$_acc/customer-ledger', projectScoped: false, kind: ModuleKind.filtered,
          projectParam: 'project_code', about: 'Debtor-wise transactions',
          picker: AccountPicker(label: 'customer', endpoint: '/master/ledger/list', param: 'vendor_id', idKey: 'ledgerId'),
          filter: ReportFilter.range),
      ErpModule(key: 'accounting_bank_ledger', title: 'Bank Ledger', icon: Icons.account_balance_outlined,
          endpoint: '$_acc/bank-ledger', projectScoped: false, kind: ModuleKind.filtered,
          projectParam: 'project_code', about: 'Bank account transactions',
          picker: AccountPicker(label: 'bank / cash account', endpoint: '/master/bank-cash/list', param: 'bank_cash_id', idKey: 'id'),
          filter: ReportFilter.range),
      ErpModule(key: 'accounting_cc_ledger', title: 'CC-Code Ledger', icon: Icons.hub_outlined,
          endpoint: '$_acc/cc-ledger', projectScoped: false, kind: ModuleKind.filtered, projectParam: 'project_code',
          about: 'Cost-centre wise transactions',
          picker: AccountPicker(label: 'cost centre', endpoint: '/master/cc-code/list', param: 'cc_id', idKey: 'ccId'),
          filter: ReportFilter.range),
      ErpModule(key: 'accounting_day_book', title: 'Day Book', icon: Icons.today_outlined, endpoint: '$_acc/day-book',
          projectScoped: false, kind: ModuleKind.filtered, projectParam: 'project_code',
          about: 'All postings for a date', rangeDefaultsToday: true, filter: ReportFilter.range),
      ErpModule(key: 'accounting_voucher_register', title: 'Voucher Register', icon: Icons.receipt_long_outlined,
          endpoint: '$_acc/voucher-register', projectScoped: false, kind: ModuleKind.filtered,
          projectParam: 'project_code', about: 'Every posting, searchable', filter: ReportFilter.range),
      ErpModule(key: 'accounting_outstanding_payables', title: 'Outstanding Payables', icon: Icons.call_made_outlined,
          endpoint: '$_acc/outstanding-payables', projectScoped: false, kind: ModuleKind.filtered,
          projectParam: 'project_code', about: 'What we owe, with advances received from clients', filter: ReportFilter.asOf),
      ErpModule(key: 'accounting_outstanding_receivables', title: 'Outstanding Receivables',
          icon: Icons.call_received_outlined, endpoint: '$_acc/outstanding-receivables', projectScoped: false,
          kind: ModuleKind.filtered, projectParam: 'project_code', about: 'What is owed to us, with advances paid to vendors',
          filter: ReportFilter.asOf),
      ErpModule(key: 'accounting_gst_summary', title: 'GST Summary', icon: Icons.percent_outlined,
          endpoint: '$_acc/gst-summary', projectScoped: false, kind: ModuleKind.filtered,
          projectParam: 'project_code', about: 'Input, output and net payable', filter: ReportFilter.range),
      ErpModule(key: 'accounting_project_summary', title: 'Project Summary', icon: Icons.dashboard_outlined,
          endpoint: '$_acc/project-summary', projectScoped: false, kind: ModuleKind.filtered,
          projectParam: 'project_code', about: 'Project financial overview', filter: ReportFilter.range),
      ErpModule(key: 'accounting_group_ledger', title: 'Group Ledger', icon: Icons.account_tree_outlined,
          endpoint: '$_acc/group-ledger', projectScoped: false, kind: ModuleKind.filtered,
          projectParam: 'project_code', about: 'Group-wise account summary', filter: ReportFilter.range),
      ErpModule(key: 'accounting_financial_year', title: 'Financial Year', icon: Icons.date_range_outlined,
          endpoint: '$_acc/financial-year', projectScoped: false, titleKey: 'fyCode', dateKey: 'startDate',
          about: 'Open and locked years'),
      ErpModule(key: 'accounting_health', permissionKey: 'accounting_posting_status', title: 'Accounting Health',
          icon: Icons.monitor_heart_outlined, kind: ModuleKind.native, projectScoped: false,
          about: 'Reconciliation and integrity checks'),
      ErpModule(key: 'accounting_opening_balance', title: 'Opening Balance', icon: Icons.start_outlined,
          endpoint: '$_acc/opening-balance', projectScoped: false, kind: ModuleKind.filtered,
          projectParam: 'project_code', about: 'Opening balances for the year', filter: ReportFilter.none),
    ]),
  ],
);

const _acc = '/finance/accounting';

const _hr = ModuleSection(
  key: 'hr', title: 'HRMS', shortTitle: 'HRMS', icon: Icons.groups_outlined,
  groups: [
    ModuleGroup('Overview', [
      ErpModule(key: 'hr_dashboard', title: 'HR Dashboard', icon: Icons.space_dashboard_outlined, kind: ModuleKind.native,
          projectScoped: false, alwaysVisible: true),
      ErpModule(key: 'org_structure', title: 'Org Structure', icon: Icons.lan_outlined, kind: ModuleKind.native, projectScoped: false),
    ]),
    ModuleGroup('Employee Management', [
      ErpModule(key: 'recruitment', title: 'Recruitment', icon: Icons.person_search_outlined, projectScoped: false, kind: ModuleKind.tabs, views: [
          ErpModule(key: 'rec_candidates', permissionKey: 'recruitment', title: 'Candidates',
          endpoint: '/hr/recruitment/candidates', projectScoped: false, titleKey: 'name', subtitleKey: 'job_title',
          dateKey: 'applied_date', statusKey: 'stage', metaKeys: ['application_no', 'source']),
          ErpModule(key: 'rec_jobs', permissionKey: 'recruitment', title: 'Vacancies', endpoint: '/hr/recruitment/jobs',
          projectScoped: false, titleKey: 'title', subtitleKey: 'department', dateKey: 'deadline',
          statusKey: 'status', metaKeys: ['location']),
          ErpModule(key: 'rec_interviews', permissionKey: 'recruitment', title: 'Interviews',
          endpoint: '/hr/recruitment/interviews', projectScoped: false, titleKey: 'candidate_name',
          subtitleKey: 'job_title', dateKey: 'scheduled_date', statusKey: 'status',
          metaKeys: ['round_name', 'interviewer']),
        ]),
      ErpModule(key: 'offer_letter', title: 'Offer Letter', icon: Icons.mark_email_read_outlined, endpoint: '/hr/letters',
          detail: '/hr/letters', projectScoped: false, params: {'type': 'offer'}, titleKey: 'name',
          subtitleKey: 'position', dateKey: 'letter_date', statusKey: 'status', metaKeys: ['ref_no']),
      ErpModule(key: 'appointment_letter', title: 'Appointment Letter', icon: Icons.assignment_turned_in_outlined,
          endpoint: '/hr/letters', detail: '/hr/letters', projectScoped: false, params: {'type': 'appointment'},
          titleKey: 'name', subtitleKey: 'position', dateKey: 'letter_date', statusKey: 'status',
          metaKeys: ['ref_no']),
      ErpModule(key: 'onboarding', title: 'Onboarding', icon: Icons.how_to_reg_outlined, endpoint: '/hr/onboarding',
          detail: '/hr/onboarding', projectScoped: false, titleKey: 'full_name', subtitleKey: 'designation',
          dateKey: 'date_of_joining', statusKey: 'onboarding_status', metaKeys: ['emp_code', 'department']),
      ErpModule(key: 'employee_management', title: 'Employee Master', icon: Icons.badge_outlined, endpoint: '/hr/employee',
          detail: '/hr/employee', projectScoped: false, titleKey: 'full_name', subtitleKey: 'designation',
          dateKey: 'date_of_joining', statusKey: 'employee_status', metaKeys: ['emp_code', 'department']),
      ErpModule(key: 'employee_fnf', title: 'Employee F&F', icon: Icons.logout_outlined, endpoint: '/hr/exit',
          detail: '/hr/exit', projectScoped: false, titleKey: 'full_name', subtitleKey: 'designation',
          amountKey: 'net_payable', dateKey: 'last_working_day', statusKey: 'status',
          metaKeys: ['exit_no', 'exit_type']),
    ]),
    ModuleGroup('Administration', [
      ErpModule(key: 'hr_attendance', title: 'Attendance', icon: Icons.fact_check_outlined, kind: ModuleKind.native,
          projectScoped: false, alwaysVisible: true),
      ErpModule(key: 'leave', title: 'Leave', icon: Icons.beach_access_outlined, kind: ModuleKind.native,
          projectScoped: false, alwaysVisible: true),
      ErpModule(key: 'payroll', title: 'Payroll', icon: Icons.currency_rupee_outlined, endpoint: '/hr/payroll',
          detail: '/hr/payroll/payslip', projectScoped: false, titleKey: 'name', subtitleKey: 'designation',
          amountKey: 'net_pay', statusKey: 'status', metaKeys: ['emp_code', 'dept']),
      ErpModule(key: 'statutory_compliance', title: 'Statutory', icon: Icons.policy_outlined, endpoint: '/hr/statutory',
          projectScoped: false, kind: ModuleKind.filtered, filter: ReportFilter.year, dateParam: 'year'),
    ]),
    ModuleGroup('Reports & Notices', [
      ErpModule(key: 'performance_appraisal', title: 'Performance', icon: Icons.star_outline, projectScoped: false, kind: ModuleKind.tabs, views: [
          ErpModule(key: 'perf_score', permissionKey: 'performance_appraisal', title: 'Scores',
          endpoint: '/hr/performance/score', projectScoped: false, params: {'period': 'month'},
          kind: ModuleKind.report),
          ErpModule(key: 'perf_reviews', permissionKey: 'performance_appraisal', title: 'Appraisals',
          endpoint: '/hr/performance/reviews', detail: '/hr/performance/reviews', projectScoped: false,
          statusKey: 'status'),
          ErpModule(key: 'perf_discipline', permissionKey: 'performance_appraisal', title: 'Discipline',
          endpoint: '/hr/performance/discipline', projectScoped: false, statusKey: 'status'),
        ]),
      ErpModule(key: 'it_office_asset', title: 'IT & Office Asset', icon: Icons.computer_outlined),
      ErpModule(key: 'travel_expense', title: 'Travel & Expense', icon: Icons.flight_takeoff_outlined),
      ErpModule(key: 'fy_kra', title: 'Financial KRA', icon: Icons.flag_outlined, projectScoped: false, alwaysVisible: true, kind: ModuleKind.tabs, views: [
          ErpModule(key: 'fy_kra_mine', permissionKey: 'fy_kra', title: 'My KRA', endpoint: '/hr/kra/sheets',
          detail: '/hr/kra/sheets', projectScoped: false, params: {'scope': 'mine'}, titleKey: 'full_name',
          subtitleKey: 'department', statusKey: 'status', metaKeys: ['emp_code', 'rating']),
          ErpModule(key: 'fy_kra_team', permissionKey: 'fy_kra', title: 'My Team', endpoint: '/hr/kra/sheets',
          detail: '/hr/kra/sheets', projectScoped: false, params: {'scope': 'team'}, titleKey: 'full_name',
          subtitleKey: 'department', statusKey: 'status', metaKeys: ['emp_code', 'rating']),
          ErpModule(key: 'fy_kra_all', permissionKey: 'fy_kra', title: 'All Employees', endpoint: '/hr/kra/sheets',
          detail: '/hr/kra/sheets', projectScoped: false, params: {'scope': 'all'}, titleKey: 'full_name',
          subtitleKey: 'department', statusKey: 'status', metaKeys: ['emp_code', 'rating'], needsPermission: true),
        ]),
      ErpModule(key: 'circular', title: 'Circular', icon: Icons.campaign_outlined, projectScoped: false, alwaysVisible: true, kind: ModuleKind.tabs, views: [
          ErpModule(key: 'circular_mine', permissionKey: 'circular', title: 'For Me', endpoint: '/hr/notices/mine',
          detail: '/hr/notices', projectScoped: false, params: {'kind': 'Circular'}, titleKey: 'title',
          subtitleKey: 'ref_no', dateKey: 'published_at'),
          ErpModule(key: 'circular_all', permissionKey: 'circular', title: 'All', endpoint: '/hr/notices',
          detail: '/hr/notices', projectScoped: false, params: {'kind': 'Circular'}, titleKey: 'title',
          subtitleKey: 'ref_no', dateKey: 'published_at', statusKey: 'status', needsPermission: true),
        ]),
      ErpModule(key: 'notice', title: 'Notice', icon: Icons.notifications_active_outlined, projectScoped: false, alwaysVisible: true, kind: ModuleKind.tabs, views: [
          ErpModule(key: 'notice_mine', permissionKey: 'notice', title: 'For Me', endpoint: '/hr/notices/mine',
          detail: '/hr/notices', projectScoped: false, params: {'kind': 'Notice'}, titleKey: 'title',
          subtitleKey: 'ref_no', dateKey: 'published_at'),
          ErpModule(key: 'notice_all', permissionKey: 'notice', title: 'All', endpoint: '/hr/notices', detail: '/hr/notices',
          projectScoped: false, params: {'kind': 'Notice'}, titleKey: 'title', subtitleKey: 'ref_no',
          dateKey: 'published_at', statusKey: 'status', needsPermission: true),
        ]),
    ]),
  ],
);

const _mis = ModuleSection(
  key: 'mis', title: 'MIS', shortTitle: 'MIS', icon: Icons.checklist_outlined,
  groups: [
    ModuleGroup('My Work', [
      ErpModule(key: 'to_do_list', title: 'My To-Do', icon: Icons.checklist_outlined, kind: ModuleKind.native,
          projectScoped: false, alwaysVisible: true),
      ErpModule(key: 'task_tracker', title: 'Follow-ups', icon: Icons.swap_horiz_outlined, kind: ModuleKind.native,
          projectScoped: false, alwaysVisible: true),
      ErpModule(key: 'mis_boards', title: 'Sprint Board', icon: Icons.view_kanban_outlined, kind: ModuleKind.native,
          projectScoped: false, alwaysVisible: true),
      ErpModule(key: 'connect_todo', title: 'Connect To-Do', icon: Icons.call_outlined, endpoint: '/connect-todo/items',
          projectScoped: false, alwaysVisible: true, params: {'status': 'all'}, titleKey: 'contactName',
          subtitleKey: 'description', dateKey: 'remindAt', statusKey: 'status',
          metaKeys: ['contactPhone', 'linkedName']),
      ErpModule(key: 'my_performance', title: 'My Score', icon: Icons.insights_outlined, kind: ModuleKind.native,
          projectScoped: false, alwaysVisible: true),
    ]),
    ModuleGroup('Reports', [
      ErpModule(key: 'mis_task_dashboard', title: 'Task Dashboard', icon: Icons.space_dashboard_outlined,
          endpoint: '/mis/tasks/dashboard', projectScoped: false, kind: ModuleKind.filtered,
          filter: ReportFilter.month, dateParam: 'month', projectParam: 'projectCode'),
      ErpModule(key: 'schedule_compliance', title: 'Schedule Compliance', icon: Icons.schedule_outlined,
          endpoint: '/mis/compliance', projectScoped: false, kind: ModuleKind.filtered, filter: ReportFilter.month,
          dateParam: 'date', projectParam: 'projectCode', params: {'period': 'month'}),
    ]),
  ],
);

const _support = ModuleSection(
  key: 'support', title: 'Issues & Requests', shortTitle: 'Support', icon: Icons.bug_report_outlined,
  groups: [
    ModuleGroup('Issues & Requests', [
      ErpModule(key: 'issue_tracker', title: 'Issues & Requests', icon: Icons.bug_report_outlined, kind: ModuleKind.native,
          projectScoped: false),
      ErpModule(key: 'reback_requests', title: 'Reback Requests', icon: Icons.undo_outlined,
          endpoint: '/workflow/reback-requests', projectScoped: false, alwaysVisible: true, titleKey: 'recordNo',
          subtitleKey: 'moduleLabel', dateKey: 'requestedAt', statusKey: 'status',
          metaKeys: ['requestedByName', 'projectCode']),
      ErpModule(key: 'delete_requests', title: 'Delete Requests', icon: Icons.delete_outline,
          endpoint: '/delete-manager/my-requests', projectScoped: false, alwaysVisible: true, dateKey: 'createdAt'),
    ]),
  ],
);

/// Order matches the web sidebar.
const List<ModuleSection> allSections = [
  _approvals, _settings, _master, _resources, _project, _asset, _logistics, _finance, _hr,
  if (AccessControl.tasksOnMobile) _mis,
  _support,
];

final Map<String, String> _sectionOf = {
  for (final s in allSections)
    for (final m in s.modules) ...{
      m.key: s.key,
      for (final v in m.views) v.key: s.key,
    },
};

/// Module by key (a tab's key finds the tab).
ErpModule? moduleByKey(String key) {
  for (final s in allSections) {
    for (final m in s.modules) {
      if (m.key == key) return m;
      for (final v in m.views) {
        if (v.key == key) return v;
      }
    }
  }
  return null;
}

/// Heading for a module's record page: a tab ("All", "Members") goes by the
/// name of its module ("Circular", "Gang Tracker").
String moduleTitle(ErpModule m) {
  for (final s in allSections) {
    for (final p in s.modules) {
      if (p.views.any((v) => v.key == m.key)) return p.title;
    }
  }
  return m.title;
}

List<ModuleSection> get visibleSections =>
    allSections.where((s) => s.visibleModules.isNotEmpty).toList();
